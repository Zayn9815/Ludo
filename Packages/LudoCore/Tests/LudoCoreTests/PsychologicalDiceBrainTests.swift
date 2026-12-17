import XCTest
@testable import LudoCore

final class PsychologicalDiceBrainTests: XCTestCase {

    func testNormalSeatFairnessChiSquare10000Rolls() {
        let config = MatchConfig.standard(playMode: .passAndPlay, variant: .classic, playerCount: 4)
        var state = MatchState(config: config)
        let director = DirectorConfig() // All seats default to Normal
        var rng = SplitMix64(seed: 0x1A2B_3C4D_5E6F_7788)

        var counts = Array(repeating: 0, count: 6)
        let totalRolls = 10_000
        for _ in 0..<totalRolls {
            let result = PsychologicalDiceBrain.rollFace(for: &state, directorConfig: director, using: &rng)
            XCTAssertTrue(result.distribution.bypassedToFairRNG)
            counts[result.face - 1] += 1
        }

        let expected = Double(totalRolls) / 6.0
        let chiSquare = counts.reduce(0.0) { acc, observed in
            let diff = Double(observed) - expected
            return acc + (diff * diff) / expected
        }
        XCTAssertLessThan(chiSquare, 11.07, "Normal seat 10,000 rolls must satisfy chi-square < 11.07 (got \(chiSquare))")
    }

    func testLessFavorableTripleSixHardCap25PercentAndOneSixthWhenOff() {
        let config = MatchConfig.standard(playMode: .passAndPlay, variant: .classic, playerCount: 4)
        var state = MatchState(config: config)
        state.activeSeat = .red
        state.consecutiveSixesCount = 2
        state.pendingRolls = [6, 6]
        state.pawns[0].location = .outerTrack(offsetFromStart: 12)

        var director = DirectorConfig()
        director.seatSettings[.red] = SeatFavorabilitySetting(tier: .lessFavorable, fineTune: -1.0)
        director.lessFavorableOptions.tripleSixBurnTrap = true

        // Extreme synthetic case: faces 1...5 all score +60 to +90 while 3rd six scores -48
        let extremeScores: [Double] = [90, 82, 74, 68, 60, -48]
        let distOn = PsychologicalDiceBrain.probabilityDistribution(
            for: state,
            directorConfig: director,
            overrideFaceScores: extremeScores
        )
        let sumOn = distOn.probabilities.reduce(0.0, +)
        XCTAssertEqual(sumOn, 1.0, accuracy: 1e-9, "Probabilities must sum to 1.0")
        XCTAssertLessThanOrEqual(distOn.probabilities[5], 0.25 + 1e-9, "Triple-6 probability on Less Favorable must NEVER exceed 0.25 when Burn Trap is ON")
        XCTAssertTrue(distOn.appliedTripleSixCap)

        // When Triple-6 Burn Trap is OFF, p[6] must never exceed 1/6
        director.lessFavorableOptions.tripleSixBurnTrap = false
        let distOff = PsychologicalDiceBrain.probabilityDistribution(
            for: state,
            directorConfig: director,
            overrideFaceScores: extremeScores
        )
        let sumOff = distOff.probabilities.reduce(0.0, +)
        XCTAssertEqual(sumOff, 1.0, accuracy: 1e-9, "Probabilities must sum to 1.0")
        XCTAssertLessThanOrEqual(distOff.probabilities[5], (1.0 / 6.0) + 1e-9, "Triple-6 probability must NEVER exceed 1/6 when Burn Trap is OFF")
        XCTAssertTrue(distOff.appliedTripleSixCap)
    }

    func testLessFavorableIllusionOfHopeFairSixWhenAllPawnsInBase() {
        let config = MatchConfig.standard(playMode: .passAndPlay, variant: .classic, playerCount: 4)
        let state = MatchState(config: config) // All 4 Red pawns start in Base (-1) and pendingRolls is empty
        var director = DirectorConfig()
        director.seatSettings[.red] = SeatFavorabilitySetting(tier: .lessFavorable)

        let dist = PsychologicalDiceBrain.probabilityDistribution(for: state, directorConfig: director)
        XCTAssertTrue(dist.bypassedToFairRNG)
        for p in dist.probabilities {
            XCTAssertEqual(p, 1.0 / 6.0, accuracy: 1e-9)
        }
    }

