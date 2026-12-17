import Foundation
import simd
import LudoCore

/// 100% scripted kinematic two-stage 3D dice animator driven by `ContinuousClock`.
/// Guarantees invariant total roll time `T_total = T_lock + 260 ms` across every roll
/// (normal, favored, Less Favorable, 0-tap, 1...6 fast-tap, slow-tap cancel, 7+ cancel)
/// and completely independent of `GameSpeed` and frame rate (60Hz / 120Hz ProMotion).
@MainActor
final class DiceRollPhysicsAnimator {
    enum Phase: Equatable {
        case idle
        case stage1Rolling
        case stage2Settling
    }

    struct TransformSample {
        let position: SIMD3<Float>
        let orientation: simd_quatf
        let scale: Float
    }

    private(set) var phase: Phase = .idle
    private(set) var displayedFace: Int = 6
    private(set) var currentPosition: SIMD3<Float> = SIMD3(0, 0.08, 0)
    private(set) var currentOrientation: simd_quatf = DiceMeshFactory.uprightQuaternion(for: 6)

    private let dieHalfSize: Float = 0.08
    private var rollStartInstant: ContinuousClock.Instant = .now
    private var lockDurationSeconds: Double = TapTimingConfig.default.lockDurationSeconds
    private let settleDurationSeconds: Double = Double(TapTimingConfig.settleDurationMs) / 1000.0

    // Stage 1 kinematic tumble parameters (4–5 rotations/sec = 25–32 rad/s)
    private var startOrientation: simd_quatf = DiceMeshFactory.uprightQuaternion(for: 6)
    private var spinAxisA: SIMD3<Float> = SIMD3(0.75, 0.42, 0.50)
    private var spinAxisB: SIMD3<Float> = SIMD3(-0.35, 0.85, 0.39)
    private var angularSpeedRadPerSec: Float = 28.5
    private var orbitPhaseOffset: Float = 0.0
    private var lastStage1Time: Double = 0.0
    private var liveVelocity: SIMD3<Float> = .zero

    // Stage 1 bounce sound schedule (fixed physical tray bounce schedule, NEVER coupled to secret taps)
    private var bounceTimesNormalized: [Double] = [0.16, 0.45, 0.74]
    private var firedBounceCount: Int = 0
    private var firedSettleBounce: Bool = false

    // Stage 2 smooth Hermite + decelerating SLERP snapshots taken at exact t == T_lock
    private var lockPosition: SIMD3<Float> = .zero
    private var lockVelocity: SIMD3<Float> = .zero
    private var lockOrientation: simd_quatf = simd_quatf(ix: 0, iy: 0, iz: 0, r: 1)
    private var lockSpinAxis: SIMD3<Float> = SIMD3(0, 1, 0)
    private var lockAngularSpeed: Float = 26.0
    private var targetOrientation: simd_quatf = DiceMeshFactory.uprightQuaternion(for: 1)
    private var targetPosition: SIMD3<Float> = SIMD3(0, 0.08, 0)

    // Callbacks wired by MatchViewModel
    var onPhysicalBounce: ((Int, Float) -> Void)?
    var onLockWindowReached: (() -> Int)?
    var onRollCompleted: ((Int) -> Void)?

    private var seedCounter: UInt64 = 0x9E37_79B9_7F4A_7C15

    var isRolling: Bool {
        phase != .idle
    }

    func setRestingFace(_ face: Int) {
        let clamped = max(1, min(6, face))
        displayedFace = clamped
        phase = .idle
        currentPosition = SIMD3(0, dieHalfSize, 0)
        currentOrientation = DiceMeshFactory.uprightQuaternion(for: clamped)
    }

    /// Starts Stage 1 energetic 3D rolling with exact `T_lock` from active `TapTimingConfig`.
    func startRoll(timing: TapTimingConfig) {
        lockDurationSeconds = timing.lockDurationSeconds
        rollStartInstant = .now
        lastStage1Time = 0.0
        firedBounceCount = 0
        firedSettleBounce = false
        phase = .stage1Rolling

        startOrientation = currentOrientation

        // Deterministic-looking fresh organic tumble variation per roll
        let r1 = nextUnitFloat()
        let r2 = nextUnitFloat()
        let r3 = nextUnitFloat()
        let r4 = nextUnitFloat()

        angularSpeedRadPerSec = 26.0 + r1 * 5.5 // 4.1 to 5.0 rps (blurred pips during tap window)
        spinAxisA = simd_normalize(SIMD3<Float>(
            (r1 - 0.5) * 2.0 + (r1 > 0.5 ? 0.45 : -0.45),
            0.38 + r2 * 0.55,
            (r3 - 0.5) * 2.0 + (r3 > 0.5 ? 0.40 : -0.40)
        ))
        spinAxisB = simd_normalize(SIMD3<Float>(
            (r4 - 0.5) * 1.8,
            0.50 + r1 * 0.40,
            (r2 - 0.5) * 1.8
        ))
        orbitPhaseOffset = r3 * .pi * 2.0
    }

