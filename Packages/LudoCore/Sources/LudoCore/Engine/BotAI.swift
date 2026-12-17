import Foundation

/// Tactical offline bot move selector using the 2-turn evaluator plus natural human-paced delays.
public enum BotAI {
    /// Picks the strongest legal move for the active bot using 2-turn board evaluation.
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
            // Deterministic tie-breaker preferring more advanced pawns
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
