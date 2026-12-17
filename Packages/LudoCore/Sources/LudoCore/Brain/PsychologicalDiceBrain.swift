import Foundation

public struct DiceProbabilityDistribution: Sendable, Equatable {
    /// Six probabilities for faces `1...6` (always summing to `1.0`).
    public let probabilities: [Double]
    /// Roller-POV scores `[-100, +100]` used to derive the distribution.
    public let faceScores: [Double]
    public let bypassedToFairRNG: Bool
    public let usedAlibiTurn: Bool
    public let usedCalmAverageBalancing: Bool
    public let appliedTripleSixCap: Bool

    public init(
        probabilities: [Double],
        faceScores: [Double],
        bypassedToFairRNG: Bool,
        usedAlibiTurn: Bool,
        usedCalmAverageBalancing: Bool,
        appliedTripleSixCap: Bool
    ) {
        self.probabilities = probabilities
        self.faceScores = faceScores
        self.bypassedToFairRNG = bypassedToFairRNG
        self.usedAlibiTurn = usedAlibiTurn
        self.usedCalmAverageBalancing = usedCalmAverageBalancing
        self.appliedTripleSixCap = appliedTripleSixCap
    }

    public static let uniform: [Double] = Array(repeating: 1.0 / 6.0, count: 6)
}

public struct BrainRollResult: Sendable, Equatable {
    public let face: Int
    public let distribution: DiceProbabilityDistribution

    public init(face: Int, distribution: DiceProbabilityDistribution) {
        self.face = face
        self.distribution = distribution
    }
}