    /// Advances the kinematic 3D die every RealityKit display frame (60Hz / 120Hz).
    func tick(now: ContinuousClock.Instant = .now) -> TransformSample {
        guard phase != .idle else {
            return TransformSample(position: currentPosition, orientation: currentOrientation, scale: 1.0)
        }

        let elapsed = durationSeconds(rollStartInstant.duration(to: now))

        if phase == .stage1Rolling {
            if elapsed < lockDurationSeconds {
                sampleStage1(elapsed: elapsed)
            } else {
                // Transition smoothly at exact t == T_lock
                sampleStage1(elapsed: lockDurationSeconds)
                beginStage2Settle()
                let settleElapsed = elapsed - lockDurationSeconds
                sampleStage2(settleElapsed: settleElapsed)
            }
        } else if phase == .stage2Settling {
            let settleElapsed = elapsed - lockDurationSeconds
            if settleElapsed < settleDurationSeconds {
                sampleStage2(settleElapsed: settleElapsed)
            } else {
                currentPosition = targetPosition
                currentOrientation = targetOrientation
                phase = .idle
                let finalFace = displayedFace
                onRollCompleted?(finalFace)
            }
        }

        return TransformSample(position: currentPosition, orientation: currentOrientation, scale: 1.0)
    }

    // MARK: - Stage 1 (0 ..< T_lock)

    private func sampleStage1(elapsed: Double) {
        let dt = max(0.0001, elapsed - lastStage1Time)
        let normT = min(1.0, max(0.0, elapsed / max(0.05, lockDurationSeconds)))

        // Fire surface-matched physical bounce SFX/haptics at fixed tray impact phases
        while firedBounceCount < bounceTimesNormalized.count && normT >= bounceTimesNormalized[firedBounceCount] {
            let intensity = Float(0.88 - Double(firedBounceCount) * 0.14)
            onPhysicalBounce?(firedBounceCount, intensity)
            firedBounceCount += 1
        }

        // Lively multi-hop parabolic tray bounce calibrated for enlarged ~80% pod-fill framing
        let hopCycles = 3.0
        let hopPhase = normT * hopCycles
        let hopFrac = hopPhase - floor(hopPhase)
        let hopAmplitude = Float(0.044 * (1.0 - 0.32 * normT))
        let y = dieHalfSize + 4.0 * hopAmplitude * Float(hopFrac * (1.0 - hopFrac))

        // Compact figure-eight elastic tray wander (±0.022 m) preventing pod border clipping
        let wanderRadius = Float(0.022 * (1.0 - 0.25 * normT))
        let angle = Float(normT * 5.2) + orbitPhaseOffset
        let x = sin(angle) * wanderRadius
        let z = sin(angle * 1.45 + 0.9) * wanderRadius * 0.72

        let newPos = SIMD3<Float>(x, y, z)
        liveVelocity = (newPos - currentPosition) / Float(dt)
        currentPosition = newPos

        // Precessing 3D angular velocity maintaining brisk 4–5 rps spin
        let blend = Float(0.5 + 0.5 * sin(normT * .pi * 2.2))
        let liveAxis = simd_normalize(simd_mix(spinAxisA, spinAxisB, SIMD3<Float>(repeating: blend)))
        let dTheta = angularSpeedRadPerSec * Float(dt)
        let deltaQ = simd_quatf(angle: dTheta, axis: liveAxis)
        currentOrientation = simd_normalize(deltaQ * currentOrientation)

        lockSpinAxis = liveAxis
        lockAngularSpeed = angularSpeedRadPerSec
        lastStage1Time = elapsed
    }

    // MARK: - Stage 2 (T_lock .. T_total, fixed 260 ms smooth settle)

    private func beginStage2Settle() {
        phase = .stage2Settling

        // Lock exact outcome (1...6) from LudoCore (FastTap or PsychologicalDiceBrain / fair RNG)
        let lockedFace = max(1, min(6, onLockWindowReached?() ?? 6))
        displayedFace = lockedFace

        lockPosition = currentPosition
        lockVelocity = liveVelocity
        lockOrientation = currentOrientation

        // Compute upright target orientation for `lockedFace` aligned to the nearest natural yaw
        // from `lockOrientation` so the die rolls forward into place with ZERO backward twist.
        let baseUpright = DiceMeshFactory.uprightQuaternion(for: lockedFace)
        let bestYaw = nearestNaturalYaw(from: lockOrientation, baseFaceQuat: baseUpright)
        var qTarget = simd_normalize(simd_quatf(angle: bestYaw, axis: SIMD3(0, 1, 0)) * baseUpright)

        // Ensure shortest-arc quaternion hemisphere sign
        if simd_dot(lockOrientation.vector, qTarget.vector) < 0 {
            qTarget = simd_quatf(vector: -qTarget.vector)
        }
        targetOrientation = qTarget
        targetPosition = SIMD3(0, dieHalfSize, 0)
    }

