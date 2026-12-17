import Foundation

public struct CalibrationBurst: Sendable, Equatable {
    public let firstGapMs: Double
    public let interGapsMs: [Double]

    public init(firstGapMs: Double, interGapsMs: [Double]) {
        self.firstGapMs = firstGapMs
        self.interGapsMs = interGapsMs
    }
}

public struct CalibrationSuggestion: Sendable, Equatable {
    public let suggestedTiming: TapTimingConfig
    public let measuredMaxFirstGapMs: Int
    public let measuredMaxInterGapMs: Int
    public let burstCount: Int

    public init(
        suggestedTiming: TapTimingConfig,
        measuredMaxFirstGapMs: Int,
        measuredMaxInterGapMs: Int,
        burstCount: Int
    ) {
        self.suggestedTiming = suggestedTiming
        self.measuredMaxFirstGapMs = measuredMaxFirstGapMs
        self.measuredMaxInterGapMs = measuredMaxInterGapMs
        self.burstCount = burstCount
    }
}

/// Private "Calibrate My Tap Rhythm" engine.
/// Measures real practice bursts and previews cushioned timing suggestions,
/// NEVER overwriting the user's active `TapTimingConfig` until `confirmAndApply(to:)` is explicitly called.
public struct TapCalibrator: Sendable, Equatable {
    public private(set) var bursts: [CalibrationBurst] = []
    public private(set) var pendingSuggestion: CalibrationSuggestion?

    private var activeBurstTimestampsMs: [Double] = []

    /// Comfortable rhythm cushion added on top of measured peak gaps.
    public static let firstTapCushionMs: Double = 35.0
    public static let interTapCushionMs: Double = 30.0
    public static let defaultGuardMarginMs: Double = 15.0

    public init() {}

    /// Records a practice tap inside the current burst.
    /// Call `finishBurst()` after a short pause (e.g. > 550 ms) or manual "Next Burst".
    public mutating func recordPracticeTap(atMs timestampMs: Double) {
        if let last = activeBurstTimestampsMs.last, (timestampMs - last) < Double(TapTimingConfig.crossSurfaceBounceFilterMs) {
            return
        }
        activeBurstTimestampsMs.append(timestampMs)
    }

    /// Commits the current practice burst (requiring at least Tap 0 + 2 follow-up taps)
    /// and updates `pendingSuggestion` WITHOUT altering any live settings.
    @discardableResult
    public mutating func finishCurrentBurst(currentGuardMs: Int = TapTimingConfig.defaultPostTapGuardMs) -> CalibrationSuggestion? {
        defer { activeBurstTimestampsMs.removeAll() }
        guard activeBurstTimestampsMs.count >= 3 else {
            return pendingSuggestion
        }

        let firstGap = activeBurstTimestampsMs[1] - activeBurstTimestampsMs[0]
        var interGaps: [Double] = []
        for idx in 2..<activeBurstTimestampsMs.count {
            interGaps.append(activeBurstTimestampsMs[idx] - activeBurstTimestampsMs[idx - 1])
        }

        let burst = CalibrationBurst(firstGapMs: firstGap, interGapsMs: interGaps)
        bursts.append(burst)
        recomputeSuggestion(currentGuardMs: currentGuardMs)
        return pendingSuggestion
    }

    /// Adds a pre-measured burst directly (useful for testing or multi-burst import).
    @discardableResult
    public mutating func addBurst(_ burst: CalibrationBurst, currentGuardMs: Int = TapTimingConfig.defaultPostTapGuardMs) -> CalibrationSuggestion? {
        bursts.append(burst)
        recomputeSuggestion(currentGuardMs: currentGuardMs)
        return pendingSuggestion
    }

    public mutating func resetPractice() {
        bursts.removeAll()
        activeBurstTimestampsMs.removeAll()
        pendingSuggestion = nil
    }

    /// Explicitly applies `pendingSuggestion` onto `activeConfig` ONLY when the user taps "Confirm & Apply".
    @discardableResult
    public func confirmAndApply(to activeConfig: inout TapTimingConfig) -> Bool {
        guard let suggestion = pendingSuggestion else { return false }
        activeConfig = suggestion.suggestedTiming
        return true
    }

    private mutating func recomputeSuggestion(currentGuardMs: Int) {
        guard !bursts.isEmpty else {
            pendingSuggestion = nil
            return
        }

        let maxFirst = bursts.map(\.firstGapMs).max() ?? Double(TapTimingConfig.defaultFirstTapMaxMs)
        let allInter = bursts.flatMap(\.interGapsMs)
        let maxInter = allInter.max() ?? Double(TapTimingConfig.defaultInterTapMaxMs)

        let suggestedFirst = TapTimingConfig.clampFirstTap(Int((maxFirst + Self.firstTapCushionMs).rounded()))
        let suggestedInter = TapTimingConfig.clampInterTap(Int((maxInter + Self.interTapCushionMs).rounded()))
        let suggestedGuard = TapTimingConfig.clampPostTapGuard(
            max(currentGuardMs, Int((maxInter + Self.defaultGuardMarginMs).rounded()))
        )

        pendingSuggestion = CalibrationSuggestion(
            suggestedTiming: TapTimingConfig(
                firstTapMaxMs: suggestedFirst,
                interTapMaxMs: suggestedInter,
                postTapGuardMs: suggestedGuard
            ),
            measuredMaxFirstGapMs: Int(maxFirst.rounded()),
            measuredMaxInterGapMs: Int(maxInter.rounded()),
            burstCount: bursts.count
        )
    }
}