/// Human-Psychology Camouflage ("Literal Brain") dice engine.
/// - `Normal` skips the brain completely and uses direct uniform RNG (`1/6`).
/// - Always scores from the active roller's POV (`-100...+100`) so positive tiers boost strong rolls
///   and `Less Favorable` naturally boosts painful rolls without double-flipping signs.
/// - Enforces a hard `<= 0.25` cap on 3rd-six probability for `Less Favorable` / negative bias when
///   `Triple-6 Burn Trap` is ON (and `<= 1/6` when OFF), scaling `p[1...5]` proportionally to sum to `1.0`.
public enum PsychologicalDiceBrain {
    /// Computes the exact 6-face probability distribution for `state.activeSeat`.
    /// Optional `overrideFaceScores` allows deterministic unit-testing of extreme score vectors (e.g. `1...5` scoring `+60...+90`).
    public static func probabilityDistribution(
        for state: MatchState,
        directorConfig: DirectorConfig,
        overrideFaceScores: [Double]? = nil
    ) -> DiceProbabilityDistribution {
        let activeSeat = state.activeSeat
        let seatSetting = directorConfig.setting(for: activeSeat)

        // 1. Strictly Normal seat -> complete bypass to pure 1/6 RNG.
        if seatSetting.isStrictlyNormal {
            return DiceProbabilityDistribution(
                probabilities: DiceProbabilityDistribution.uniform,
                faceScores: overrideFaceScores ?? Array(repeating: 0.0, count: 6),
                bypassedToFairRNG: true,
                usedAlibiTurn: false,
                usedCalmAverageBalancing: false,
                appliedTripleSixCap: false
            )
        }

        let controlledSeat = state.controlledSeatForCurrentTurn()
        let telemetry = state.suspicionBySeat[activeSeat] ?? SeatSuspicionState()
        let effectiveBeta = seatSetting.effectiveBeta

        // 2. Illusion of Hope for Less Favorable:
        // When all 4 pawns are still locked in Base (-1) and no 6 is already banked in `pendingRolls`, keep 6 odds completely fair (1/6).
        let controlledPawns = state.pawns(for: controlledSeat)
        let allPawnsInBase = !controlledPawns.isEmpty && controlledPawns.allSatisfy { $0.location.isInBase } && !state.pendingRolls.contains(6)
        if seatSetting.tier == .lessFavorable && allPawnsInBase && overrideFaceScores == nil {
            return DiceProbabilityDistribution(
                probabilities: DiceProbabilityDistribution.uniform,
                faceScores: Array(repeating: 0.0, count: 6),
                bypassedToFairRNG: true,
                usedAlibiTurn: false,
                usedCalmAverageBalancing: false,
                appliedTripleSixCap: false
            )
        }

        let threats = TwoTurnEvaluator.analyzeThreats(for: controlledSeat, in: state)

        // 3. Suspicion Cooldown ("Alibi Turns"):
        // If Alibi Turns are active, play fair 1/6 UNLESS High/Extra Favorable has a deep veteran (step >= 38)
        // facing immediate capture right now.
        if telemetry.alibiTurnsRemaining > 0 && effectiveBeta > 0 && overrideFaceScores == nil {
            let deepVeteranInDanger = controlledPawns.contains { pawn in
                pawn.canonicalStep >= 38 && threats.exposedChasedPawnIds.contains(pawn.id)
            }
            let overrideEmergency = seatSetting.tier.supportsEmergencyVeteranOverride && deepVeteranInDanger
            if !overrideEmergency {
                return DiceProbabilityDistribution(
                    probabilities: DiceProbabilityDistribution.uniform,
                    faceScores: TwoTurnEvaluator.scoreAllFaces(
                        for: state,
                        enemyInFrontMode: directorConfig.enemyInFrontMode,
                        allowDecoySacrifice: false
                    ),
                    bypassedToFairRNG: true,
                    usedAlibiTurn: true,
                    usedCalmAverageBalancing: false,
                    appliedTripleSixCap: false
                )
            }
        }

        // 4. Decoy Sacrifice check:
        // When suspicion heat is warm on More/High/Extra and all veterans (>= 25) are safe while an early pawn (1...8) is exposed.
        let veteransSafe = controlledPawns
            .filter { $0.canonicalStep >= 25 && $0.location.isOnOuterTrack }
            .allSatisfy { !threats.exposedChasedPawnIds.contains($0.id) }
        let hasEarlyPawnOnTrack = controlledPawns.contains { (1...8).contains($0.canonicalStep) && $0.location.isOnOuterTrack }
        let allowDecoySacrifice = seatSetting.tier.supportsDecoySacrifice
            && telemetry.heat >= (seatSetting.tier.alibiHeatThreshold * 0.50)
            && veteransSafe
            && hasEarlyPawnOnTrack

        let lessFavorableOpts: LessFavorableOptions? = (effectiveBeta < 0) ? directorConfig.lessFavorableOptions : nil

        let baseScores: [Double]
        if let overrideFaceScores, overrideFaceScores.count == 6 {
            baseScores = overrideFaceScores
        } else {
            baseScores = TwoTurnEvaluator.scoreAllFaces(
                for: state,
                enemyInFrontMode: directorConfig.enemyInFrontMode,
                allowDecoySacrifice: allowDecoySacrifice,
                lessFavorableOptions: lessFavorableOpts
            )
        }

        // 5. Calm-Turn Average Balancing:
        // On calm, safe turns with nothing at risk, gently nudge lower faces (1, 2, 3) when recent rolling average > 3.55
        // so match-long averages stay near a believable ~3.5 without hurting clutch plays.
        var adjustedLogits = baseScores.map { effectiveBeta * $0 }
        var usedCalmBalancing = false

        if effectiveBeta > 0 && directorConfig.calmAverageBalancingEnabled && threats.isCalmTurn && overrideFaceScores == nil {
            let excessAvg = telemetry.rollingAverage - 3.50
            if telemetry.recentRolls.count >= 4 && excessAvg > 0.08 {
                usedCalmBalancing = true
                // Dampen progress bias slightly on calm turns and tilt smoothly toward 1, 2, 3
                let balanceStrength = min(0.95, excessAvg * 1.15)
                for i in 0..<6 {
                    let faceValue = Double(i + 1)
                    adjustedLogits[i] = adjustedLogits[i] * 0.35 - balanceStrength * (faceValue - 3.5)
                }
            }
        }

        // 6. Numerically stable softmax -> probabilities summing to 1.0
        let maxLogit = adjustedLogits.max() ?? 0.0
        let weights = adjustedLogits.map { exp($0 - maxLogit) }
        let weightSum = weights.reduce(0.0, +)
        var probs = weightSum > 0 ? weights.map { $0 / weightSum } : DiceProbabilityDistribution.uniform

        // 7. HARD 25% MAXIMUM CAP FOR TRIPLE-6 ON LESS FAVORABLE / NEGATIVE BIAS
        var appliedCap = false
        if state.consecutiveSixesCount >= 2 && effectiveBeta < 0 {
            let maxSixProbability = directorConfig.lessFavorableOptions.tripleSixBurnTrap ? 0.25 : (1.0 / 6.0)
            if probs[5] > maxSixProbability {
                appliedCap = true
                let remaining = 1.0 - maxSixProbability
                let sumOneToFive = probs[0] + probs[1] + probs[2] + probs[3] + probs[4]
                if sumOneToFive > 1e-12 {
                    let scale = remaining / sumOneToFive
                    for i in 0..<5 {
                        probs[i] *= scale
                    }
                } else {
                    for i in 0..<5 {
                        probs[i] = remaining / 5.0
                    }
                }
                probs[5] = maxSixProbability
            }
        }

        // Final normalization guard
        let finalSum = probs.reduce(0.0, +)
        if finalSum > 0 && abs(finalSum - 1.0) > 1e-12 {
            probs = probs.map { $0 / finalSum }
        }

        return DiceProbabilityDistribution(
            probabilities: probs,
            faceScores: baseScores,
            bypassedToFairRNG: false,
            usedAlibiTurn: false,
            usedCalmAverageBalancing: usedCalmBalancing,
            appliedTripleSixCap: appliedCap
        )
    }

