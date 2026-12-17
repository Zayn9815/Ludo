import Foundation

/// Exact timing parameters controlling the invariant two-stage 3D dice roll duration:
/// `T_lock = firstTapMaxMs + (5 * interTapMaxMs) + postTapGuardMs`
/// `T_total = T_lock + settleDurationMs` (`260 ms` fixed settle)
/// Never affected by `GameSpeed` or by whether the player tapped `0`, `1...6`, slow, or `7+` times.
public struct TapTimingConfig: Codable, Sendable, Equatable {
    public static let defaultFirstTapMaxMs: Int = 210
    public static let defaultInterTapMaxMs: Int = 195
    public static let defaultPostTapGuardMs: Int = 180

    public static let settleDurationMs: Int = 260
    public static let slowRollWarningThresholdMs: Int = 1_850

    /// Bounce filter between consecutive touches on the SAME touch surface.
    public static let sameSurfaceBounceFilterMs: Int = 45
    /// Bounce filter between touches on DIFFERENT touch surfaces (e.g., Dice Pod Tap 0 -> Stealth Edge Tap 1).
    public static let crossSurfaceBounceFilterMs: Int = 12

    public static let firstTapSliderRange: ClosedRange<Int> = 110...350
    public static let firstTapTypedClampRange: ClosedRange<Int> = 80...500

    public static let interTapSliderRange: ClosedRange<Int> = 100...300
    public static let interTapTypedClampRange: ClosedRange<Int> = 80...400

    public static let postTapGuardSliderRange: ClosedRange<Int> = 100...320
    public static let postTapGuardTypedClampRange: ClosedRange<Int> = 80...450

    public var firstTapMaxMs: Int {
        didSet { firstTapMaxMs = Self.clampFirstTap(firstTapMaxMs) }
    }

    public var interTapMaxMs: Int {
        didSet { interTapMaxMs = Self.clampInterTap(interTapMaxMs) }
    }

    public var postTapGuardMs: Int {
        didSet { postTapGuardMs = Self.clampPostTapGuard(postTapGuardMs) }
    }

    public static let `default` = TapTimingConfig(
        firstTapMaxMs: defaultFirstTapMaxMs,
        interTapMaxMs: defaultInterTapMaxMs,
        postTapGuardMs: defaultPostTapGuardMs
    )

    public init(
        firstTapMaxMs: Int = defaultFirstTapMaxMs,
        interTapMaxMs: Int = defaultInterTapMaxMs,
        postTapGuardMs: Int = defaultPostTapGuardMs
    ) {
        self.firstTapMaxMs = Self.clampFirstTap(firstTapMaxMs)
        self.interTapMaxMs = Self.clampInterTap(interTapMaxMs)
        self.postTapGuardMs = Self.clampPostTapGuard(postTapGuardMs)
    }

    public static func clampFirstTap(_ ms: Int) -> Int {
        max(firstTapTypedClampRange.lowerBound, min(firstTapTypedClampRange.upperBound, ms))
    }

    public static func clampInterTap(_ ms: Int) -> Int {
        max(interTapTypedClampRange.lowerBound, min(interTapTypedClampRange.upperBound, ms))
    }

    public static func clampPostTapGuard(_ ms: Int) -> Int {
        max(postTapGuardTypedClampRange.lowerBound, min(postTapGuardTypedClampRange.upperBound, ms))
    }

    /// Stage 1 lock window (`T_lock`) in milliseconds. Default: `210 + 5*195 + 180 = 1,365 ms`.
    public var lockDurationMs: Int {
        firstTapMaxMs + (5 * interTapMaxMs) + postTapGuardMs
    }

    /// Total invariant 3D dice roll duration (`T_total = T_lock + 260 ms`). Default: `1,625 ms`.
    public var totalRollDurationMs: Int {
        lockDurationMs + Self.settleDurationMs
    }

    public var lockDurationSeconds: Double {
        Double(lockDurationMs) / 1000.0
    }

    public var settleDurationSeconds: Double {
        Double(Self.settleDurationMs) / 1000.0
    }

    public var totalRollDurationSeconds: Double {
        Double(totalRollDurationMs) / 1000.0
    }

    /// True if total roll time exceeds `1,850 ms` (`1.85 s`), prompting an inline warning in the Director Panel.
    public var exceedsSlowRollWarning: Bool {
        totalRollDurationMs > Self.slowRollWarningThresholdMs
    }

    /// Resets timing back to exact default values (`210 / 195 / 180 ms` -> `1,365 ms` lock / `1,625 ms` total).
    public mutating func resetToDefaults() {
        firstTapMaxMs = Self.defaultFirstTapMaxMs
        interTapMaxMs = Self.defaultInterTapMaxMs
        postTapGuardMs = Self.defaultPostTapGuardMs
    }
}
