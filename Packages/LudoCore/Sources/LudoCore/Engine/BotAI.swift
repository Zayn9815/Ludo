import Foundation

/// Tactical offline bot move selector using 2-turn threat/opportunity scoring + multi-die sequence synergy.
public enum BotAI {
    /// Picks the strongest `(rollIndex, move)` across ALL currently playable dice in `state.pendingRolls`,
    /// evaluating 2-die follow-up synergy (e.g. spending `6` to exit `.base` so `4` can also advance or capture)
    /// and never stalling or stranding playable queued dice.
    public static func chooseBestQueuedMove(
        in state: MatchState,
        enemyInFrontMode: EnemyInFrontMode = .standard
    ) -> QueuedMoveSelection? {
        guard state.turnPhase == .awaitingMove, !state.pendingRolls.isEmpty else { return nil }
        let controlledSeat = state.controlledSeatForCurrentTurn()

        var candidates: [QueuedMoveSelection] = []
        for (idx, die) in state.pendingRolls.enumerated() {
            for move in RuleEngine.legalMoves(for: controlledSeat, roll: die, in: state) {
                candidates.append(QueuedMoveSelection(rollIndex: idx, move: move))
            }
        }
        guard !candidates.isEmpty else { return nil }
        if candidates.count == 1 { return candidates[0] }

        var bestChoice = candidates[0]
        var bestScore = -Double.infinity

        let hasFollowUpDice = state.pendingRolls.count > 1

        for candidate in candidates {
            var totalScore = TwoTurnEvaluator.scoreMove(
                candidate.move,
                in: state,
                enemyInFrontMode: enemyInFrontMode,
                allowDecoySacrifice: false
            )

            // Multi-die sequence lookahead: prefer move orderings that unlock or maximize remaining queued dice
            if hasFollowUpDice {
                let simulated = MatchReducer.applyMove(
                    candidate.move,
                    consumedRollIndex: candidate.rollIndex,
                    to: state
                )
                if simulated.winner != nil {
                    totalScore += 120.0
                } else {
                    if !simulated.discardedRemainderRolls.isEmpty {
                        // Heavy penalty if spending this die wastes a remaining queued die that another ordering could use
                        totalScore -= Double(simulated.discardedRemainderRolls.count) * 28.0
                    }
                    if simulated.updatedState.turnPhase == .awaitingMove {
                        let nextSeat = simulated.updatedState.controlledSeatForCurrentTurn()
                        var bestNextDieScore = -40.0
                        for nextDie in simulated.updatedState.pendingRolls {
                            for followMove in RuleEngine.legalMoves(for: nextSeat, roll: nextDie, in: simulated.updatedState) {
                                let fs = TwoTurnEvaluator.scoreMove(
                                    followMove,
                                    in: simulated.updatedState,
                                    enemyInFrontMode: enemyInFrontMode,
                                    allowDecoySacrifice: false
                                )
                                bestNextDieScore = max(bestNextDieScore, fs)
                            }
                        }
                        if bestNextDieScore > -39.0 {
                            totalScore += 0.52 * bestNextDieScore
                        }
                    }
                }
            }

            // Deterministic tie-breaker preferring more advanced pawns
            let tieBreaker = Double(candidate.move.fromLocation.canonicalStep) * 0.01 - Double(candidate.move.pawnId) * 0.0001
            let finalValue = totalScore + tieBreaker
            if finalValue > bestScore {
                bestScore = finalValue
                bestChoice = candidate
            }
        }

        return bestChoice
    }

    /// Picks the strongest legal move from an explicit candidate list using 2-turn board evaluation.
    public static func chooseBestMove(
        from legalMoves: [LegalMove],
        in state: MatchState,
        enemyInFrontMode: EnemyInFrontMode = .standard
    ) -> LegalMove? {
        guard !legalMoves.isEmpty else { return nil }
        if legalMoves.count == 1 { return legalMoves[0] }

        var bestMove = legalMoves[0]
        var bestScore = -Double.infinity

        for move in legalMoves {
            let score = TwoTurnEvaluator.scoreMove(
                move,
                in: state,
                enemyInFrontMode: enemyInFrontMode,
                allowDecoySacrifice: false
            )
            let tieBreaker = Double(move.fromLocation.canonicalStep) * 0.01 - Double(move.pawnId) * 0.0001
            let total = score + tieBreaker
            if total > bestScore {
                bestScore = total
                bestMove = move
            }
        }
        return bestMove
    }

    /// Computes a natural human-paced thinking delay scaled strictly by `GameSpeed` (never affecting dice `T_total`).
    public static func thinkingDelaySeconds<R: RandomNumberGenerator>(
        speed: GameSpeed,
        using rng: inout R
    ) -> Double {
        let range = speed.botThinkRange
        return Double.random(in: range, using: &rng)
    }
}
