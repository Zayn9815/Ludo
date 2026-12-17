import XCTest
@testable import LudoCore

final class BoardMathAndRulesTests: XCTestCase {

    func testOuterTrackGeometryAndSafeSquares() {
        XCTAssertEqual(BoardMath.outerTrackCoords.count, 52)
        XCTAssertEqual(Set(BoardMath.outerTrackCoords).count, 52, "All 52 outer track squares must be unique")
        XCTAssertEqual(BoardMath.safeGlobalIndices, [0, 8, 13, 21, 26, 34, 39, 47])
        XCTAssertEqual(BoardMath.startGlobalIndices, [0, 13, 26, 39])
        XCTAssertEqual(BoardMath.starGlobalIndices, [8, 21, 34, 47])

        // Verify exact 0...51 start offsets and rotational symmetry
        XCTAssertEqual(BoardMath.globalTrackIndex(for: .red, offsetFromStart: 0), 0)
        XCTAssertEqual(BoardMath.globalTrackIndex(for: .green, offsetFromStart: 0), 13)
        XCTAssertEqual(BoardMath.globalTrackIndex(for: .yellow, offsetFromStart: 0), 26)
        XCTAssertEqual(BoardMath.globalTrackIndex(for: .blue, offsetFromStart: 0), 39)
        XCTAssertEqual(BoardMath.globalTrackIndex(for: .red, offsetFromStart: 50), 50)
        XCTAssertEqual(BoardMath.globalTrackIndex(for: .red, offsetFromStart: 51), 51)
    }

    func testExactHomeEntry0To56AndOvershootRejection() {
        let config = MatchConfig.standard(playMode: .passAndPlay, variant: .classic, playerCount: 2)
        var state = MatchState(config: config)

        // Base exit requires exact 6 -> lands on step 0 (Start square)
        XCTAssertTrue(RuleEngine.legalMoves(for: .red, roll: 5, in: state).isEmpty)
        let exitMoves = RuleEngine.legalMoves(for: .red, roll: 6, in: state)
        XCTAssertEqual(exitMoves.count, 4)
        XCTAssertEqual(exitMoves[0].toLocation, .outerTrack(offsetFromStart: 0))
        XCTAssertEqual(exitMoves[0].toLocation.canonicalStep, 0)

        // Place Red pawn 0 at step 50 (turning square): roll 1 -> Home Stretch lane 0 (step 51), roll 6 -> Finished (step 56)
        state.pawns[0].location = .outerTrack(offsetFromStart: 50)
        let turnIn1 = RuleEngine.computeMove(for: state.pawns[0], roll: 1, in: state)
        XCTAssertEqual(turnIn1?.toLocation, .homeStretch(laneIndex: 0))
        XCTAssertEqual(turnIn1?.toLocation.canonicalStep, 51)

        let exactFinishFrom50 = RuleEngine.computeMove(for: state.pawns[0], roll: 6, in: state)
        XCTAssertEqual(exactFinishFrom50?.toLocation, .finished)
        XCTAssertEqual(exactFinishFrom50?.toLocation.canonicalStep, 56)

        // Place at step 54 (laneIndex 3): roll 2 -> exact finish (56); roll 3 -> overshoot rejected
        state.pawns[0].location = .homeStretch(laneIndex: 3)
        XCTAssertEqual(RuleEngine.computeMove(for: state.pawns[0], roll: 2, in: state)?.toLocation, .finished)
        XCTAssertNil(RuleEngine.computeMove(for: state.pawns[0], roll: 3, in: state))
    }

    func testOneVsOneDiagonalSeating() {
        let config = MatchConfig.standard(playMode: .passAndPlay, variant: .classic, playerCount: 2)
        XCTAssertEqual(config.activeSeats, [.red, .yellow], "1v1 must seat players in diagonally opposite corners (Red 0 & Yellow 2)")

        let botConfig = MatchConfig.standard(playMode: .vsBots, variant: .master, playerCount: 2)
        XCTAssertEqual(botConfig.activeSeats, [.red, .yellow])
        XCTAssertEqual(botConfig.seatConfig(for: .red)?.controller, .human)
        XCTAssertEqual(botConfig.seatConfig(for: .yellow)?.controller, .bot)
    }

