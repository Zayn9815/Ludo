import Foundation

/// Raw physical touch surface identity passed from touch-down handlers (`touchesBegan`).
public enum TouchOriginSurface: String, Codable, Sendable, Equatable {
    case dicePod
    case stealthEdgeZone
}

public enum FastTapResolution: Sendable, Equatable {
    /// 0 secret taps occurred -> normal non-tapped roll (fair RNG or seat favorability tier).
    case normalRoll
    /// 1...6 fast taps arrived within timing budgets -> lock this exact face at `T_lock`.
    case forcedFace(Int)
    /// Late Tap 1, late inter-tap gap, or >= 7 taps -> cancelled silently to normal roll.
    case cancelledToNormal(reason: CancelReason)

    public enum CancelReason: String, Sendable, Equatable {
        case firstTapTooLate
        case interTapTooSlow
        case overflowSevenOrMore
    }

    public var forcedValue: Int? {
        if case .forcedFace(let face) = self { return face }
        return nil
    }
}

/// Millisecond-accurate state machine governing Stage 1 `(0, T_lock]` secret tap capture.
/// - `Tap 0` starts the roll on `dicePod` at `t = 0`.
/// - Enforces `45 ms` same-surface vs. `12 ms` cross-surface bounce filtering.
/// - Under `.stealthEdgeZone`, ignores ALL subsequent `.dicePod` touches after `Tap 0`.
/// - Produces ZERO timing shrinkage or extension: every roll always locks at exact `T_lock`
///   and finishes at exact `T_total = T_lock + 260 ms`.
public struct FastTapSession: Sendable, Equatable {
    public let timing: TapTimingConfig
    public let inputSurface: TapInputSurface
    public let isArmed: Bool
    /// Start timestamp in milliseconds (`CACurrentMediaTime() * 1000` or synthetic test clock).
    public let startTimeMs: Double

    public private(set) var acceptedTapCount: Int = 0
    public private(set) var isCancelled: Bool = false
    public private(set) var cancelReason: FastTapResolution.CancelReason?
    private var lastTouchTimeMs: Double
    private var lastTouchSurface: TouchOriginSurface
    private var lastAcceptedTapTimeMs: Double?

    public init(
        timing: TapTimingConfig,
        inputSurface: TapInputSurface,
        isArmed: Bool,
        startTimeMs: Double
    ) {
        self.timing = timing
        self.inputSurface = inputSurface
        self.isArmed = isArmed
        self.startTimeMs = startTimeMs
        // Tap 0 always originates on the Dice Pod at t = 0.
        self.lastTouchTimeMs = startTimeMs
        self.lastTouchSurface = .dicePod
        self.lastAcceptedTapTimeMs = nil
    }

    /// Invariant Stage 1 lock duration in milliseconds.
    public var lockDurationMs: Int { timing.lockDurationMs }

    /// Invariant total roll duration (`T_lock + 260 ms`) unaffected by tap count, cancellations, or `GameSpeed`.
    public var totalRollDurationMs: Int { timing.totalRollDurationMs }

    /// Registers a raw touch-down event (`touchesBegan`) on `surface` at `timestampMs`.
    public mutating func registerTouchDown(surface: TouchOriginSurface, atMs timestampMs: Double) {
        guard isArmed else { return }

        let elapsedMs = timestampMs - startTimeMs
        // Ignore touches before start or strictly after T_lock.
        guard elapsedMs > 0.0, elapsedMs <= Double(timing.lockDurationMs) else {
            return
        }

        // Enforce input surface routing:
        // In Invisible Stealth Bezel/Edge Zone mode, extra touches on Dice Pod after Tap 0 are completely ignored.
        switch inputSurface {
        case .directDicePod:
            guard surface == .dicePod else { return }
        case .stealthEdgeZone:
            guard surface == .stealthEdgeZone else { return }
        }

        // Dual-threshold bounce filter:
        // 45 ms between consecutive touches on the SAME surface; 12 ms across DIFFERENT surfaces.
        let dtSinceLastTouch = timestampMs - lastTouchTimeMs
        let bounceThreshold = (surface == lastTouchSurface)
            ? Double(TapTimingConfig.sameSurfaceBounceFilterMs)
            : Double(TapTimingConfig.crossSurfaceBounceFilterMs)

        if dtSinceLastTouch < bounceThreshold {
            return
        }

        lastTouchTimeMs = timestampMs
        lastTouchSurface = surface

        // Once cancelled during Stage 1, remain cancelled until T_lock without altering T_lock.
        guard !isCancelled else { return }

        if acceptedTapCount == 0 {
            // Tap 1 must arrive within `firstTapMaxMs` of Tap 0.
            if elapsedMs <= Double(timing.firstTapMaxMs) {
                acceptedTapCount = 1
                lastAcceptedTapTimeMs = timestampMs
            } else {
                isCancelled = true
                cancelReason = .firstTapTooLate
            }
        } else {
            // Subsequent tap must arrive within `interTapMaxMs` of the previous accepted tap.
            let prevMs = lastAcceptedTapTimeMs ?? startTimeMs
            let gapMs = timestampMs - prevMs
            if gapMs > Double(timing.interTapMaxMs) {
                isCancelled = true
                cancelReason = .interTapTooSlow
            } else {
                acceptedTapCount += 1
                lastAcceptedTapTimeMs = timestampMs
                if acceptedTapCount >= 7 {
                    isCancelled = true
                    cancelReason = .overflowSevenOrMore
                }
            }
        }
    }

    /// Resolves the final Stage 1 result at `t == T_lock`.
    public func resolveAtLock() -> FastTapResolution {
        guard isArmed else { return .normalRoll }
        if isCancelled {
            return .cancelledToNormal(reason: cancelReason ?? .interTapTooSlow)
        }
        if (1...6).contains(acceptedTapCount) {
            return .forcedFace(acceptedTapCount)
        }
        return .normalRoll
    }
}
