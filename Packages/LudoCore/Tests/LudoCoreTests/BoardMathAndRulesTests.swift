import XCTest
@testable import LudoCore

final class BoardMathAndRulesTests: XCTestCase {

    func testOuterTrackGeometrySafeSquaresAndArrowShortcuts() {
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

        // Verify exact cross-arm Arrow shortcuts (6->16, 19->29, 32->42, 45->3) never touch Safe Squares or 6x6 Corner Yards
        let pairs = BoardMath.arrowShortcuts.map { ($0.tailGlobal, $0.headGlobal, $0.jumpDistance) }
        XCTAssertEqual(pairs.count, 4)
        XCTAssertEqual(pairs[0].0, 6);  XCTAssertEqual(pairs[0].1, 16); XCTAssertEqual(pairs[0].2, 10)
        XCTAssertEqual(pairs[1].0, 19); XCTAssertEqual(pairs[1].1, 29); XCTAssertEqual(pairs[1].2, 10)
        XCTAssertEqual(pairs[2].0, 32); XCTAssertEqual(pairs[2].1, 42); XCTAssertEqual(pairs[2].2, 10)
        XCTAssertEqual(pairs[3].0, 45); XCTAssertEqual(pairs[3].1, 3);  XCTAssertEqual(pairs[3].2, 10)

        for shortcut in BoardMath.arrowShortcuts {
            XCTAssertFalse(BoardMath.isSafeGlobalIndex(shortcut.tailGlobal))
            XCTAssertFalse(BoardMath.isSafeGlobalIndex(shortcut.headGlobal))
            let tailCoord = BoardMath.outerTrackCoords[shortcut.tailGlobal]
            let headCoord = BoardMath.outerTrackCoords[shortcut.headGlobal]
            // Must cross straight across a 3-column cross arm (either row matches or col matches, never inside 6x6 corner yards)
            XCTAssertTrue(tailCoord.row == headCoord.row || tailCoord.col == headCoord.col)
        }
    }

