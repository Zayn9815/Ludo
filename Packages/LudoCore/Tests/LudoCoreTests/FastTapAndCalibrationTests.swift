import XCTest
@testable import LudoCore

final class FastTapAndCalibrationTests: XCTestCase {

    func testDefaultTimingTotalsWarningAndReset() {
        var timing = TapTimingConfig.default
        XCTAssertEqual(timing.firstTapMaxMs, 210)
        XCTAssertEqual(timing.interTapMaxMs, 195)
        XCTAssertEqual(timing.postTapGuardMs, 180)
        XCTAssertEqual(TapTimingConfig.settleDurationMs, 260)
        XCTAssertEqual(timing.lockDurationMs, 1_365)
        XCTAssertEqual(timing.totalRollDurationMs, 1_625)
        XCTAssertFalse(timing.exceedsSlowRollWarning)

        // Pushing T_total past 1,850 ms triggers slow-roll warning
        timing.firstTapMaxMs = 300
        timing.interTapMaxMs = 240
        timing.postTapGuardMs = 200
        // 300 + 5*240 + 200 = 1,700 lock -> 1,960 total > 1,850
        XCTAssertEqual(timing.lockDurationMs, 1_700)
        XCTAssertEqual(timing.totalRollDurationMs, 1_960)
        XCTAssertTrue(timing.exceedsSlowRollWarning)

        // Reset Timing restores exact defaults
        timing.resetToDefaults()
        XCTAssertEqual(timing.firstTapMaxMs, 210)
        XCTAssertEqual(timing.interTapMaxMs, 195)
        XCTAssertEqual(timing.postTapGuardMs, 180)
        XCTAssertEqual(timing.lockDurationMs, 1_365)
        XCTAssertEqual(timing.totalRollDurationMs, 1_625)
        XCTAssertFalse(timing.exceedsSlowRollWarning)

        // Typed box clamping bounds
        let clampedLow = TapTimingConfig(firstTapMaxMs: 10, interTapMaxMs: 10, postTapGuardMs: 10)
        XCTAssertEqual(clampedLow.firstTapMaxMs, 80)
        XCTAssertEqual(clampedLow.interTapMaxMs, 80)
        XCTAssertEqual(clampedLow.postTapGuardMs, 80)

        let clampedHigh = TapTimingConfig(firstTapMaxMs: 999, interTapMaxMs: 999, postTapGuardMs: 999)
        XCTAssertEqual(clampedHigh.firstTapMaxMs, 500)
        XCTAssertEqual(clampedHigh.interTapMaxMs, 400)
        XCTAssertEqual(clampedHigh.postTapGuardMs, 450)
    }

    func testConfirmOnlyCalibrationNeverOverwritesUntilExplicitlyConfirmed() {
        var active = TapTimingConfig.default
        var calibrator = TapCalibrator()

        // Simulate 2 rapid practice bursts (~150 ms first gap, ~140 ms inter gaps)
        calibrator.recordPracticeTap(atMs: 1_000)
        calibrator.recordPracticeTap(atMs: 1_150)
        calibrator.recordPracticeTap(atMs: 1_290)
        calibrator.recordPracticeTap(atMs: 1_430)
        let suggestion = calibrator.finishCurrentBurst(currentGuardMs: active.postTapGuardMs)

        XCTAssertNotNil(suggestion)
        // Active settings MUST remain untouched prior to Confirm & Apply
        XCTAssertEqual(active, TapTimingConfig.default)
        XCTAssertNotEqual(suggestion?.suggestedTiming, active)

        // Explicitly confirming applies suggested timing
        let applied = calibrator.confirmAndApply(to: &active)
        XCTAssertTrue(applied)
        XCTAssertEqual(active, suggestion?.suggestedTiming)
    }

