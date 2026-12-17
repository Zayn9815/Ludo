import XCTest
@testable import LudoCore

final class PersistenceAndSimulationTests: XCTestCase {

    func testMatchAutosaveResumeRoundTripPreservesFullStateAndSuspicion() throws {
        let config = MatchConfig.standard(
            playMode: .teamUp2v2,
            variant: .master,
            quickCaptureGateEnabled: false,
            turnTimer: .thirty,
            customNames: [.red: "Zayn", .yellow: "Ally"]
        )
        var state = MatchState(config: config)
        state.activeSeat = .yellow
        state.consecutiveSixesCount = 2
        state.capturesBySeat[.red] = 3
        state.turnNumber = 19
        state.pawns[0].location = .homeStretch(laneIndex: 2)
        state.pawns[4].location = .outerTrack(offsetFromStart: 37)
        state.suspicionBySeat[.red] = SeatSuspicionState(
            heat: 62.5,
            alibiTurnsRemaining: 1,
            recentRolls: [6, 4, 6, 3],
            totalRolls: 14,
            rollSum: 54,
            consecutiveClutchRolls: 2
        )

        let tempURL = FileManager.default.temporaryDirectory
            .appendingPathComponent("ludo_test_autosave_\(UUID().uuidString).json")
        defer { MatchPersistence.deleteSavedMatch(at: tempURL) }

        try MatchPersistence.saveMatch(state, to: tempURL)
        let loaded = try MatchPersistence.loadMatch(from: tempURL)

        XCTAssertNotNil(loaded)
        XCTAssertEqual(loaded?.matchId, state.matchId)
        XCTAssertEqual(loaded?.activeSeat, .yellow)
        XCTAssertEqual(loaded?.consecutiveSixesCount, 2)
        XCTAssertEqual(loaded?.capturesBySeat[.red], 3)
        XCTAssertEqual(loaded?.pawns, state.pawns)
        XCTAssertEqual(loaded?.suspicionBySeat[.red], state.suspicionBySeat[.red])
        XCTAssertEqual(loaded?.config.turnTimer, .thirty)
    }

    func testDirectorConfigPersistenceAndInstantFairReset() throws {
        var director = DirectorConfig()
        director.disguiseLabels = true
        director.pinCode = "2468"
        director.seatSettings[.red] = SeatFavorabilitySetting(tier: .extraFavorable, fineTune: 0.5)
        director.seatSettings[.blue] = SeatFavorabilitySetting(tier: .lessFavorable, fineTune: -0.4)
        director.fastTapMode = .psychologicalRiskGated
        director.stealthZonePlacement = .bottomRightRail
        director.tapTiming = TapTimingConfig(firstTapMaxMs: 185, interTapMaxMs: 165, postTapGuardMs: 170)

        let tempURL = FileManager.default.temporaryDirectory
            .appendingPathComponent("ludo_test_director_\(UUID().uuidString).json")
        defer { try? FileManager.default.removeItem(at: tempURL) }

        try MatchPersistence.saveDirectorConfig(director, to: tempURL)
        var restored = MatchPersistence.loadDirectorConfig(from: tempURL)
        XCTAssertEqual(restored, director)
        XCTAssertTrue(restored.isPINEnabled)

        // Instant Fair Reset zeroes all seats to Normal & turns Fast-Tap Off,
        // while preserving calibrated timing and Stealth Zone placement.
        restored.applyInstantFairReset()
        for seat in Seat.allCases {
            XCTAssertEqual(restored.setting(for: seat).tier, .normal)
            XCTAssertEqual(restored.setting(for: seat).fineTune, 0.0)
        }
        XCTAssertEqual(restored.fastTapMode, .off)
        XCTAssertEqual(restored.tapTiming, TapTimingConfig(firstTapMaxMs: 185, interTapMaxMs: 165, postTapGuardMs: 170))
        XCTAssertEqual(restored.stealthZonePlacement, .bottomRightRail)
    }
}