    func testStackedSixQueueUnprunedBaseExitAutoSelectionAndBonusRolls() {
        let config = MatchConfig.standard(playMode: .passAndPlay, variant: .classic, playerCount: 2)
        var state = MatchState(config: config)
        XCTAssertTrue(state.pawns(for: .red).allSatisfy { $0.location.isInBase })

        // 1. Rolling a 6 banks [6] into pendingRolls and keeps turnPhase == .awaitingRoll before moving any token
        let roll1 = MatchReducer.applyRoll(6, to: state)
        state = roll1.updatedState
        XCTAssertEqual(roll1.evaluation, .bonusRollQueued(queuedRolls: [6]))
        XCTAssertEqual(state.turnPhase, .awaitingRoll)
        XCTAssertEqual(state.pendingRolls, [6])
        XCTAssertEqual(state.consecutiveSixesCount, 1)
        XCTAssertTrue(state.pawns(for: .red).allSatisfy { $0.location.isInBase })

        // 2. Rolling a 4 after 6 keeps BOTH [6, 4] unpruned even though all 4 pawns are currently in Base!
        let roll2 = MatchReducer.applyRoll(4, to: state)
        state = roll2.updatedState
        XCTAssertEqual(state.turnPhase, .awaitingMove)
        XCTAssertEqual(state.pendingRolls, [6, 4], "4 must NOT be pruned in applyRoll when 6 can exit a pawn from Base")
        XCTAssertEqual(state.selectedRollIndex, 0)

        // 3. Even if the user taps the [4] chip (selectedRollIndex = 1) and taps a Base pawn, auto-selection spends [6]!
        state = MatchReducer.selectPendingRoll(at: 1, in: state)
        XCTAssertEqual(state.selectedRollIndex, 1)
        let redBasePawnId = state.pawns(for: .red)[0].id
        let autoResolved = RuleEngine.resolveMoveForPawnTap(pawnId: redBasePawnId, in: state)
        XCTAssertNotNil(autoResolved)
        XCTAssertEqual(autoResolved?.rollIndex, 0, "Tapping a Base pawn while [4] is selected must auto-consume [6]")
        XCTAssertEqual(autoResolved?.move.roll, 6)
        XCTAssertEqual(autoResolved?.move.toLocation, .outerTrack(offsetFromStart: 0))

        // 4. Spend [6]: pawn exits to offset 0, [4] survives post-move pruning and stays in .awaitingMove!
        let move1 = MatchReducer.applyMove(autoResolved!.move, consumedRollIndex: autoResolved!.rollIndex, to: state)
        state = move1.updatedState
        XCTAssertEqual(state.turnPhase, .awaitingMove)
        XCTAssertEqual(state.pendingRolls, [4])
        XCTAssertEqual(state.pawn(id: redBasePawnId)?.location, .outerTrack(offsetFromStart: 0))

        // 5. Spend [4]: pawn advances to offset 4, pendingRolls empties, turn passes to Yellow
        let secondResolved = RuleEngine.resolveMoveForPawnTap(pawnId: redBasePawnId, in: state)
        XCTAssertNotNil(secondResolved)
        XCTAssertEqual(secondResolved?.move.toLocation, .outerTrack(offsetFromStart: 4))
        let move2 = MatchReducer.applyMove(secondResolved!.move, consumedRollIndex: secondResolved!.rollIndex, to: state)
        state = move2.updatedState
        XCTAssertEqual(state.pendingRolls, [])
        XCTAssertEqual(state.turnPhase, .awaitingRoll)
        XCTAssertEqual(state.activeSeat, .yellow)

        // 6. Post-move pruning of dead remaining queued die & earnedBonusRolls on Home Crown (56):
        // Place Red's only remaining non-finished pawn at Home Stretch lane 3 (step 54, needs exact 2 to reach 56; other 3 pawns in Base).
        var endTurnState = MatchState(config: config)
        let redIndices = endTurnState.pawns.indices.filter { endTurnState.pawns[$0].seat == .red }
        endTurnState.pawns[redIndices[0]].location = .homeStretch(laneIndex: 3) // needs exact 2 to finish at 56
        //Suppose Red rolled [6, 2] -> instead let's test [2] finishing at 56 banking earnedBonusRolls!
        let finishRoll = MatchReducer.applyRoll(2, to: endTurnState)
        endTurnState = finishRoll.updatedState
        let finishTap = RuleEngine.resolveMoveForPawnTap(pawnId: endTurnState.pawns[redIndices[0]].id, in: endTurnState)!
        let finishTrans = MatchReducer.applyMove(finishTap.move, consumedRollIndex: finishTap.rollIndex, to: endTurnState)
        XCTAssertTrue(finishTrans.grantedBonusRoll)
        XCTAssertEqual(finishTrans.updatedState.activeSeat, .red, "Finishing a token at Home 56 must grant a bonus roll")
        XCTAssertEqual(finishTrans.updatedState.turnPhase, .awaitingRoll)
        XCTAssertEqual(finishTrans.updatedState.earnedBonusRolls, 0, "Consumed immediately to grant the bonus awaitingRoll")

        // Also test post-move dead remainder die pruning: Red has 1 pawn at lane 3 (needs 2) and 3 in Base, rolls... wait:
        // If Red has 3 pawns already finished and 1 pawn at lane 4 (needs exact 1, overshoots on 5), and had [1, 5] queued:
        var pruneState = MatchState(config: config)
        pruneState.pawns[redIndices[0]].location = .homeStretch(laneIndex: 3) // needs 2 -> finishes; if it moves 1 -> lane 4 (needs 1, so 5 overshoots!)
        pruneState.pendingRolls = [1, 5]
        pruneState.selectedRollIndex = 0
        pruneState.turnPhase = .awaitingMove
        let step1Move = RuleEngine.resolveMoveForPawnTap(pawnId: pruneState.pawns[redIndices[0]].id, in: pruneState)!
        let prunedRes = MatchReducer.applyMove(step1Move.move, consumedRollIndex: step1Move.rollIndex, to: pruneState)
        XCTAssertEqual(prunedRes.discardedRemainderRolls, [5], "Unplayable remainder die [5] must be pruned after moving")
        XCTAssertEqual(prunedRes.updatedState.pendingRolls, [])
        XCTAssertEqual(prunedRes.updatedState.activeSeat, .yellow)
    }

