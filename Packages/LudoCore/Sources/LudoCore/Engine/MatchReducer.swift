import Foundation

public struct RollTransitionResult: Sendable, Equatable {
    public let roll: Int
    public let evaluation: RollEvaluation
    public let updatedState: MatchState
    public let turnPassedImmediately: Bool

    public init(roll: Int, evaluation: RollEvaluation, updatedState: MatchState, turnPassedImmediately: Bool) {
        self.roll = roll
        self.evaluation = evaluation
        self.updatedState = updatedState
        self.turnPassedImmediately = turnPassedImmediately
    }
}

public struct MoveTransitionResult: Sendable, Equatable {
    public let move: LegalMove
    public let consumedRollIndex: Int?
    public let discardedRemainderRolls: [Int]
    public let updatedState: MatchState
    public let grantedBonusRoll: Bool
    public let capturedPaths: [Int: [PawnLocation]]
    public let winner: MatchWinner?

    public init(
        move: LegalMove,
        consumedRollIndex: Int? = nil,
        discardedRemainderRolls: [Int] = [],
        updatedState: MatchState,
        grantedBonusRoll: Bool,
        capturedPaths: [Int: [PawnLocation]],
        winner: MatchWinner?
    ) {
        self.move = move
        self.consumedRollIndex = consumedRollIndex
        self.discardedRemainderRolls = discardedRemainderRolls
        self.updatedState = updatedState
        self.grantedBonusRoll = grantedBonusRoll
        self.capturedPaths = capturedPaths
        self.winner = winner
    }
}

/// Pure state reducer applying stacked-6 rolls, multi-die selection, pawn moves, bonus rolls, and podium completion onto `MatchState`.
public enum MatchReducer {
    /// Applies a locked dice roll (`1...6`) to `state`:
    /// - Rolling `6` appends `6` to `pendingRolls`, increments `consecutiveSixesCount`, and stays in `.awaitingRoll` before moving any token.
    /// - Rolling `[6, 6, 6]` triggers `.tripleSixForfeit`, clears `pendingRolls` & `earnedBonusRolls`, and passes the turn with zero premature moves.
    /// - Rolling `1...5` keeps ALL dice in `pendingRolls` unpruned whenever at least 1 queued die has a legal move on the current board,
    ///   transitions to `.awaitingMove`, and sets `selectedRollIndex` to the first playable die.
    public static func applyRoll(
        _ roll: Int,
        to state: MatchState,
        timestamp: Date = Date()
    ) -> RollTransitionResult {
        var next = state
        next.updatedAt = timestamp

        guard (1...6).contains(roll), state.turnPhase != .matchFinished else {
            return RollTransitionResult(
                roll: roll,
                evaluation: .noLegalMoves,
                updatedState: next,
                turnPassedImmediately: false
            )
        }

        next.pendingRolls.append(roll)

        if roll == 6 {
            next.consecutiveSixesCount = state.consecutiveSixesCount + 1
            if next.consecutiveSixesCount >= 3 {
                let burned = next.pendingRolls
                next.pendingRolls = []
                next.selectedRollIndex = 0
                next.consecutiveSixesCount = 0
                next.earnedBonusRolls = 0
                next.turnPhase = .awaitingRoll
                next.activeSeat = next.nextTurnSeat(after: state.activeSeat)
                next.turnNumber += 1
                return RollTransitionResult(
                    roll: roll,
                    evaluation: .tripleSixForfeit(burnedRolls: burned),
                    updatedState: next,
                    turnPassedImmediately: true
                )
            } else {
                next.turnPhase = .awaitingRoll
                return RollTransitionResult(
                    roll: roll,
                    evaluation: .bonusRollQueued(queuedRolls: next.pendingRolls),
                    updatedState: next,
                    turnPassedImmediately: false
                )
            }
        }

        // Non-6 roll: check if ANY die in `next.pendingRolls` is currently playable.
        // CRITICAL: Never prune unplayable dice here if >= 1 die is playable (e.g. `[6, 4]` from `.base`: `4` becomes legal after `6` exits!).
        let playableIndices = RuleEngine.playableRollIndices(in: next)
        if let firstPlayableIndex = playableIndices.first {
            next.selectedRollIndex = firstPlayableIndex
            next.turnPhase = .awaitingMove
            let controlledSeat = next.controlledSeatForCurrentTurn()
            let selectedMoves = RuleEngine.legalMoves(
                for: controlledSeat,
                roll: next.pendingRolls[firstPlayableIndex],
                in: next
            )
            return RollTransitionResult(
                roll: roll,
                evaluation: .moves(selectedMoves),
                updatedState: next,
                turnPassedImmediately: false
            )
        } else {
            // Zero dice in `pendingRolls` are playable on the current board.
            next.pendingRolls = []
            next.selectedRollIndex = 0
            next.consecutiveSixesCount = 0

            let controlledSeat = next.controlledSeatForCurrentTurn()
            if next.earnedBonusRolls > 0 && !next.isSeatCompleted(controlledSeat) {
                next.earnedBonusRolls -= 1
                next.turnPhase = .awaitingRoll
                return RollTransitionResult(
                    roll: roll,
                    evaluation: .noLegalMoves,
                    updatedState: next,
                    turnPassedImmediately: false
                )
            } else {
                next.earnedBonusRolls = 0
                next.turnPhase = .awaitingRoll
                next.activeSeat = next.nextTurnSeat(after: state.activeSeat)
                next.turnNumber += 1
                return RollTransitionResult(
                    roll: roll,
                    evaluation: .noLegalMoves,
                    updatedState: next,
                    turnPassedImmediately: true
                )
            }
        }
    }