    func testStackedSixTwoDieSynergyEvaluationInBase() {
        let config = MatchConfig.standard(playMode: .passAndPlay, variant: .classic, playerCount: 2)
        var state = MatchState(config: config)
        // Red has all 4 pawns in Base, has ALREADY rolled [6], and Yellow enemy sits at Red's offset 4 (global 4)!
        state.pendingRolls = [6]
        state.consecutiveSixesCount = 1
        let yellow0 = state.pawns.firstIndex { $0.seat == .yellow && $0.slotIndex == 0 }!
        state.pawns[yellow0].location = .outerTrack(offsetFromStart: 30) // (26 + 30) % 52 == 4

        let scores = TwoTurnEvaluator.scoreAllFaces(
            for: state,
            enemyInFrontMode: .standard,
            allowDecoySacrifice: false
        )
        // Face 4 captures Yellow at global 4 AFTER the banked 6 exits Base -> must score strongly positive (> 40)!
        XCTAssertGreaterThan(scores[3], 40.0, "TwoTurnEvaluator must see 2-die synergy (6 exit + 4 capture) when [6] is banked")
        XCTAssertGreaterThan(scores[3], scores[1], "Capture face 4 must score significantly higher than non-capture face 2")
    }

    func testManualTapFeedsSuspicionHeat() {
        let config = MatchConfig.standard(playMode: .passAndPlay, variant: .classic, playerCount: 2)
        var state = MatchState(config: config)
        state.activeSeat = .red
        // Red pawn at global 3, Yellow enemy at global 7 -> rolling 4 is a clutch capture
        let red0 = state.pawns.firstIndex { $0.seat == .red && $0.slotIndex == 0 }!
        let yellow0 = state.pawns.firstIndex { $0.seat == .yellow && $0.slotIndex == 0 }!
        state.pawns[red0].location = .outerTrack(offsetFromStart: 3)
        state.pawns[yellow0].location = .outerTrack(offsetFromStart: 33) // (26 + 33) % 52 == 7

        var director = DirectorConfig()
        director.seatSettings[.red] = SeatFavorabilitySetting(tier: .moreFavorable)

        let heatBefore = state.suspicionBySeat[.red]?.heat ?? 0
        PsychologicalDiceBrain.recordManualTapRoll(face: 4, for: &state, directorConfig: director)
        let heatAfter = state.suspicionBySeat[.red]?.heat ?? 0

        XCTAssertGreaterThan(heatAfter, heatBefore + 20.0, "Clutch manual tap capture must raise SuspicionHeat significantly")
        XCTAssertEqual(state.suspicionBySeat[.red]?.totalRolls, 1)
    }

