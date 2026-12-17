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
    public let updatedState: MatchState
    public let grantedBonusRoll: Bool
    public let capturedPaths: [Int: [PawnLocation]]
    public let winner: MatchWinner?

    public init(
        move: LegalMove,
        updatedState: MatchState,
        grantedBonusRoll: Bool,
        capturedPaths: [Int: [PawnLocation]],
        winner: MatchWinner?
    ) {
        self.move = move
        self.updatedState = updatedState
        self.grantedBonusRoll = grantedBonusRoll
        self.capturedPaths = capturedPaths
        self.winner = winner
    }
}

/// Pure state reducer applying rolls and pawn moves cleanly onto `MatchState`.
public enum MatchReducer {
    /// Applies a locked dice roll (`1...6`) to `state`, updating consecutive-6 counts, turn phase,
    /// and passing the turn immediately on Triple-6 forfeit or no-legal-moves.
    public static func applyRoll(
        _ roll: Int,
        to state: MatchState,
        timestamp: Date = Date()
    ) -> RollTransitionResult {
        var next = state
        next.updatedAt = timestamp
        let eval = RuleEngine.evaluateRoll(roll, in: state)

        switch eval {
        case .tripleSixForfeit:
            next.pendingRoll = nil
            next.consecutiveSixesCount = 0
            next.turnPhase = .awaitingRoll
            next.activeSeat = next.nextTurnSeat(after: state.activeSeat)
            next.turnNumber += 1
            return RollTransitionResult(
                roll: roll,
                evaluation: eval,
                updatedState: next,
                turnPassedImmediately: true
            )

        case .noLegalMoves:
            next.pendingRoll = nil
            next.consecutiveSixesCount = 0
            next.turnPhase = .awaitingRoll
            next.activeSeat = next.nextTurnSeat(after: state.activeSeat)
            next.turnNumber += 1
            return RollTransitionResult(
                roll: roll,
                evaluation: eval,
                updatedState: next,
                turnPassedImmediately: true
            )

        case .moves:
            next.pendingRoll = roll
            next.consecutiveSixesCount = (roll == 6) ? (state.consecutiveSixesCount + 1) : 0
            next.turnPhase = .awaitingMove
            return RollTransitionResult(
                roll: roll,
                evaluation: eval,
                updatedState: next,
                turnPassedImmediately: false
            )
        }
    }

    /// Applies a validated `LegalMove` to `state`, handling captures, bonus rolls, 2v2 completion, and win detection.
    public static func applyMove(
        _ move: LegalMove,
        to state: MatchState,
        timestamp: Date = Date()
    ) -> MoveTransitionResult {
        var next = state
        next.updatedAt = timestamp

        let usedRoll = state.pendingRoll ?? 0
        var capturedPaths: [Int: [PawnLocation]] = [:]

        // Move active pawn
        if let idx = next.pawns.firstIndex(where: { $0.id == move.pawnId }) {
            next.pawns[idx].location = move.toLocation
        }

        // Send captured enemy pawns back to base
        for capturedId in move.capturedPawnIds {
            if let idx = next.pawns.firstIndex(where: { $0.id == capturedId }) {
                let previousLocation = next.pawns[idx].location
                capturedPaths[capturedId] = RuleEngine.backwardCaptureZipPath(from: previousLocation)
                next.pawns[idx].location = .base
            }
        }

        if move.isCapture {
            next.capturesBySeat[state.activeSeat, default: 0] += move.capturedPawnIds.count
        }

        // Track newly finished seat
        let movedSeat = move.seat
        if next.isSeatCompleted(movedSeat), !next.finishedSeatsOrder.contains(movedSeat) {
            next.finishedSeatsOrder.append(movedSeat)
        }

        // Check match winner
        let winner = evaluateWinner(in: next, movedSeat: movedSeat)
        next.pendingRoll = nil

        if let winner {
            next.winner = winner
            next.turnPhase = .matchFinished
            next.consecutiveSixesCount = 0
            return MoveTransitionResult(
                move: move,
                updatedState: next,
                grantedBonusRoll: false,
                capturedPaths: capturedPaths,
                winner: winner
            )
        }

        // Bonus roll on rolling 6, capturing an enemy, or reaching Home Crown (56).
        let bonusRoll = (usedRoll == 6) || move.isCapture || move.reachesHome
        if bonusRoll {
            // Keep activeSeat for bonus roll; consecutiveSixesCount already reflects whether roll == 6.
            next.turnPhase = .awaitingRoll
        } else {
            next.consecutiveSixesCount = 0
            next.activeSeat = next.nextTurnSeat(after: state.activeSeat)
            next.turnPhase = .awaitingRoll
            next.turnNumber += 1
        }

        return MoveTransitionResult(
            move: move,
            updatedState: next,
            grantedBonusRoll: bonusRoll,
            capturedPaths: capturedPaths,
            winner: nil
        )
    }

    private static func evaluateWinner(in state: MatchState, movedSeat: Seat) -> MatchWinner? {
        if state.config.playMode == .teamUp2v2 {
            let partner = movedSeat.teammate
            if state.isSeatCompleted(movedSeat) && state.isSeatCompleted(partner) {
                return .team(movedSeat.teamIndex)
            }
            return nil
        } else {
            if state.isSeatCompleted(movedSeat) {
                return .seat(movedSeat)
            }
            return nil
        }
    }
}
