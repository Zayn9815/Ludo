import XCTest
@testable import LudoCore

final class Phase1VariantsAndRulesTests: XCTestCase {

    func testArrowModeTailAndHeadCaptureGrantsExtraRoll() {
        let config = MatchConfig.standard(playMode: .passAndPlay, variant: .arrow, playerCount: 2)
        var state = MatchState(config: config)
        let red0 = state.pawns.firstIndex { $0.seat == .red && $0.slotIndex == 0 }!
        let yellow0 = state.pawns.firstIndex { $0.seat == .yellow && $0.slotIndex == 0 }!
        let yellow1 = state.pawns.firstIndex { $0.seat == .yellow && $0.slotIndex == 1 }!

        // Red at offset 2 rolls 4 -> lands on arrow tail global 6 -> glides +10 to head global 16
        state.pawns[red0].location = .outerTrack(offsetFromStart: 2)
        // Yellow0 at tail global 6 (Yellow offset 32: (26+32)%52 == 6)
        state.pawns[yellow0].location = .outerTrack(offsetFromStart: 32)
        // Yellow1 at head global 16 (Yellow offset 42: (26+42)%52 == 16)
        state.pawns[yellow1].location = .outerTrack(offsetFromStart: 42)

        state = MatchReducer.applyRoll(4, to: state).updatedState
        let move = RuleEngine.computeMove(for: state.pawns[red0], roll: 4, in: state)!
        XCTAssertTrue(move.didTakeArrowShortcut)
        XCTAssertTrue(move.grantsArrowBonusRoll)
        XCTAssertEqual(move.tailCapturedPawnIds, [state.pawns[yellow0].id])
        XCTAssertEqual(move.headCapturedPawnIds, [state.pawns[yellow1].id])
        XCTAssertEqual(Set(move.capturedPawnIds), Set([state.pawns[yellow0].id, state.pawns[yellow1].id]))

        let res = MatchReducer.applyMove(move, to: state)
        XCTAssertTrue(res.grantedBonusRoll, "Arrow slide must grant an extra dice roll")
        XCTAssertEqual(res.updatedState.activeSeat, .red)
        XCTAssertEqual(res.updatedState.pawn(id: state.pawns[yellow0].id)?.location, .base)
        XCTAssertEqual(res.updatedState.pawn(id: state.pawns[yellow1].id)?.location, .base)

        // Arrow slide with ZERO captures STILL grants an extra dice roll!
        var emptyArrowState = MatchState(config: config)
        emptyArrowState.pawns[red0].location = .outerTrack(offsetFromStart: 2)
        emptyArrowState = MatchReducer.applyRoll(4, to: emptyArrowState).updatedState
        let cleanSlide = RuleEngine.computeMove(for: emptyArrowState.pawns[red0], roll: 4, in: emptyArrowState)!
        XCTAssertFalse(cleanSlide.isCapture)
        XCTAssertTrue(cleanSlide.grantsArrowBonusRoll)
        let cleanRes = MatchReducer.applyMove(cleanSlide, to: emptyArrowState)
        XCTAssertTrue(cleanRes.grantedBonusRoll)
        XCTAssertEqual(cleanRes.updatedState.activeSeat, .red)
    }

    func testBlitzModeSafeSameColorStackingDoesNotBlockEnemy() {
        let config = MatchConfig.standard(playMode: .passAndPlay, variant: .blitz, playerCount: 2)
        var state = MatchState(config: config)
        XCTAssertEqual(config.variant.pawnsRequiredToWin, 1)
        XCTAssertTrue(config.variant.usesArrowShortcuts)
        XCTAssertEqual(config.variant.stakeMultiplier, 2.0)

        let red0 = state.pawns.firstIndex { $0.seat == .red && $0.slotIndex == 0 }!
        let yellow0 = state.pawns.firstIndex { $0.seat == .yellow && $0.slotIndex == 0 }!
        let yellow1 = state.pawns.firstIndex { $0.seat == .yellow && $0.slotIndex == 1 }!

        // Two Yellow tokens stacked on unsafe global 5 -> mutually safe from capture, yet do NOT block Red!
        state.pawns[yellow0].location = .outerTrack(offsetFromStart: 31) // (26+31)%52 == 5
        state.pawns[yellow1].location = .outerTrack(offsetFromStart: 31)
        state.pawns[red0].location = .outerTrack(offsetFromStart: 2)

        // Red rolling 3 lands on global 5 without capturing safe Yellow pair
        let landOnPair = RuleEngine.computeMove(for: state.pawns[red0], roll: 3, in: state)
        XCTAssertNotNil(landOnPair)
        XCTAssertFalse(landOnPair?.isCapture ?? true, "Blitz safe pair must not be captured")

        // Red rolling 5 passes right over global 5 cleanly
        let passPair = RuleEngine.computeMove(for: state.pawns[red0], roll: 5, in: state)
        XCTAssertNotNil(passPair, "Blitz safe pair must not block enemy passage")
    }