    func testQuickCaptureGateOuterLoopingAndPostCaptureHomeEntry() {
        let config = MatchConfig.standard(playMode: .passAndPlay, variant: .quick, playerCount: 2, quickCaptureGateEnabled: true)
        var state = MatchState(config: config)

        // Put Red pawn 0 at offset 50 with 0 captures -> rolling 1 must wrap to outer square 51 (NOT Home Stretch 51!)
        state.pawns[0].location = .outerTrack(offsetFromStart: 50)
        XCTAssertFalse(state.canEnterHomeStretch(for: .red))

        let wrap1 = RuleEngine.computeMove(for: state.pawns[0], roll: 1, in: state)
        XCTAssertEqual(wrap1?.toLocation, .outerTrack(offsetFromStart: 51))
        XCTAssertTrue(wrap1?.toLocation.isOnOuterWrapSquare ?? false)
        XCTAssertFalse(wrap1?.toLocation.isInHomeStretch ?? true)
        XCTAssertEqual(BoardMath.globalTrackIndex(for: .red, location: wrap1!.toLocation), 51)

        // From offset 50, rolling 2 walks 51 -> 0 (Red Start square)
        let wrap2 = RuleEngine.computeMove(for: state.pawns[0], roll: 2, in: state)
        XCTAssertEqual(wrap2?.path, [.outerTrack(offsetFromStart: 51), .outerTrack(offsetFromStart: 0)])
        XCTAssertEqual(wrap2?.toLocation, .outerTrack(offsetFromStart: 0))

        // From wrap square 51, rolling 1 moves cleanly to outer offset 0
        state.pawns[0].location = .outerTrack(offsetFromStart: 51)
        let fromWrap = RuleEngine.computeMove(for: state.pawns[0], roll: 1, in: state)
        XCTAssertEqual(fromWrap?.toLocation, .outerTrack(offsetFromStart: 0))

        // Place Yellow enemy pawn on unsafe square global 51 (Yellow offset 25) and capture it from Red offset 50 with roll 1
        state.pawns[0].location = .outerTrack(offsetFromStart: 50)
        if let yellowIdx = state.pawns.firstIndex(where: { $0.seat == .yellow }) {
            state.pawns[yellowIdx].location = .outerTrack(offsetFromStart: 25) // (26 + 25) % 52 == 51
        }
        let captureOnWrap = RuleEngine.computeMove(for: state.pawns[0], roll: 1, in: state)
        XCTAssertTrue(captureOnWrap?.isCapture ?? false)
        state.pendingRoll = 1
        let moveRes = MatchReducer.applyMove(captureOnWrap!, to: state)
        XCTAssertEqual(moveRes.updatedState.capturesBySeat[.red], 1)
        XCTAssertTrue(moveRes.updatedState.canEnterHomeStretch(for: .red))
        XCTAssertTrue(moveRes.grantedBonusRoll)

        // Now after returning to offset 50 with >= 1 capture, rolling 1 enters colored Home Stretch lane 0 (step 51)
        var postCaptureState = moveRes.updatedState
        postCaptureState.pawns[0].location = .outerTrack(offsetFromStart: 50)
        let homeEntry = RuleEngine.computeMove(for: postCaptureState.pawns[0], roll: 1, in: postCaptureState)
        XCTAssertEqual(homeEntry?.toLocation, .homeStretch(laneIndex: 0))
        XCTAssertTrue(homeEntry?.toLocation.isInHomeStretch ?? false)
    }

