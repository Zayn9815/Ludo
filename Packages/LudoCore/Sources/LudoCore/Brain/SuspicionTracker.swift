import Foundation

/// Updates per-seat `SuspicionHeat`, rolling averages, and Alibi Turn cooldowns
/// for both AI-weighted rolls AND manually fast-tapped rolls.
public enum SuspicionTracker {
    /// Records an outcome (automatic or manual fast-tap) into `state.suspicionBySeat[seat]`.
    public static func recordOutcome(
        face: Int,
        faceScores: [Double],
        wasManualTap: Bool,
        seat: Seat,
        tier: FavorabilityTier,
        in state: inout MatchState
    ) {
        var telemetry = state.suspicionBySeat[seat] ?? SeatSuspicionState()
        telemetry.recordRoll(face)

        let chosenScore = (1...6).contains(face) && faceScores.count == 6 ? faceScores[face - 1] : 0.0
        let avgScore = faceScores.isEmpty ? 0.0 : faceScores.reduce(0.0, +) / Double(faceScores.count)
        let clutchDelta = chosenScore - avgScore

        let isClutchOutcome = (chosenScore >= 32.0 && clutchDelta >= 14.0) || (face == 6 && chosenScore >= 30.0)

        if wasManualTap {
            // Manual fast taps always feed suspicion tracking so the brain won't stack miracles immediately after.
            let manualBump: Double = isClutchOutcome ? 26.0 : 10.0
            telemetry.heat = min(100.0, telemetry.heat + manualBump)
            telemetry.consecutiveClutchRolls = isClutchOutcome ? (telemetry.consecutiveClutchRolls + 1) : 0
        } else if tier == .normal || tier == .lessFavorable {
            telemetry.heat = max(0.0, telemetry.heat - 6.0)
            telemetry.consecutiveClutchRolls = 0
        } else {
            if isClutchOutcome {
                telemetry.consecutiveClutchRolls += 1
                let streakFactor = 1.0 + Double(max(0, telemetry.consecutiveClutchRolls - 1)) * 0.35
                telemetry.heat = min(100.0, telemetry.heat + (14.0 * streakFactor))
            } else if chosenScore <= 0.0 {
                telemetry.heat = max(0.0, telemetry.heat - 11.0)
                telemetry.consecutiveClutchRolls = 0
            } else {
                telemetry.heat = max(0.0, telemetry.heat - 4.0)
            }
        }

        // Trigger 1-2 fair Alibi Turns whenever SuspicionHeat crosses the seat's tier threshold.
        if tier != .normal && tier != .lessFavorable && telemetry.heat >= tier.alibiHeatThreshold {
            let cooldownTurns = (telemetry.consecutiveClutchRolls >= 2 || wasManualTap) ? 2 : 1
            telemetry.alibiTurnsRemaining = max(telemetry.alibiTurnsRemaining, cooldownTurns)
            telemetry.heat = max(0.0, telemetry.heat - 24.0)
        }

        state.suspicionBySeat[seat] = telemetry
    }

    /// Clears active suspicion heat & alibi cooldowns across all seats (used on Instant Fair Reset).
    public static func clearAllHeat(in state: inout MatchState) {
        for seat in state.config.activeSeats {
            var telemetry = state.suspicionBySeat[seat] ?? SeatSuspicionState()
            telemetry.heat = 0
            telemetry.alibiTurnsRemaining = 0
            telemetry.consecutiveClutchRolls = 0
            state.suspicionBySeat[seat] = telemetry
        }
    }
}
