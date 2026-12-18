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

/// Pure deterministic state reducer supporting stacked-6 dice queues, Arrow extra rolls,
/// Master Authentic Joint Tokens, 2v2 Duo Dash streaks, post-roll Undo / Special Undo (High/Low),
/// non-kicking 3-heart Turn-Miss handling (via `ModerationPolicy`), and 8-Minute Timed finalization.
public enum MatchReducer {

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

        // Save pre-roll snapshot for optional post-roll Undo / Special Undo
        next.lastRollUndoSnapshot = UndoRollSnapshot(
            seat: state.activeSeat,
            previousPendingRolls: state.pendingRolls,
            previousSelectedRollIndex: state.selectedRollIndex,
            previousConsecutiveSixes: state.consecutiveSixesCount,
            previousEarnedBonusRolls: state.earnedBonusRolls,
            rolledFace: roll
        )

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
                next.lastRollUndoSnapshot = nil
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
                if next.config.playMode == .teamUp2v2 {
                    let team = state.activeSeat.teamIndex
                    next.duoDashStreakByTeam[team] = min(4, (next.duoDashStreakByTeam[team] ?? 0) + 1)
                }
                return RollTransitionResult(
                    roll: roll,
                    evaluation: .bonusRollQueued(queuedRolls: next.pendingRolls),
                    updatedState: next,
                    turnPassedImmediately: false
                )
            }
        }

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
            next.pendingRolls = []
            next.selectedRollIndex = 0
            next.consecutiveSixesCount = 0
            next.lastRollUndoSnapshot = nil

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

    /// Rewinds the immediately preceding roll using `lastRollUndoSnapshot` and applies a freshly rolled `replacementRoll`
    /// clamped cleanly to `kind.rollRange` (Normal `1...6`, High `4...6`, Low `1...3`).
    public static func applyUndoRoll(
        kind: UndoRollKind,
        replacementRoll: Int,
        to state: MatchState,
        timestamp: Date = Date()
    ) -> RollTransitionResult? {
        guard state.config.undoEnabled,
              state.turnPhase != .matchFinished,
              let snapshot = state.lastRollUndoSnapshot,
              snapshot.seat == state.activeSeat else { return nil }

        let clampedRoll = max(kind.rollRange.lowerBound, min(kind.rollRange.upperBound, replacementRoll))
        var rolledBack = state
        rolledBack.pendingRolls = snapshot.previousPendingRolls
        rolledBack.selectedRollIndex = snapshot.previousSelectedRollIndex
        rolledBack.consecutiveSixesCount = snapshot.previousConsecutiveSixes
        rolledBack.earnedBonusRolls = snapshot.previousEarnedBonusRolls
        rolledBack.turnPhase = .awaitingRoll
        rolledBack.undoUsedThisMatchBySeat[state.activeSeat, default: 0] += 1
        rolledBack.undoMeterProgressBySeat[state.activeSeat, default: 0] += 1

        var result = applyRoll(clampedRoll, to: rolledBack, timestamp: timestamp)
        // Prevent chaining infinite undos on the exact same dice roll
        var finalState = result.updatedState
        finalState.lastRollUndoSnapshot = nil
        result = RollTransitionResult(
            roll: result.roll,
            evaluation: result.evaluation,
            updatedState: finalState,
            turnPassedImmediately: result.turnPassedImmediately
        )
        return result
    }

    /// Records a missed-turn timeout using `ModerationPolicy` (v1: increments visual heart loss up to 3 and
    /// activates gentle non-kicking Auto-Play; NEVER forfeits or kicks in v1).
    public static func recordTurnTimeout(
        for seat: Seat,
        policy: any ModerationPolicy = PermissiveTestingModerationPolicy(),
        in state: MatchState
    ) -> (updatedState: MatchState, action: TimeoutAction) {
        var next = state
        let misses = min(policy.maxVisualMissedHearts, (next.missedTurnsBySeat[seat] ?? 0) + 1)
        next.missedTurnsBySeat[seat] = misses
        let action = policy.actionOnTurnMiss(consecutiveMisses: misses, isOnline: state.config.playMode.isOnline)
        if action == .enableGentleAutoPlay {
            next.autoPlaySeats.insert(seat)
        }
        return (next, action)
    }

    public static func clearAutoPlayAndResetMisses(for seat: Seat, in state: MatchState) -> MatchState {
        var next = state
        next.autoPlaySeats.remove(seat)
        return next
    }

    public static func finalizeTimedTournament(state: MatchState, timestamp: Date = Date()) -> MatchState {
        guard state.turnPhase != .matchFinished else { return state }
        var next = state
        next.updatedAt = timestamp
        next.winner = RuleEngine.resolveTimedTournamentWinner(in: next)
        next.pendingRolls = []
        next.selectedRollIndex = 0
        next.earnedBonusRolls = 0
        next.consecutiveSixesCount = 0
        next.lastRollUndoSnapshot = nil
        next.remainingMatchClockSeconds = 0
        next.turnPhase = .matchFinished
        return next
    }

    public static func selectPendingRoll(at index: Int, in state: MatchState) -> MatchState {
        guard state.turnPhase == .awaitingMove, state.pendingRolls.indices.contains(index) else {
            return state
        }
        var next = state
        next.selectedRollIndex = index
        return next
    }

    public static func applyMove(
        _ move: LegalMove,
        consumedRollIndex: Int? = nil,
        to state: MatchState,
        timestamp: Date = Date()
    ) -> MoveTransitionResult {
        var next = state
        next.updatedAt = timestamp
        next.lastRollUndoSnapshot = nil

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

        // 2. Move active pawn (and its Master Joint Partner if this is a Joint Token move)
        if let idx = next.pawns.firstIndex(where: { $0.id == move.pawnId }) {
            next.pawns[idx].location = move.toLocation
            if move.splitsBlockade {
                next.pawns[idx].jointPartnerId = nil
            }
        }
        if let partnerId = move.jointPartnerPawnId,
           let pIdx = next.pawns.firstIndex(where: { $0.id == partnerId }) {
            next.pawns[pIdx].location = move.toLocation
            if move.splitsBlockade {
                next.pawns[pIdx].jointPartnerId = nil
            } else {
                // Ensure bidirectional joint link stays intact
                next.pawns[pIdx].jointPartnerId = move.pawnId
                if let idx = next.pawns.firstIndex(where: { $0.id == move.pawnId }) {
                    next.pawns[idx].jointPartnerId = partnerId
                }
            }
        }

        // Form new Master Authentic Joint Token if landing on a single same-seat pawn on a non-safe outer square
        if next.config.usesAuthenticJointTokens,
           move.formsBlockade,
           move.jointPartnerPawnId == nil,
           let destGlobal = BoardMath.globalTrackIndex(for: move.seat, location: move.toLocation),
           !BoardMath.isSafeGlobalIndex(destGlobal),
           let moverIdx = next.pawns.firstIndex(where: { $0.id == move.pawnId }),
           let buddyIdx = next.pawns.firstIndex(where: {
               $0.id != move.pawnId && $0.seat == move.seat && $0.globalTrackIndex == destGlobal && $0.jointPartnerId == nil
           }) {
            let buddyId = next.pawns[buddyIdx].id
            next.pawns[moverIdx].jointPartnerId = buddyId
            next.pawns[buddyIdx].jointPartnerId = move.pawnId
        }

        // 3. Send captured enemy pawns back to base (clearing any joint partner links cleanly)
        for capturedId in move.capturedPawnIds {
            if let idx = next.pawns.firstIndex(where: { $0.id == capturedId }) {
                let previousLocation = next.pawns[idx].location
                capturedPaths[capturedId] = RuleEngine.backwardCaptureZipPath(from: previousLocation)
                if let exPartner = next.pawns[idx].jointPartnerId,
                   let exIdx = next.pawns.firstIndex(where: { $0.id == exPartner }) {
                    next.pawns[exIdx].jointPartnerId = nil
                }
                next.pawns[idx].jointPartnerId = nil
                next.pawns[idx].location = .base
            }
        }

        if move.isCapture {
            next.capturesBySeat[state.activeSeat, default: 0] += move.capturedPawnIds.count
            next.earnedBonusRolls += 1
            if next.config.playMode == .teamUp2v2 {
                let team = state.activeSeat.teamIndex
                next.duoDashStreakByTeam[team] = min(4, (next.duoDashStreakByTeam[team] ?? 0) + 1)
            }
        }

        // Arrow & Blitz slide grants an authentic extra dice roll (`eventExtraDiceRoll`)!
        if move.grantsArrowBonusRoll {
            next.earnedBonusRolls += 1
        }

        if move.reachesHome {
            next.earnedBonusRolls += 1
            if next.config.playMode == .teamUp2v2 {
                let team = state.activeSeat.teamIndex
                next.duoDashStreakByTeam[team] = min(4, (next.duoDashStreakByTeam[team] ?? 0) + 1)
            }
        }

        // 4. Track newly finished seat & evaluate match completion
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

        // 5. Re-evaluate remaining `pendingRolls` on the updated board and prune dead remainder dice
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

        // 6. Consume earned bonus roll (Capture / Arrow / Home 56) if banked, else advance turn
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