    private func sampleStage2(settleElapsed: Double) {
        let u = Float(min(1.0, max(0.0, settleElapsed / settleDurationSeconds)))

        // Fire one crisp final tray-floor settle impact when the die touches down at u ≈ 0.62
        if !firedSettleBounce && u >= 0.62 {
            firedSettleBounce = true
            onPhysicalBounce?(3, 0.60)
        }

        // 1. Cubic Hermite XZ glide from live (lockPosition, lockVelocity) -> (0, 0) with zero exit speed
        let T = Float(settleDurationSeconds)
        let u2 = u * u
        let u3 = u2 * u
        let h00 = 2 * u3 - 3 * u2 + 1
        let h10 = u3 - 2 * u2 + u
        let h01 = -2 * u3 + 3 * u2

        let vx = max(-0.45, min(0.45, lockVelocity.x)) * T
        let vz = max(-0.45, min(0.45, lockVelocity.z)) * T

        let x = h00 * lockPosition.x + h10 * vx + h01 * targetPosition.x
        let z = h00 * lockPosition.z + h10 * vz + h01 * targetPosition.z

        // 2. Smooth parabolic landing onto floor at u = 0.62 + tiny natural secondary micro-hop (u = 0.62...1.0)
        let y: Float
        if u < 0.62 {
            let p = u / 0.62
            let arch = 0.042 * (1.0 - p) * sin(p * .pi)
            y = simd_mix(lockPosition.y, dieHalfSize, p * p) + arch
        } else {
            let p = (u - 0.62) / 0.38
            let microBounce = 0.011 * sin(p * .pi) * (1.0 - 0.5 * p)
            y = dieHalfSize + microBounce
        }
        currentPosition = SIMD3(x, max(dieHalfSize, y), z)

        // 3. Smooth decelerating continuation spin blended into exact `targetOrientation`
        // At u = 0: matches `lockOrientation` and angular speed `lockAngularSpeed` seamlessly (zero snap).
        // By u = 1: rests cleanly at exact `targetOrientation` with tiny damped floor settle rock.
        let deceleratedAngle = lockAngularSpeed * T * 0.24 * (1.0 - pow(1.0 - u, 2.2))
        let continuationQuat = simd_normalize(simd_quatf(angle: deceleratedAngle, axis: lockSpinAxis) * lockOrientation)

        var qGoal = targetOrientation
        if simd_dot(continuationQuat.vector, qGoal.vector) < 0 {
            qGoal = simd_quatf(vector: -qGoal.vector)
        }

        // Smooth quintic blend from continuing momentum into locked upright face
        let blend = u * u * u * (u * (u * 6.0 - 15.0) + 10.0)
        var blended = simd_slerp(continuationQuat, qGoal, blend)

        // Subtle physical settle tilt-rock as the die seats flat on the floor (decays strictly to 0 at u = 1)
        if u > 0.62 {
            let rp = (u - 0.62) / 0.38
            let rockAngle: Float = 0.055 * sin(rp * .pi * 2.0) * (1.0 - rp)
            let rockQ = simd_quatf(angle: rockAngle, axis: SIMD3(0.7, 0, 0.7))
            blended = simd_normalize(rockQ * blended)
        }
        currentOrientation = simd_normalize(blended)
    }

    private func nearestNaturalYaw(from liveQuat: simd_quatf, baseFaceQuat: simd_quatf) -> Float {
        // Test 12 yaw angles around Y (kept near ±28° of straight square alignment for crisp table readability)
        var bestYaw: Float = 0.0
        var bestDot: Float = -2.0
        let candidates: [Float] = [-0.28, -0.18, -0.08, 0.0, 0.08, 0.18, 0.28]
        for yaw in candidates {
            let candidate = simd_normalize(simd_quatf(angle: yaw, axis: SIMD3(0, 1, 0)) * baseFaceQuat)
            let d = abs(simd_dot(liveQuat.vector, candidate.vector))
            if d > bestDot {
                bestDot = d
                bestYaw = yaw
            }
        }
        return bestYaw
    }

    private func durationSeconds(_ duration: Duration) -> Double {
        let comps = duration.components
        return Double(comps.seconds) + Double(comps.attoseconds) * 1e-18
    }

    private func nextUnitFloat() -> Float {
        seedCounter &+= 0x9E37_79B9_7F4A_7C15
        var z = seedCounter
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        z = z ^ (z >> 31)
        return Float(z & 0xFFFF) / 65535.0
    }
}
