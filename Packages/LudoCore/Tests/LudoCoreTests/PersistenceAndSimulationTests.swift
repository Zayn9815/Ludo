import XCTest
@testable import LudoCore

final class PersistenceAndSimulationTests: XCTestCase {

    func testMatchAutosaveResumeV2RoundTripAndObsoleteV1Reset() throws {
        let config = MatchConfig.standard(
            playMode: .teamUp2v2,
            variant: .arrow,
            turnTimer: .thirty,
            customNames: [.red: "Zayn", .yellow: "Ally"]
        )
        var state = MatchState(config: config)
        state.activeSeat = .yellow
        state.turnPhase = .awaitingMove
        state.pendingRolls = [6, 4]
        state.selectedRollIndex = 1
        state.earnedBonusRolls = 1
        state.consecutiveSixesCount = 1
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
        XCTAssertEqual(loaded?.schemaVersion, MatchState.currentSchemaVersion)
        XCTAssertEqual(loaded?.matchId, state.matchId)
        XCTAssertEqual(loaded?.activeSeat, .yellow)
        XCTAssertEqual(loaded?.pendingRolls, [6, 4])
        XCTAssertEqual(loaded?.selectedRollIndex, 1)
        XCTAssertEqual(loaded?.earnedBonusRolls, 1)
        XCTAssertEqual(loaded?.consecutiveSixesCount, 1)
        XCTAssertEqual(loaded?.capturesBySeat[.red], 3)
        XCTAssertEqual(loaded?.pawns, state.pawns)
        XCTAssertEqual(loaded?.suspicionBySeat[.red], state.suspicionBySeat[.red])
        XCTAssertEqual(loaded?.config.variant, .arrow)

        // Write a legacy v1 JSON payload and verify loadMatch cleanly returns nil & deletes it without crashing
        let legacyV1JSON = """
        {"schemaVersion":1,"activeSeat":0,"turnNumber":5}
        """.data(using: .utf8)!
        try legacyV1JSON.write(to: tempURL, options: [.atomic])
        let migrated = try MatchPersistence.loadMatch(from: tempURL)
        XCTAssertNil(migrated, "Legacy v1 match snapshots must reset cleanly without throwing")
        XCTAssertFalse(FileManager.default.fileExists(atPath: tempURL.path))
    }

    func testOfflineProfileProgressionAndPersistenceRoundTrip() throws {
        var profile = OfflinePlayerProfile(displayName: "Zayn", avatar: .imperialCrown, xp: 0, coins: 1_000, gems: 20)
        XCTAssertEqual(profile.level, 1)

        let config = MatchConfig.standard(playMode: .vsBots, variant: .arrow, playerCount: 4)
        var finished = MatchState(config: config)
        for idx in finished.pawns.indices where finished.pawns[idx].seat == .red {
            finished.pawns[idx].location = .finished
        }
        finished.capturesBySeat[.red] = 3
        finished.finishedSeatsOrder = [.red]
        finished.winner = .seat(.red)
        finished.turnPhase = .matchFinished

        let reward = profile.recordCompletedMatch(state: finished, profileSeat: .red)
        XCTAssertTrue(reward.didWin)
        XCTAssertEqual(reward.placement, 1)
        XCTAssertGreaterThanOrEqual(reward.xpEarned, 200)
        XCTAssertTrue(reward.didLevelUp)
        XCTAssertEqual(profile.stats.matchesPlayed, 1)
        XCTAssertEqual(profile.stats.totalWins, 1)
        XCTAssertEqual(profile.stats.wins(for: .arrow), 1)
        XCTAssertEqual(profile.stats.totalCaptures, 3)
        XCTAssertEqual(profile.stats.totalCrowns, 4)

        let tempURL = FileManager.default.temporaryDirectory
            .appendingPathComponent("ludo_test_profile_\(UUID().uuidString).json")
        defer { try? FileManager.default.removeItem(at: tempURL) }

        try MatchPersistence.saveOfflineProfile(profile, to: tempURL)
        let restored = MatchPersistence.loadOfflineProfile(from: tempURL)
        XCTAssertEqual(restored, profile)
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