    /// Generates the dice face (`1...6`) for `state.activeSeat` using `rng` and updates hidden suspicion telemetry.
    /// When the active seat is strictly `Normal`, rolls directly from `Int.random(in: 1...6, using: &rng)`.
    public static func rollFace<R: RandomNumberGenerator>(
        for state: inout MatchState,
        directorConfig: DirectorConfig,
        using rng: inout R
    ) -> BrainRollResult {
        let activeSeat = state.activeSeat
        let seatSetting = directorConfig.setting(for: activeSeat)

        if seatSetting.isStrictlyNormal {
            let face = Int.random(in: 1...6, using: &rng)
            var telemetry = state.suspicionBySeat[activeSeat] ?? SeatSuspicionState()
            telemetry.recordRoll(face)
            state.suspicionBySeat[activeSeat] = telemetry
            let dist = DiceProbabilityDistribution(
                probabilities: DiceProbabilityDistribution.uniform,
                faceScores: Array(repeating: 0.0, count: 6),
                bypassedToFairRNG: true,
                usedAlibiTurn: false,
                usedCalmAverageBalancing: false,
                appliedTripleSixCap: false
            )
            return BrainRollResult(face: face, distribution: dist)
        }

        let dist = probabilityDistribution(for: state, directorConfig: directorConfig)

        // Consume an Alibi Turn counter if one was used
        if dist.usedAlibiTurn {
            var telemetry = state.suspicionBySeat[activeSeat] ?? SeatSuspicionState()
            telemetry.alibiTurnsRemaining = max(0, telemetry.alibiTurnsRemaining - 1)
            state.suspicionBySeat[activeSeat] = telemetry
        }

        let face: Int
        if dist.bypassedToFairRNG {
            face = Int.random(in: 1...6, using: &rng)
        } else {
            face = sampleFace(from: dist.probabilities, using: &rng)
        }

        SuspicionTracker.recordOutcome(
            face: face,
            faceScores: dist.faceScores,
            wasManualTap: false,
            seat: activeSeat,
            tier: seatSetting.tier,
            in: &state
        )

        return BrainRollResult(face: face, distribution: dist)
    }

    /// Records a manually fast-tapped face (`1...6`) into the seat's suspicion history so clutch manual taps
    /// raise `SuspicionHeat` and prevent the brain from stacking automatic miracles on top of them.
    public static func recordManualTapRoll(
        face: Int,
        for state: inout MatchState,
        directorConfig: DirectorConfig
    ) {
        let activeSeat = state.activeSeat
        let seatSetting = directorConfig.setting(for: activeSeat)
        let scores = TwoTurnEvaluator.scoreAllFaces(
            for: state,
            enemyInFrontMode: directorConfig.enemyInFrontMode,
            allowDecoySacrifice: false
        )
        SuspicionTracker.recordOutcome(
            face: face,
            faceScores: scores,
            wasManualTap: true,
            seat: activeSeat,
            tier: seatSetting.tier,
            in: &state
        )
    }

    /// Samples a face `1...6` from a normalized 6-element probability vector.
    public static func sampleFace<R: RandomNumberGenerator>(
        from probabilities: [Double],
        using rng: inout R
    ) -> Int {
        guard probabilities.count == 6 else {
            return Int.random(in: 1...6, using: &rng)
        }
        let u = Double.random(in: 0.0..<1.0, using: &rng)
        var cumulative = 0.0
        for idx in 0..<6 {
            cumulative += probabilities[idx]
            if u < cumulative {
                return idx + 1
            }
        }
        return 6
    }
}
