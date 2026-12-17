import Foundation

/// Six independent per-seat favorability tiers.
/// `normal` completely bypasses the psychological brain and rolls via pure RNG.
public enum FavorabilityTier: String, Codable, Sendable, CaseIterable, Identifiable {
    case lessFavorable
    case normal
    case littleFavorable
    case moreFavorable
    case highFavorable
    case extraFavorable

    public var id: String { rawValue }

    public var plainTitle: String {
        switch self {
        case .lessFavorable: return "Less Favorable"
        case .normal: return "Normal"
        case .littleFavorable: return "Little Favorable"
        case .moreFavorable: return "More Favorable"
        case .highFavorable: return "High Favorable"
        case .extraFavorable: return "Extra Favorable"
        }
    }

    public var disguisedTitle: String {
        switch self {
        case .lessFavorable: return "Profile -1 (Drag)"
        case .normal: return "Profile 0 (Baseline)"
        case .littleFavorable: return "Profile +1 (Mild)"
        case .moreFavorable: return "Profile +2 (Balanced)"
        case .highFavorable: return "Profile +3 (Elevated)"
        case .extraFavorable: return "Profile +4 (Peak)"
        }
    }

    /// Base softmax temperature beta applied to roller-POV move scores `[-100, +100]`.
    public var baseBeta: Double {
        switch self {
        case .lessFavorable: return -0.044
        case .normal: return 0.0
        case .littleFavorable: return 0.020
        case .moreFavorable: return 0.040
        case .highFavorable: return 0.064
        case .extraFavorable: return 0.095
        }
    }

    /// SuspicionHeat threshold that triggers 1-2 fair Alibi Turns.
    public var alibiHeatThreshold: Double {
        switch self {
        case .lessFavorable, .normal: return 100.0
        case .littleFavorable: return 46.0
        case .moreFavorable: return 56.0
        case .highFavorable: return 70.0
        case .extraFavorable: return 84.0
        }
    }

    public var supportsDecoySacrifice: Bool {
        switch self {
        case .moreFavorable, .highFavorable, .extraFavorable:
            return true
        case .lessFavorable, .normal, .littleFavorable:
            return false
        }
    }

    public var supportsEmergencyVeteranOverride: Bool {
        switch self {
        case .highFavorable, .extraFavorable:
            return true
        default:
            return false
        }
    }
}

public struct SeatFavorabilitySetting: Codable, Sendable, Equatable {
    public var tier: FavorabilityTier
    /// Optional fine-tune offset in `[-1.0, +1.0]` nudging temperature smoothly within adjacent bands.
    public var fineTune: Double

    public init(tier: FavorabilityTier = .normal, fineTune: Double = 0.0) {
        self.tier = tier
        self.fineTune = max(-1.0, min(1.0, fineTune))
    }

    /// True if this seat should completely bypass the psychological brain (pure 1/6 RNG).
    public var isStrictlyNormal: Bool {
        tier == .normal && abs(fineTune) < 0.0001
    }

    /// Effective softmax beta combining tier and optional fine-tune adjustment.
    public var effectiveBeta: Double {
        if isStrictlyNormal { return 0.0 }
        return tier.baseBeta + (fineTune * 0.012)
    }
}

public enum EnemyInFrontMode: String, Codable, Sendable, CaseIterable, Identifiable {
    case standard
    case smartSnipe
    case safeLeapfrog
    case autoArmFastTaps

    public var id: String { rawValue }

    public var plainTitle: String {
        switch self {
        case .standard: return "Standard"
        case .smartSnipe: return "Smart Snipe"
        case .safeLeapfrog: return "Safe Leapfrog"
        case .autoArmFastTaps: return "Auto-Arm Fast Taps"
        }
    }

    public var disguisedTitle: String {
        switch self {
        case .standard: return "Heuristic A (Default)"
        case .smartSnipe: return "Heuristic B (Intercept)"
        case .safeLeapfrog: return "Heuristic C (Bypass)"
        case .autoArmFastTaps: return "Heuristic D (Trigger)"
        }
    }
}

/// Toggleable `Less Favorable` psychological mechanics (persisted across app launches).
public struct LessFavorableOptions: Codable, Sendable, Equatable {
    /// Caps Triple-6 probability strictly <= 0.25 (25% max) when ON, <= 1/6 when OFF.
    public var tripleSixBurnTrap: Bool
    public var nearMissOvershoots: Bool
    public var splitSafeStarsAndBlockades: Bool
    public var parkInEnemyRange: Bool
    public var delayExactHomeEntry: Bool

    public init(
        tripleSixBurnTrap: Bool = true,
        nearMissOvershoots: Bool = true,
        splitSafeStarsAndBlockades: Bool = true,
        parkInEnemyRange: Bool = true,
        delayExactHomeEntry: Bool = true
    ) {
        self.tripleSixBurnTrap = tripleSixBurnTrap
        self.nearMissOvershoots = nearMissOvershoots
        self.splitSafeStarsAndBlockades = splitSafeStarsAndBlockades
        self.parkInEnemyRange = parkInEnemyRange
        self.delayExactHomeEntry = delayExactHomeEntry
    }
}

public enum FastTapMode: String, Codable, Sendable, CaseIterable, Identifiable {
    case off
    case alwaysActive
    case psychologicalRiskGated

    public var id: String { rawValue }

    public var plainTitle: String {
        switch self {
        case .off: return "Off"
        case .alwaysActive: return "Always Active"
        case .psychologicalRiskGated: return "Psychological Risk-Gated"
        }
    }