    func testTripleSixBurnsEntireStackBeforeAnyPawnMoves() {
        let config = MatchConfig.standard(playMode: .passAndPlay, variant: .classic, playerCount: 2)
        var state = MatchState(config: config)
        let red0 = state.pawns.firstIndex { $0.seat == .red && $0.slotIndex == 0 }!
        state.pawns[red0].location = .outerTrack(offsetFromStart: 5)
        let snapshotPawns = state.pawns

        state = MatchReducer.applyRoll(6, to: state).updatedState
        XCTAssertEqual(state.pendingRolls, [6])
        XCTAssertEqual(state.turnPhase, .awaitingRoll)

        state = MatchReducer.applyRoll(6, to: state).updatedState
        XCTAssertEqual(state.pendingRolls, [6, 6])
        XCTAssertEqual(state.turnPhase, .awaitingRoll)

        let thirdSix = MatchReducer.applyRoll(6, to: state)
        XCTAssertEqual(thirdSix.evaluation, .tripleSixForfeit(burnedRolls: [6, 6, 6]))
        XCTAssertTrue(thirdSix.turnPassedImmediately)
        XCTAssertEqual(thirdSix.updatedState.pendingRolls, [])
        XCTAssertEqual(thirdSix.updatedState.consecutiveSixesCount, 0)
        XCTAssertEqual(thirdSix.updatedState.earnedBonusRolls, 0)
        XCTAssertEqual(thirdSix.updatedState.activeSeat, .yellow)
        XCTAssertEqual(thirdSix.updatedState.pawns, snapshotPawns, "Zero pawns may move when [6, 6, 6] burns")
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

    func testQuickModeInitialStartPawnDefaultCaptureGateAnd2v2Win() {
        let config = MatchConfig.standard(playMode: .passAndPlay, variant: .quick, playerCount: 2)
        XCTAssertTrue(config.quickCaptureGateEnabled, "Quick Mode must enable Capture-Gate by default")
        var state = MatchState(config: config)

        // Verify each active seat starts Quick Mode with 1 pawn on Start square (offset 0) and 3 in Base
        for seat in config.activeSeats {
            let seatPawns = state.pawns(for: seat)
            XCTAssertEqual(seatPawns.filter { $0.location == .outerTrack(offsetFromStart: 0) }.count, 1)
            XCTAssertEqual(seatPawns.filter { $0.location == .base }.count, 3)
        }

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

        // Capture Yellow pawn at global 51 (Yellow offset 25) from Red offset 50 with roll 1 -> unlocks gate & grants bonus roll
        if let yellowIdx = state.pawns.firstIndex(where: { $0.seat == .yellow && $0.slotIndex == 0 }) {
            state.pawns[yellowIdx].location = .outerTrack(offsetFromStart: 25) // (26 + 25) % 52 == 51
        }
        state = MatchReducer.applyRoll(1, to: state).updatedState
        let captureOnWrap = RuleEngine.computeMove(for: state.pawns[0], roll: 1, in: state)!
        XCTAssertTrue(captureOnWrap.isCapture)
        let moveRes = MatchReducer.applyMove(captureOnWrap, to: state)
        XCTAssertEqual(moveRes.updatedState.capturesBySeat[.red], 1)
        XCTAssertTrue(moveRes.updatedState.canEnterHomeStretch(for: .red))
        XCTAssertTrue(moveRes.grantedBonusRoll)

        // After unlocking gate, finishing 1 single pawn wins Quick Mode immediately
        var postCaptureState = moveRes.updatedState
        postCaptureState.pawns[0].location = .homeStretch(laneIndex: 4)
        postCaptureState = MatchReducer.applyRoll(1, to: postCaptureState).updatedState
        let winMove = RuleEngine.computeMove(for: postCaptureState.pawns[0], roll: 1, in: postCaptureState)!
        let winRes = MatchReducer.applyMove(winMove, to: postCaptureState)
        XCTAssertEqual(winRes.winner, .seat(.red))
        XCTAssertEqual(winRes.updatedState.turnPhase, .matchFinished)

        // In 2v2 Quick Mode, 2 total pawns are required (1 for Red + 1 for Yellow partner)
        let quick2v2 = MatchConfig.standard(playMode: .teamUp2v2, variant: .quick, quickCaptureGateEnabled: false)
        var s2v2 = MatchState(config: quick2v2)
        let r0 = s2v2.pawns.firstIndex { $0.seat == .red && $0.slotIndex == 0 }!
        let y0 = s2v2.pawns.firstIndex { $0.seat == .yellow && $0.slotIndex == 0 }!
        s2v2.pawns[r0].location = .finished
        XCTAssertTrue(s2v2.isSeatCompleted(.red))
        XCTAssertFalse(s2v2.isSeatCompleted(.yellow))
        XCTAssertEqual(s2v2.controlledSeatForCurrentTurn(), .yellow, "Once Red finishes 1 pawn in Quick 2v2, Red rolls for partner Yellow")
        s2v2.pawns[y0].location = .homeStretch(laneIndex: 4)
        s2v2 = MatchReducer.applyRoll(1, to: s2v2).updatedState
        let partnerFinish = RuleEngine.resolveMoveForPawnTap(pawnId: s2v2.pawns[y0].id, in: s2v2)!
        let teamWin = MatchReducer.applyMove(partnerFinish.move, consumedRollIndex: partnerFinish.rollIndex, to: s2v2)
        XCTAssertEqual(teamWin.winner, .team(0))
    }

    func testArrowModeCrossArmJumpsHomeTurnGuardAndHeadCapture() {
        let config = MatchConfig.standard(playMode: .passAndPlay, variant: .arrow, playerCount: 2)
        var state = MatchState(config: config)
        let red0 = state.pawns.firstIndex { $0.seat == .red && $0.slotIndex == 0 }!
        let yellow0 = state.pawns.firstIndex { $0.seat == .yellow && $0.slotIndex == 0 }!

        // 1. Red pawn at offset 2 rolls 4 -> lands exact on tailGlobal 6 -> slides +10 to headGlobal 16 (offset 16)
        // Place Yellow enemy at headGlobal 16 (Yellow offset (16 - 26 + 52) % 52 == 42) to verify capture on head!
        state.pawns[red0].location = .outerTrack(offsetFromStart: 2)
        state.pawns[yellow0].location = .outerTrack(offsetFromStart: 42) // (26 + 42) % 52 == 16
        let slideMove = RuleEngine.computeMove(for: state.pawns[red0], roll: 4, in: state)
        XCTAssertNotNil(slideMove)
        XCTAssertTrue(slideMove?.didTakeArrowShortcut ?? false)
        XCTAssertEqual(slideMove?.toLocation, .outerTrack(offsetFromStart: 16))
        XCTAssertEqual(slideMove?.capturedPawnIds, [state.pawns[yellow0].id], "Enemy on headGlobal 16 must be captured on Arrow slide")
        XCTAssertEqual(slideMove?.path.last, .outerTrack(offsetFromStart: 16))

        // 2. Passing OVER tailGlobal 6 without landing exact (offset 2 + roll 5 -> offset 7) must NOT trigger Arrow shortcut
        let passOver = RuleEngine.computeMove(for: state.pawns[red0], roll: 5, in: state)
        XCTAssertFalse(passOver?.didTakeArrowShortcut ?? true)
        XCTAssertEqual(passOver?.toLocation, .outerTrack(offsetFromStart: 7))

        // 3. Home-Stretch Turn Guard (`offset + 10 <= 50`):
        // Blue's arrow tail is global 45, which is Red's offset 45 (5 steps before Red's Home turn at 50).
        // Red landing on offset 45 MUST NOT jump +10 (45 + 10 = 55 > 50), preserving Red's Home Stretch entrance!
        state.pawns[red0].location = .outerTrack(offsetFromStart: 42)
        let nearHomeMove = RuleEngine.computeMove(for: state.pawns[red0], roll: 3, in: state)
        XCTAssertNotNil(nearHomeMove)
        XCTAssertFalse(nearHomeMove?.didTakeArrowShortcut ?? true, "Arrow at offset 45 must not skip own Home Stretch turn at 50")
        XCTAssertEqual(nearHomeMove?.toLocation, .outerTrack(offsetFromStart: 45))
    }

    func testMasterModeTwinBlockadeCaptureGateAndMandatoryCapture() {
        let config = MatchConfig.standard(playMode: .passAndPlay, variant: .master, playerCount: 4)
        var state = MatchState(config: config)

        // 0. Master Mode enforces Capture-Gate before entering Home Stretch (`51...55`)
        XCTAssertTrue(state.config.enforcesCaptureGate)
        XCTAssertFalse(state.canEnterHomeStretch(for: .red))
        state.pawns[0].location = .outerTrack(offsetFromStart: 50)
        XCTAssertEqual(RuleEngine.computeMove(for: state.pawns[0], roll: 1, in: state)?.toLocation, .outerTrack(offsetFromStart: 51))
        state.capturesBySeat[.red] = 1
        XCTAssertTrue(state.canEnterHomeStretch(for: .red))
        XCTAssertEqual(RuleEngine.computeMove(for: state.pawns[0], roll: 1, in: state)?.toLocation, .homeStretch(laneIndex: 0))
        state.pawns[0].location = .base
        state.capturesBySeat[.red] = 0

        // 1. Safe Square non-blockade rule: two Yellow pawns on Red's Start (global 0) do NOT block Red Base exit or passage
        let yellowIndices = state.pawns.indices.filter { state.pawns[$0].seat == .yellow }
        state.pawns[yellowIndices[0]].location = .outerTrack(offsetFromStart: 26) // (26+26)%52 == 0 (Red Start, Safe)
        state.pawns[yellowIndices[1]].location = .outerTrack(offsetFromStart: 26)
        XCTAssertNil(RuleEngine.blockadeOwner(at: 0, in: state), "Safe Squares must never form Twin Blockades")
        XCTAssertFalse(RuleEngine.legalMoves(for: .red, roll: 6, in: state).isEmpty)

        // 2. Non-Safe Square Twin Blockade at global 51:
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

    func testThreePlayerContinueForPodiumEndsAtCountMinusOne() {
        let config = MatchConfig.standard(
            playMode: .passAndPlay,
            variant: .classic,
            playerCount: 3, // Red, Green, Yellow
            continueForPodium: true
        )
        var state = MatchState(config: config)
        let redIdx = state.pawns.indices.filter { state.pawns[$0].seat == .red }
        let greenIdx = state.pawns.indices.filter { state.pawns[$0].seat == .green }

        // Red has 3 finished and 1 at lane 4 (needs 1)
        for i in 0..<3 { state.pawns[redIdx[i]].location = .finished }
        state.pawns[redIdx[3]].location = .homeStretch(laneIndex: 4)

        // Green has 3 finished and 1 at lane 4 (needs 1)
        for i in 0..<3 { state.pawns[greenIdx[i]].location = .finished }
        state.pawns[greenIdx[3]].location = .homeStretch(laneIndex: 4)

        // 1. Red finishes 1st place -> match continues for 2nd place (Green vs Yellow)!
        state = MatchReducer.applyRoll(1, to: state).updatedState
        let redFinish = RuleEngine.resolveMoveForPawnTap(pawnId: state.pawns[redIdx[3]].id, in: state)!
        let afterRed = MatchReducer.applyMove(redFinish.move, consumedRollIndex: redFinish.rollIndex, to: state)
        state = afterRed.updatedState
        XCTAssertNil(afterRed.winner, "3P Podium match must continue after 1st place finishes")
        XCTAssertEqual(state.finishedSeatsOrder, [.red])
        XCTAssertEqual(state.activeSeat, .green)

        // 2. Green finishes 2nd place (`activeSeats.count - 1 == 2`) -> match ends immediately & auto-assigns Yellow 3rd!
        state = MatchReducer.applyRoll(1, to: state).updatedState
        let greenFinish = RuleEngine.resolveMoveForPawnTap(pawnId: state.pawns[greenIdx[3]].id, in: state)!
        let afterGreen = MatchReducer.applyMove(greenFinish.move, consumedRollIndex: greenFinish.rollIndex, to: state)
        XCTAssertEqual(afterGreen.winner, .seat(.red))
        XCTAssertEqual(afterGreen.updatedState.turnPhase, .matchFinished)
        XCTAssertEqual(afterGreen.updatedState.finishedSeatsOrder, [.red, .green, .yellow])
    }

    func testTwoVsTwoPartnerSharingAndRollover() {
        let config2v2 = MatchConfig.standard(playMode: .teamUp2v2, variant: .master)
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
