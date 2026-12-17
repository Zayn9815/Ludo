import Foundation

public enum PlayMode: String, Codable, Sendable, CaseIterable, Identifiable {
    case passAndPlay
    case vsBots
    case teamUp2v2

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .passAndPlay: return "Pass & Play"
        case .vsBots: return "Vs Computer"
        case .teamUp2v2: return "2v2 Team Up"
        }
    }
}

public enum RuleVariant: String, Codable, Sendable, CaseIterable, Identifiable {
    case classic
    case quick
    case arrow
    case master

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .classic: return "Classic"
        case .quick: return "Quick"
        case .arrow: return "Arrow"
        case .master: return "Master"
        }
    }

    public var badgeLabel: String {
        rawValue.uppercased()
    }

    public var subtitle: String {
        switch self {
        case .classic: return "All 4 tokens in Base • Get 4 tokens to Crown"
        case .quick: return "1 token starts out • First 1 token to Crown wins"
        case .arrow: return "Cross-arm Arrow shortcut bridges (+10 steps)"
        case .master: return "Twin Blockades • Mandatory Capture • Capture Gate"
        }
    }

    public var pawnsRequiredToWin: Int {
        switch self {
        case .classic, .arrow, .master: return 4
        case .quick: return 1
        }
    }

    public var defaultCaptureGateEnabled: Bool {
        switch self {
        case .quick, .master: return true
        case .classic, .arrow: return false
        }
    }
}

/// Turn countdown timer setting (confirmed default: 20 seconds).
public enum TurnTimerOption: Int, Codable, Sendable, CaseIterable, Identifiable {
    case off = 0
    case fifteen = 15
    case twenty = 20
    case thirty = 30

    public var id: Int { rawValue }

    public var seconds: Int? {
        rawValue == 0 ? nil : rawValue
    }

    public var label: String {
        rawValue == 0 ? "Off" : "\(rawValue)s"
    }
}

/// Adjusts pawn hop speed, capture zip speed, and bot thinking delays ONLY.
/// NEVER changes the exact dice roll duration `T_total = T_lock + 260 ms`.
public enum GameSpeed: String, Codable, Sendable, CaseIterable, Identifiable {
    case normal
    case fast
    case turbo

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .normal: return "Normal"
        case .fast: return "Fast"
        case .turbo: return "Turbo"
        }
    }

    /// Seconds per forward pawn tile hop.
    public var pawnHopSeconds: Double {
        switch self {
        case .normal: return 0.145
        case .fast: return 0.105
        case .turbo: return 0.075
        }
    }

    /// Seconds per Arrow shortcut cross-arm glide.
    public var arrowGlideSeconds: Double {
        switch self {
        case .normal: return 0.24
        case .fast: return 0.18
        case .turbo: return 0.13
        }
    }

    /// Seconds per backward tile zip during capture return to base.
    public var captureZipStepSeconds: Double {
        switch self {
        case .normal: return 0.028
        case .fast: return 0.020
        case .turbo: return 0.014
        }
    }

    /// Base bot roll/move think delay range in seconds.
    public var botThinkRange: ClosedRange<Double> {
        switch self {
        case .normal: return 0.48...0.85
        case .fast: return 0.30...0.55
        case .turbo: return 0.18...0.34
        }
    }
}

public enum SeatController: String, Codable, Sendable, Hashable {
    case human
    case bot
}

public struct PlayerSeatConfig: Codable, Sendable, Hashable, Identifiable {
    public let seat: Seat
    public var name: String
    public var controller: SeatController

    public var id: Seat { seat }

    public init(seat: Seat, name: String? = nil, controller: SeatController) {
        self.seat = seat
        self.name = name ?? seat.defaultName
        self.controller = controller
    }
}

public struct MatchConfig: Codable, Sendable, Equatable {
    public var playMode: PlayMode
    public var variant: RuleVariant
    /// Ludo Star Capture-Gate toggle in Quick mode (enabled by default in Quick, and always enforced in Master):
    /// requires >= 1 capture before entering `step >= 51`.
    public var quickCaptureGateEnabled: Bool
    /// When enabled in 3P/4P non-team matches, play continues for 2nd/3rd place until `activeSeats.count - 1` seats finish.
    public var continueForPodium: Bool
    public var turnTimer: TurnTimerOption
    public var seats: [PlayerSeatConfig]

    public init(
        playMode: PlayMode,
        variant: RuleVariant,
        quickCaptureGateEnabled: Bool? = nil,
        continueForPodium: Bool = false,
        turnTimer: TurnTimerOption = .twenty,
        seats: [PlayerSeatConfig]
    ) {
        self.playMode = playMode
        self.variant = variant
        self.quickCaptureGateEnabled = quickCaptureGateEnabled ?? variant.defaultCaptureGateEnabled
        self.continueForPodium = continueForPodium
        self.turnTimer = turnTimer
        self.seats = seats.sorted { $0.seat.rawValue < $1.seat.rawValue }
    }

    /// Standard seat layouts enforcing diagonal seating for 1v1 (Seat 0 Red vs Seat 2 Yellow)
    /// and diagonal partners for 2v2 (0+2 vs 1+3).
    public static func standard(
        playMode: PlayMode,
        variant: RuleVariant,
        playerCount: Int = 4,
        quickCaptureGateEnabled: Bool? = nil,
        continueForPodium: Bool = false,
        turnTimer: TurnTimerOption = .twenty,
        customNames: [Seat: String] = [:]
    ) -> MatchConfig {
        let clampedCount = playMode == .teamUp2v2 ? 4 : max(2, min(4, playerCount))
        let activeSeats: [Seat]
        switch clampedCount {
        case 2:
            // Mandatory 1v1 diagonal seating: Red (0) & Yellow (2)
            activeSeats = [.red, .yellow]
        case 3:
            activeSeats = [.red, .green, .yellow]
        default:
            activeSeats = [.red, .green, .yellow, .blue]
        }

        let seatConfigs: [PlayerSeatConfig] = activeSeats.enumerated().map { idx, seat in
            let controller: SeatController
            switch playMode {
            case .passAndPlay:
                controller = .human
            case .vsBots:
                controller = (idx == 0) ? .human : .bot
            case .teamUp2v2:
                controller = (seat == .red) ? .human : .bot
            }
            let fallbackName = controller == .bot ? "\(seat.defaultName) Bot" : seat.defaultName
            return PlayerSeatConfig(
                seat: seat,
                name: customNames[seat] ?? fallbackName,
                controller: controller
            )
        }

        return MatchConfig(
            playMode: playMode,
            variant: variant,
            quickCaptureGateEnabled: quickCaptureGateEnabled,
            continueForPodium: continueForPodium,
            turnTimer: turnTimer,
            seats: seatConfigs
        )
    }

    public var activeSeats: [Seat] {
        seats.map(\.seat)
    }

    /// True whenever the match enforces >= 1 enemy capture before entering Home Stretch (`51...55`).
    public var enforcesCaptureGate: Bool {
        switch variant {
        case .master:
            return true
        case .quick:
            return quickCaptureGateEnabled
        case .classic, .arrow:
            return false
        }
    }

    public func seatConfig(for seat: Seat) -> PlayerSeatConfig? {
        seats.first { $0.seat == seat }
    }
}