    public var disguisedTitle: String {
        switch self {
        case .off: return "Disabled"
        case .alwaysActive: return "Continuous Capture"
        case .psychologicalRiskGated: return "Event-Gated Capture"
        }
    }
}

public enum TapInputSurface: String, Codable, Sendable, CaseIterable, Identifiable {
    case directDicePod
    case stealthEdgeZone

    public var id: String { rawValue }

    public var plainTitle: String {
        switch self {
        case .directDicePod: return "Direct Dice Pod"
        case .stealthEdgeZone: return "Invisible Stealth Bezel / Edge Zone"
        }
    }

    public var disguisedTitle: String {
        switch self {
        case .directDicePod: return "Primary Pod Sensor"
        case .stealthEdgeZone: return "Secondary Bezel Strip"
        }
    }
}

/// Placement options for the Invisible Stealth Bezel / Edge Zone (avoiding the iOS Home Indicator).
public enum StealthZonePlacement: String, Codable, Sendable, CaseIterable, Identifiable {
    case lowerBottomStrip
    case bottomLeftRail
    case bottomRightRail
    case bothSideLowerRails

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .lowerBottomStrip: return "Lower Bottom Strip"
        case .bottomLeftRail: return "Bottom-Left Edge Rail"
        case .bottomRightRail: return "Bottom-Right Edge Rail"
        case .bothSideLowerRails: return "Both Side Lower Rails"
        }
    }
}

public struct RiskGateTriggers: Codable, Sendable, Equatable {
    public var chasedFromBehind: Bool
    public var steppingIntoDanger: Bool
    public var enemyInFront: Bool
    public var exposedVeteranPawn: Bool
    public var homeStretchEntry: Bool
    /// Off by default: subtle ~10% corner-dot brightness shift or faint single turn-start haptic when armed.
    public var riskArmedMicroTell: Bool
    public var microTellUsesHaptic: Bool

    public init(
        chasedFromBehind: Bool = true,
        steppingIntoDanger: Bool = true,
        enemyInFront: Bool = true,
        exposedVeteranPawn: Bool = false,
        homeStretchEntry: Bool = false,
        riskArmedMicroTell: Bool = false,
        microTellUsesHaptic: Bool = false
    ) {
        self.chasedFromBehind = chasedFromBehind
        self.steppingIntoDanger = steppingIntoDanger
        self.enemyInFront = enemyInFront
        self.exposedVeteranPawn = exposedVeteranPawn
        self.homeStretchEntry = homeStretchEntry
        self.riskArmedMicroTell = riskArmedMicroTell
        self.microTellUsesHaptic = microTellUsesHaptic
    }
}

/// Persistent configuration for the hidden Director Panel.
public struct DirectorConfig: Codable, Sendable, Equatable {
    public var disguiseLabels: Bool
    /// Optional 4-digit PIN (nil or empty means unlocked without PIN).
    public var pinCode: String?
    public var seatSettings: [Seat: SeatFavorabilitySetting]
    public var fastTapMode: FastTapMode
    public var fastTapEnabledSeats: Set<Seat>
    public var tapInputSurface: TapInputSurface
    public var stealthZonePlacement: StealthZonePlacement
    public var tapTiming: TapTimingConfig
    public var riskGateTriggers: RiskGateTriggers
    public var enemyInFrontMode: EnemyInFrontMode
    public var lessFavorableOptions: LessFavorableOptions
    public var calmAverageBalancingEnabled: Bool

    public init(
        disguiseLabels: Bool = false,
        pinCode: String? = nil,
        seatSettings: [Seat: SeatFavorabilitySetting] = Dictionary(uniqueKeysWithValues: Seat.allCases.map { ($0, SeatFavorabilitySetting()) }),
        fastTapMode: FastTapMode = .off,
        fastTapEnabledSeats: Set<Seat> = [.red],
        tapInputSurface: TapInputSurface = .stealthEdgeZone,
        stealthZonePlacement: StealthZonePlacement = .lowerBottomStrip,
        tapTiming: TapTimingConfig = .default,
        riskGateTriggers: RiskGateTriggers = RiskGateTriggers(),
        enemyInFrontMode: EnemyInFrontMode = .standard,
        lessFavorableOptions: LessFavorableOptions = LessFavorableOptions(),
        calmAverageBalancingEnabled: Bool = true
    ) {
        self.disguiseLabels = disguiseLabels
        self.pinCode = pinCode
        self.seatSettings = seatSettings
        self.fastTapMode = fastTapMode
        self.fastTapEnabledSeats = fastTapEnabledSeats
        self.tapInputSurface = tapInputSurface
        self.stealthZonePlacement = stealthZonePlacement
        self.tapTiming = tapTiming
        self.riskGateTriggers = riskGateTriggers
        self.enemyInFrontMode = enemyInFrontMode
        self.lessFavorableOptions = lessFavorableOptions
        self.calmAverageBalancingEnabled = calmAverageBalancingEnabled
    }

    public func setting(for seat: Seat) -> SeatFavorabilitySetting {
        seatSettings[seat] ?? SeatFavorabilitySetting()
    }

    public var isPINEnabled: Bool {
        guard let pinCode else { return false }
        return pinCode.count == 4 && pinCode.allSatisfy(\.isNumber)
    }

    /// One-tap "Instant Fair Reset" panic action:
    /// Resets all 4 seats to Normal, turns Fast-Tap Off, while preserving calibrated timing & Stealth Zone placement.
    public mutating func applyInstantFairReset() {
        for seat in Seat.allCases {
            seatSettings[seat] = SeatFavorabilitySetting(tier: .normal, fineTune: 0.0)
        }
        fastTapMode = .off
    }
}