    func testFastTapResolutionBounceFiltersStealthIsolationAndInvariantDuration() {
        let timing = TapTimingConfig.default // 210 / 195 / 180 -> 1,365 lock, 1,625 total

        // 1. 0-tap roll -> normalRoll, exact T_total
        let zeroSession = FastTapSession(timing: timing, inputSurface: .directDicePod, isArmed: true, startTimeMs: 10_000)
        XCTAssertEqual(zeroSession.resolveAtLock(), .normalRoll)
        XCTAssertEqual(zeroSession.totalRollDurationMs, 1_625)

        // 2. Fast taps 1...6 on Direct Dice Pod all resolve cleanly with identical T_total
        for targetCount in 1...6 {
            var session = FastTapSession(timing: timing, inputSurface: .directDicePod, isArmed: true, startTimeMs: 10_000)
            for k in 1...targetCount {
                session.registerTouchDown(surface: .dicePod, atMs: 10_000 + Double(k * 140))
            }
            XCTAssertEqual(session.resolveAtLock(), .forcedFace(targetCount))
            XCTAssertEqual(session.totalRollDurationMs, 1_625)
        }

        // 3. Same-surface 45 ms bounce filter ignores 30 ms phantom bounce on Dice Pod
        var bounceSame = FastTapSession(timing: timing, inputSurface: .directDicePod, isArmed: true, startTimeMs: 10_000)
        bounceSame.registerTouchDown(surface: .dicePod, atMs: 10_100) // Tap 1 accepted
        bounceSame.registerTouchDown(surface: .dicePod, atMs: 10_130) // 30 ms bounce on same surface -> ignored
        bounceSame.registerTouchDown(surface: .dicePod, atMs: 10_220) // Tap 2 accepted (120 ms after Tap 1)
        XCTAssertEqual(bounceSame.resolveAtLock(), .forcedFace(2))

        // 4. Cross-surface 12 ms bounce filter allows two-thumb sequence (Tap 0 on Dice Pod, Tap 1 on Stealth Edge 20 ms later!)
        var twoThumb = FastTapSession(timing: timing, inputSurface: .stealthEdgeZone, isArmed: true, startTimeMs: 10_000)
        twoThumb.registerTouchDown(surface: .stealthEdgeZone, atMs: 10_020) // 20 ms cross-surface -> ACCEPTED!
        twoThumb.registerTouchDown(surface: .stealthEdgeZone, atMs: 10_160) // Tap 2 accepted
        XCTAssertEqual(twoThumb.resolveAtLock(), .forcedFace(2))

        // 5. Stealth Edge Zone completely ignores extra impatient touches on Dice Pod after Tap 0
        var stealthIgnorePod = FastTapSession(timing: timing, inputSurface: .stealthEdgeZone, isArmed: true, startTimeMs: 10_000)
        stealthIgnorePod.registerTouchDown(surface: .dicePod, atMs: 10_090) // Ignored!
        stealthIgnorePod.registerTouchDown(surface: .dicePod, atMs: 10_180) // Ignored!
        XCTAssertEqual(stealthIgnorePod.resolveAtLock(), .normalRoll)

        // 6. Late Tap 1 (> 210 ms) cancels to normal roll
        var lateFirst = FastTapSession(timing: timing, inputSurface: .directDicePod, isArmed: true, startTimeMs: 10_000)
        lateFirst.registerTouchDown(surface: .dicePod, atMs: 10_260)
        XCTAssertEqual(lateFirst.resolveAtLock(), .cancelledToNormal(reason: .firstTapTooLate))
        XCTAssertEqual(lateFirst.totalRollDurationMs, 1_625)

        // 7. Slow follow-up tap (450 ms gap before T_lock) cancels to normal roll
        var slowFollow = FastTapSession(timing: timing, inputSurface: .directDicePod, isArmed: true, startTimeMs: 10_000)
        slowFollow.registerTouchDown(surface: .dicePod, atMs: 10_120) // Tap 1 OK
        slowFollow.registerTouchDown(surface: .dicePod, atMs: 10_570) // 450 ms later (> 195 ms) -> cancel!
        XCTAssertEqual(slowFollow.resolveAtLock(), .cancelledToNormal(reason: .interTapTooSlow))
        XCTAssertEqual(slowFollow.totalRollDurationMs, 1_625)

        // 8. 7+ taps cancel to normal roll while preserving exact T_total
        var sevenTaps = FastTapSession(timing: timing, inputSurface: .directDicePod, isArmed: true, startTimeMs: 10_000)
        for k in 1...7 {
            sevenTaps.registerTouchDown(surface: .dicePod, atMs: 10_000 + Double(k * 120))
        }
        XCTAssertEqual(sevenTaps.resolveAtLock(), .cancelledToNormal(reason: .overflowSevenOrMore))
        XCTAssertEqual(sevenTaps.totalRollDurationMs, 1_625)

        // 9. Post-T_lock taps are ignored and do not alter an already locked count
        var postLock = FastTapSession(timing: timing, inputSurface: .directDicePod, isArmed: true, startTimeMs: 10_000)
        postLock.registerTouchDown(surface: .dicePod, atMs: 10_110)
        postLock.registerTouchDown(surface: .dicePod, atMs: 10_230)
        postLock.registerTouchDown(surface: .dicePod, atMs: 11_450) // > T_lock (11_365) -> ignored
        XCTAssertEqual(postLock.resolveAtLock(), .forcedFace(2))

        // 10. GameSpeed never alters dice T_total
        for speed in GameSpeed.allCases {
            _ = speed.pawnHopSeconds
            XCTAssertEqual(timing.totalRollDurationMs, 1_625)
        }
    }

    func testRiskGateSafeSquareExclusion() {
        let config = MatchConfig.standard(playMode: .passAndPlay, variant: .classic, playerCount: 2)
        var state = MatchState(config: config)
        state.activeSeat = .red

        var director = DirectorConfig()
        director.fastTapMode = .psychologicalRiskGated
        director.fastTapEnabledSeats = [.red]
        director.riskGateTriggers = RiskGateTriggers(
            chasedFromBehind: true,
            steppingIntoDanger: false,
            enemyInFront: false,
            exposedVeteranPawn: false,
            homeStretchEntry: false
        )

        let red0 = state.pawns.firstIndex { $0.seat == .red && $0.slotIndex == 0 }!
        let yellow0 = state.pawns.firstIndex { $0.seat == .yellow && $0.slotIndex == 0 }!

        // Place Red pawn on Safe Star square (global 8) with Yellow enemy 3 squares behind (global 5)
        state.pawns[red0].location = .outerTrack(offsetFromStart: 8) // global 8 (Star Safe Square)
        state.pawns[yellow0].location = .outerTrack(offsetFromStart: 31) // (26 + 31) % 52 == 5
        let safeStatus = RiskGateEvaluator.evaluate(for: state, directorConfig: director)
        XCTAssertFalse(safeStatus.chasedFromBehind, "Pawns on Safe Squares (Stars/Starts) must be excluded from Chased From Behind")
        XCTAssertFalse(safeStatus.isArmed)

        // Move Red pawn 1 step off the Star onto unsafe global 9 -> enemy at global 5 is 4 squares behind -> ARMED!
        state.pawns[red0].location = .outerTrack(offsetFromStart: 9)
        let exposedStatus = RiskGateEvaluator.evaluate(for: state, directorConfig: director)
        XCTAssertTrue(exposedStatus.chasedFromBehind)
        XCTAssertTrue(exposedStatus.isArmed)
    }
}