    /// Switches `selectedRollIndex` when the player taps a queued die chip in `pendingRolls`.
    public static func selectPendingRoll(at index: Int, in state: MatchState) -> MatchState {
        guard state.turnPhase == .awaitingMove, state.pendingRolls.indices.contains(index) else {
            return state
        }
        var next = state
        next.selectedRollIndex = index
        return next
    }

    /// Applies a validated `LegalMove` to `state`, spending the matched die from `pendingRolls`,
    /// pruning dead remainder dice on the updated board, banking bonus rolls on Capture / Home (`56`),
    /// and checking win / 3P-4P podium termination.
    public static func applyMove(
        _ move: LegalMove,
        consumedRollIndex: Int? = nil,
        to state: MatchState,
        timestamp: Date = Date()
    ) -> MoveTransitionResult {
        var next = state
        next.updatedAt = timestamp

        // 1. Spend the consumed die from `pendingRolls`
        var resolvedIndex: Int?
        if let consumedRollIndex, next.pendingRolls.indices.contains(consumedRollIndex) {
            resolvedIndex = consumedRollIndex
        } else if move.roll > 0,
                  next.pendingRolls.indices.contains(next.selectedRollIndex),
                  next.pendingRolls[next.selectedRollIndex] == move.roll {
            resolvedIndex = next.selectedRollIndex
        } else if move.roll > 0, let found = next.pendingRolls.firstIndex(of: move.roll) {
            resolvedIndex = found
        } else if next.pendingRolls.indices.contains(next.selectedRollIndex) {
            resolvedIndex = next.selectedRollIndex
        } else if !next.pendingRolls.isEmpty {
            resolvedIndex = 0
        }

        if let idx = resolvedIndex, next.pendingRolls.indices.contains(idx) {
            next.pendingRolls.remove(at: idx)
        }

        var capturedPaths: [Int: [PawnLocation]] = [:]

        // 2. Move active pawn
        if let idx = next.pawns.firstIndex(where: { $0.id == move.pawnId }) {
            next.pawns[idx].location = move.toLocation
        }

        // 3. Send captured enemy pawns back to base
        for capturedId in move.capturedPawnIds {
            if let idx = next.pawns.firstIndex(where: { $0.id == capturedId }) {
                let previousLocation = next.pawns[idx].location
                capturedPaths[capturedId] = RuleEngine.backwardCaptureZipPath(from: previousLocation)
                next.pawns[idx].location = .base
            }
        }

        if move.isCapture {
            next.capturesBySeat[state.activeSeat, default: 0] += move.capturedPawnIds.count
            next.earnedBonusRolls += 1
        }

        if move.reachesHome {
            next.earnedBonusRolls += 1
        }

        // 4. Track newly finished seat & evaluate match completion / 3P-4P podium completion
        let movedSeat = move.seat
        if next.isSeatCompleted(movedSeat), !next.finishedSeatsOrder.contains(movedSeat) {
            next.finishedSeatsOrder.append(movedSeat)
        }

        if let winner = evaluateWinnerAndFinalizePodium(in: &next, movedSeat: movedSeat) {
            next.winner = winner
            next.pendingRolls = []
            next.selectedRollIndex = 0
            next.earnedBonusRolls = 0
            next.consecutiveSixesCount = 0
            next.turnPhase = .matchFinished
            return MoveTransitionResult(
                move: move,
                consumedRollIndex: resolvedIndex,
                discardedRemainderRolls: [],
                updatedState: next,
                grantedBonusRoll: false,
                capturedPaths: capturedPaths,
                winner: winner
            )
        }

        // If `activeSeat` just finished in a 3P/4P `continueForPodium` match while 2+ players remain, pass turn cleanly.
        if next.config.playMode != .teamUp2v2 && next.isSeatCompleted(state.activeSeat) {
            let discarded = next.pendingRolls
            next.pendingRolls = []
            next.selectedRollIndex = 0
            next.earnedBonusRolls = 0
            next.consecutiveSixesCount = 0
            next.activeSeat = next.nextTurnSeat(after: state.activeSeat)
            next.turnPhase = .awaitingRoll
            next.turnNumber += 1
            return MoveTransitionResult(
                move: move,
                consumedRollIndex: resolvedIndex,
                discardedRemainderRolls: discarded,
                updatedState: next,
                grantedBonusRoll: false,
                capturedPaths: capturedPaths,
                winner: nil
            )
        }

        // 5. Re-evaluate remaining `pendingRolls` on the updated board and prune dead dice with zero legal moves.
        let nextControlled = next.controlledSeatForCurrentTurn()
        var survivingRolls: [Int] = []
        var discardedRolls: [Int] = []
        for die in next.pendingRolls {
            if !RuleEngine.legalMoves(for: nextControlled, roll: die, in: next).isEmpty {
                survivingRolls.append(die)
            } else {
                discardedRolls.append(die)
            }
        }
        next.pendingRolls = survivingRolls

        if !next.pendingRolls.isEmpty {
            next.selectedRollIndex = min(next.selectedRollIndex, next.pendingRolls.count - 1)
            next.turnPhase = .awaitingMove
            return MoveTransitionResult(
                move: move,
                consumedRollIndex: resolvedIndex,
                discardedRemainderRolls: discardedRolls,
                updatedState: next,
                grantedBonusRoll: false,
                capturedPaths: capturedPaths,
                winner: nil
            )
        }

        // 6. `pendingRolls` is now empty: consume earned bonus roll (from capture or Home 56) if banked, else advance turn.
        next.selectedRollIndex = 0
        if next.earnedBonusRolls > 0 {
            next.earnedBonusRolls -= 1
            next.consecutiveSixesCount = 0
            next.turnPhase = .awaitingRoll
            return MoveTransitionResult(
                move: move,
                consumedRollIndex: resolvedIndex,
                discardedRemainderRolls: discardedRolls,
                updatedState: next,
                grantedBonusRoll: true,
                capturedPaths: capturedPaths,
                winner: nil
            )
        } else {
            next.consecutiveSixesCount = 0
            next.activeSeat = next.nextTurnSeat(after: state.activeSeat)
            next.turnPhase = .awaitingRoll
            next.turnNumber += 1
            return MoveTransitionResult(
                move: move,
                consumedRollIndex: resolvedIndex,
                discardedRemainderRolls: discardedRolls,
                updatedState: next,
                grantedBonusRoll: false,
                capturedPaths: capturedPaths,
                winner: nil
            )
        }
    }

    private static func evaluateWinnerAndFinalizePodium(in state: inout MatchState, movedSeat: Seat) -> MatchWinner? {
        if state.config.playMode == .teamUp2v2 {
            let partner = movedSeat.teammate
            if state.isSeatCompleted(movedSeat) && state.isSeatCompleted(partner) {
                return .team(movedSeat.teamIndex)
            }
            return nil
        } else {
            let activeSeats = state.config.activeSeats
            if state.config.continueForPodium && activeSeats.count >= 3 {
                // End match immediately once `activeSeats.count - 1` seats finish, auto-assigning the remaining seat last place.
                if state.finishedSeatsOrder.count >= (activeSeats.count - 1) {
                    for seat in activeSeats where !state.finishedSeatsOrder.contains(seat) {
                        state.finishedSeatsOrder.append(seat)
                    }
                    if let champion = state.finishedSeatsOrder.first {
                        return .seat(champion)
                    }
                }
                return nil
            } else {
                if state.isSeatCompleted(movedSeat) {
                    return .seat(state.finishedSeatsOrder.first ?? movedSeat)
                }
                return nil
            }
        }
    }
}