    func testMasterAuthenticJointTokenMovesOnEvenAndAutoSplitsOnSafe() {
        let config = MatchConfig.standard(
            playMode: .passAndPlay,
            variant: .master,
            playerCount: 2,
            masterBlockadeStyle: .jointTokenAuthentic
        )
        var state = MatchState(config: config)
        let red0 = state.pawns.firstIndex { $0.seat == .red && $0.slotIndex == 0 }!
        let red1 = state.pawns.firstIndex { $0.seat == .red && $0.slotIndex == 1 }!

        // Form Joint Token by moving red1 onto red0 at unsafe offset 5
        state.pawns[red0].location = .outerTrack(offsetFromStart: 5)
        state.pawns[red1].location = .outerTrack(offsetFromStart: 2)
        state = MatchReducer.applyRoll(3, to: state).updatedState
        let formMove = RuleEngine.computeMove(for: state.pawns[red1], roll: 3, in: state)!
        XCTAssertTrue(formMove.formsBlockade)
        state = MatchReducer.applyMove(formMove, to: state).updatedState
        XCTAssertEqual(state.pawns[red0].jointPartnerId, state.pawns[red1].id)
        XCTAssertEqual(state.pawns[red1].jointPartnerId, state.pawns[red0].id)

        // Odd roll (3) CANNOT move Joint Token!
        XCTAssertNil(RuleEngine.computeMove(for: state.pawns[red0], roll: 3, in: state))

        // Even roll (6) moves Joint Token by roll/2 = 3 steps: offset 5 -> offset 8 (Star Safe Square!) -> auto-splits!
        let evenMove = RuleEngine.computeMove(for: state.pawns[red0], roll: 6, in: state)!
        XCTAssertEqual(evenMove.jointPartnerPawnId, state.pawns[red1].id)
        XCTAssertEqual(evenMove.toLocation, .outerTrack(offsetFromStart: 8))
        XCTAssertTrue(evenMove.splitsBlockade, "Landing Joint Token on Star Safe Square must auto-split")

        let afterJoint = MatchReducer.applyMove(evenMove, to: state).updatedState
        XCTAssertEqual(afterJoint.pawns[red0].location, .outerTrack(offsetFromStart: 8))
        XCTAssertEqual(afterJoint.pawns[red1].location, .outerTrack(offsetFromStart: 8))
        XCTAssertNil(afterJoint.pawns[red0].jointPartnerId)
        XCTAssertNil(afterJoint.pawns[red1].jointPartnerId)
    }

    func testUndoSpecialUndoAndPermissiveModerationPolicy() {
        let config = MatchConfig.standard(playMode: .passAndPlay, variant: .classic, playerCount: 2, undoEnabled: true)
        var state = MatchState(config: config)
        state.pawns[0].location = .outerTrack(offsetFromStart: 4)

        // Roll a 2, then apply Special High Undo (clamped to 4...6)
        state = MatchReducer.applyRoll(2, to: state).updatedState
        XCTAssertEqual(state.pendingRolls, [2])
        let undone = MatchReducer.applyUndoRoll(kind: .highDice, replacementRoll: 5, to: state)
        XCTAssertNotNil(undone)
        XCTAssertEqual(undone?.roll, 5)
        XCTAssertEqual(undone?.updatedState.pendingRolls, [5])
        XCTAssertEqual(undone?.updatedState.undoUsedThisMatchBySeat[.red], 1)

        // PermissiveTestingModerationPolicy NEVER bans or kicks after 3 visual heart misses
        let policy = PermissiveTestingModerationPolicy()
        XCTAssertFalse(policy.enforcesBans)
        XCTAssertFalse(policy.enforcesTurnMissKick)
        var s = state
        for i in 1...4 {
            let timeout = MatchReducer.recordTurnTimeout(for: .red, policy: policy, in: s)
            s = timeout.updatedState
            if i < 3 {
                XCTAssertEqual(timeout.action, .autoMoveOnly)
            } else {
                XCTAssertEqual(timeout.action, .enableGentleAutoPlay)
                XCTAssertTrue(s.autoPlaySeats.contains(.red))
            }
        }
        XCTAssertNotEqual(s.turnPhase, .matchFinished)
    }

    func testTimedTournamentTiebreakerAndFreePreviewStore() async throws {
        let config = MatchConfig.standard(playMode: .passAndPlay, variant: .timedTournament, playerCount: 2)
        var state = MatchState(config: config)
        state.capturesBySeat[.yellow] = 2
        state.capturesBySeat[.red] = 1
        let ended = MatchReducer.finalizeTimedTournament(state: state)
        XCTAssertEqual(ended.turnPhase, .matchFinished)
        XCTAssertEqual(ended.winner, .seat(.yellow))

        let store = FreePreviewStoreService()
        XCTAssertTrue(store.isFreePreviewMode)
        let catalog = await store.catalog()
        XCTAssertGreaterThanOrEqual(catalog.count, 8)
        let kingPass = catalog.first { $0.kind == .vipKingPass }!
        let receipt = try await store.purchase(kingPass)
        XCTAssertTrue(receipt.isPreviewGrant)

        var profile = OfflinePlayerProfile()
        profile.applyStoreProduct(kingPass)
        XCTAssertTrue(profile.hasVIPKing)
        XCTAssertTrue(profile.craftFusion(CosmeticFusionRecipe.all[0], freePreviewBypass: true))
        XCTAssertEqual(profile.stats.fusionsCrafted, 1)
    }
}