    func testSixTierWinRateMonotonicityAndCalmTurnAverageBalancing() {
        let tiers: [FavorabilityTier] = [
            .lessFavorable,
            .normal,
            .littleFavorable,
            .moreFavorable,
            .highFavorable,
            .extraFavorable
        ]

        let matchesPerTier = 200
        var winRates: [FavorabilityTier: Double] = [:]

        for (tierIdx, tier) in tiers.enumerated() {
            var rng = SplitMix64(seed: 0xCAFE_0001 &+ UInt64(tierIdx) &* 0x1020_3040)
            var director = DirectorConfig()
            director.seatSettings[.red] = SeatFavorabilitySetting(tier: tier)
            director.calmAverageBalancingEnabled = true

            var redWins = 0
            for _ in 0..<matchesPerTier {
                let winner = simulateMatch(variant: .quick, director: director, rng: &rng)
                if winner == .seat(.red) {
                    redWins += 1
                }
            }
            winRates[tier] = Double(redWins) / Double(matchesPerTier)
        }

        // Verify strictly increasing win rates: Less < Normal < Little < More < High < Extra
        for idx in 0..<(tiers.count - 1) {
            let lower = tiers[idx]
            let higher = tiers[idx + 1]
            let lowRate = winRates[lower] ?? 0
            let highRate = winRates[higher] ?? 0
            XCTAssertLessThan(
                lowRate,
                highRate,
                "Expected \(lower.plainTitle) (\(lowRate)) < \(higher.plainTitle) (\(highRate)); full map: \(winRates)"
            )
        }

        // Verify calm-turn average balancing pulls High Favorable match-long roll average meaningfully closer to 3.5
        var rngBalanced = SplitMix64(seed: 0xBEEF_9901)
        var rngUnbalanced = SplitMix64(seed: 0xBEEF_9901)

        var dirBalanced = DirectorConfig()
        dirBalanced.seatSettings[.red] = SeatFavorabilitySetting(tier: .highFavorable)
        dirBalanced.calmAverageBalancingEnabled = true

        var dirUnbalanced = dirBalanced
        dirUnbalanced.calmAverageBalancingEnabled = false

        let avgBalanced = measureRedAverageRoll(matches: 40, variant: .classic, director: dirBalanced, rng: &rngBalanced)
        let avgUnbalanced = measureRedAverageRoll(matches: 40, variant: .classic, director: dirUnbalanced, rng: &rngUnbalanced)

        XCTAssertLessThan(
            abs(avgBalanced - 3.5),
            abs(avgUnbalanced - 3.5),
            "Calm-turn balancing (\(avgBalanced)) must pull Red's average roll closer to 3.5 than unbalanced (\(avgUnbalanced))"
        )
    }

    // MARK: - Deterministic Stacked-Roll Simulation Helpers

    private func simulateMatch(
        variant: RuleVariant,
        director: DirectorConfig,
        rng: inout SplitMix64
    ) -> MatchWinner? {
        let config = MatchConfig.standard(playMode: .passAndPlay, variant: variant, playerCount: 4, quickCaptureGateEnabled: false)
        var state = MatchState(config: config)
        var steps = 0
        while state.turnPhase != .matchFinished && steps < 3_000 {
            steps += 1
            if state.turnPhase == .awaitingRoll {
                let rollRes = PsychologicalDiceBrain.rollFace(for: &state, directorConfig: director, using: &rng)
                state = MatchReducer.applyRoll(rollRes.face, to: state).updatedState
            } else if state.turnPhase == .awaitingMove {
                if let choice = BotAI.chooseBestQueuedMove(in: state, enemyInFrontMode: director.enemyInFrontMode) {
                    state = MatchReducer.applyMove(choice.move, consumedRollIndex: choice.rollIndex, to: state).updatedState
                } else {
                    break
                }
            }
        }
        return state.winner
    }

    private func measureRedAverageRoll(
        matches: Int,
        variant: RuleVariant,
        director: DirectorConfig,
        rng: inout SplitMix64
    ) -> Double {
        var totalRolls = 0
        var rollSum = 0
        for _ in 0..<matches {
            let config = MatchConfig.standard(playMode: .passAndPlay, variant: variant, playerCount: 4)
            var state = MatchState(config: config)
            var steps = 0
            while state.turnPhase != .matchFinished && steps < 1_800 {
                steps += 1
                if state.turnPhase == .awaitingRoll {
                    let rollRes = PsychologicalDiceBrain.rollFace(for: &state, directorConfig: director, using: &rng)
                    state = MatchReducer.applyRoll(rollRes.face, to: state).updatedState
                } else if state.turnPhase == .awaitingMove {
                    if let choice = BotAI.chooseBestQueuedMove(in: state, enemyInFrontMode: director.enemyInFrontMode) {
                        state = MatchReducer.applyMove(choice.move, consumedRollIndex: choice.rollIndex, to: state).updatedState
                    } else {
                        break
                    }
                }
            }
            if let redStats = state.suspicionBySeat[.red] {
                totalRolls += redStats.totalRolls
                rollSum += redStats.rollSum
            }
        }
        return totalRolls > 0 ? Double(rollSum) / Double(totalRolls) : 3.5
    }
}