    func testMasterModeTwinBlockadeFriendlyPassEnemyBlockWrapAndMandatoryCapture() {
        let config = MatchConfig.standard(playMode: .passAndPlay, variant: .master, playerCount: 4)
        var state = MatchState(config: config)

        // 1. Safe Square non-blockade rule: two Yellow pawns on Red's Start (global 0) do NOT block Red Base exit or passage
        let yellowIndices = state.pawns.indices.filter { state.pawns[$0].seat == .yellow }
        state.pawns[yellowIndices[0]].location = .outerTrack(offsetFromStart: 26) // (26+26)%52 == 0 (Red Start, Safe)
        state.pawns[yellowIndices[1]].location = .outerTrack(offsetFromStart: 26)
        XCTAssertNil(RuleEngine.blockadeOwner(at: 0, in: state), "Safe Squares must never form Twin Blockades")
        XCTAssertFalse(RuleEngine.legalMoves(for: .red, roll: 6, in: state).isEmpty)

        // 2. Non-Safe Square Twin Blockade at global 51 (Red wrap / Yellow offset 25 / Green offset 38):
        // Yellow forms a Twin Blockade at global 51; Green approaching from global 49 (offset 36) cannot land on (roll 2) OR pass over (roll 6)
        state.pawns[yellowIndices[0]].location = .outerTrack(offsetFromStart: 25) // global 51
        state.pawns[yellowIndices[1]].location = .outerTrack(offsetFromStart: 25) // global 51
        XCTAssertEqual(RuleEngine.blockadeOwner(at: 51, in: state), .yellow)

        let greenIndices = state.pawns.indices.filter { state.pawns[$0].seat == .green }
        state.pawns[greenIndices[0]].location = .outerTrack(offsetFromStart: 36) // global 49
        XCTAssertNil(RuleEngine.computeMove(for: state.pawns[greenIndices[0]], roll: 2, in: state), "Enemy cannot land on blockade")
        XCTAssertNil(RuleEngine.computeMove(for: state.pawns[greenIndices[0]], roll: 6, in: state), "Enemy cannot pass over blockade even on 6")

        // 3. Friendly pass-through: Yellow's 3rd pawn behind its own blockade at global 50 (offset 24) CAN pass through global 51
        state.pawns[yellowIndices[2]].location = .outerTrack(offsetFromStart: 24) // global 50
        let friendlyPass = RuleEngine.computeMove(for: state.pawns[yellowIndices[2]], roll: 3, in: state)
        XCTAssertNotNil(friendlyPass, "Owner's friendly pawn must be able to pass through its own blockade")

        // 4. Owner can leave/split their own blockade
        let splitMove = RuleEngine.computeMove(for: state.pawns[yellowIndices[0]], roll: 2, in: state)
        XCTAssertNotNil(splitMove)
        XCTAssertTrue(splitMove?.splitsBlockade ?? false)

        // 5. Mandatory capture takes priority over non-capture moves (including exiting Base on a 6)
        var capState = MatchState(config: config)
        let red0 = capState.pawns.firstIndex { $0.seat == .red && $0.slotIndex == 0 }!
        let green0 = capState.pawns.firstIndex { $0.seat == .green && $0.slotIndex == 0 }!
        capState.pawns[red0].location = .outerTrack(offsetFromStart: 1) // global 1
        capState.pawns[green0].location = .outerTrack(offsetFromStart: 46) // (13+46)%52 == 7 (unsafe)
        // Red rolls 6: pawns 1,2,3 could exit base, OR pawn 0 can capture Green at global 7 (1 + 6 = 7).
        let masterMovesOnSix = RuleEngine.legalMoves(for: .red, roll: 6, in: capState)
        XCTAssertEqual(masterMovesOnSix.count, 1)
        XCTAssertEqual(masterMovesOnSix[0].pawnId, capState.pawns[red0].id)
        XCTAssertTrue(masterMovesOnSix[0].isCapture)

        // 6. All-blocked no-freeze safeguard: all 4 Red pawns trapped behind enemy blockade -> turn passes cleanly
        var blockedState = MatchState(config: config)
        let yIdx = blockedState.pawns.indices.filter { blockedState.pawns[$0].seat == .yellow }
        blockedState.pawns[yIdx[0]].location = .outerTrack(offsetFromStart: 28) // global 2 (unsafe)
        blockedState.pawns[yIdx[1]].location = .outerTrack(offsetFromStart: 28)
        for idx in blockedState.pawns.indices where blockedState.pawns[idx].seat == .red {
            blockedState.pawns[idx].location = .outerTrack(offsetFromStart: 1) // global 1, directly behind blockade at 2
        }
        let rollRes = MatchReducer.applyRoll(4, to: blockedState)
        XCTAssertEqual(rollRes.evaluation, .noLegalMoves)
        XCTAssertTrue(rollRes.turnPassedImmediately)
        XCTAssertEqual(rollRes.updatedState.activeSeat, .green)
    }

    func testTripleSixForfeitAndTwoVsTwoPartnerRollover() {
        // Triple-6 forfeit immediately passes turn
        let config2v2 = MatchConfig.standard(playMode: .teamUp2v2, variant: .master)
        var state = MatchState(config: config2v2)
        state.consecutiveSixesCount = 2
        let forfeit = MatchReducer.applyRoll(6, to: state)
        XCTAssertEqual(forfeit.evaluation, .tripleSixForfeit)
        XCTAssertTrue(forfeit.turnPassedImmediately)
        XCTAssertEqual(forfeit.updatedState.consecutiveSixesCount, 0)
        XCTAssertEqual(forfeit.updatedState.activeSeat, .green)

        // 2v2 Teammates share squares safely & pass through allied Twin Blockades in Master Mode
        var allyState = MatchState(config: config2v2)
        let redIdx = allyState.pawns.indices.filter { allyState.pawns[$0].seat == .red }
        let yellowIdx = allyState.pawns.indices.filter { allyState.pawns[$0].seat == .yellow }
        allyState.pawns[redIdx[0]].location = .outerTrack(offsetFromStart: 3) // global 3
        allyState.pawns[redIdx[1]].location = .outerTrack(offsetFromStart: 3) // Red blockade on global 3
        allyState.pawns[yellowIdx[0]].location = .outerTrack(offsetFromStart: 28) // global 2

        let partnerShare = RuleEngine.computeMove(for: allyState.pawns[yellowIdx[0]], roll: 1, in: allyState)
        XCTAssertNotNil(partnerShare, "2v2 teammate must safely land on partner's blockade")
        XCTAssertFalse(partnerShare?.isCapture ?? true, "2v2 teammates must never capture each other")

        let partnerPass = RuleEngine.computeMove(for: allyState.pawns[yellowIdx[0]], roll: 3, in: allyState)
        XCTAssertNotNil(partnerPass, "2v2 teammate must pass through partner's blockade")

        // 2v2 Partner rollover once Red finishes all 4 pawns
        for idx in redIdx {
            allyState.pawns[idx].location = .finished
        }
        allyState.activeSeat = .red
        XCTAssertEqual(allyState.controlledSeatForCurrentTurn(), .yellow)
        let rolloverEval = RuleEngine.evaluateRoll(2, in: allyState)
        if case .moves(let moves) = rolloverEval {
            XCTAssertTrue(moves.allSatisfy { $0.seat == .yellow })
        } else {
            XCTFail("Red's roll should control Yellow teammate's remaining pawns")
        }
    }
}
