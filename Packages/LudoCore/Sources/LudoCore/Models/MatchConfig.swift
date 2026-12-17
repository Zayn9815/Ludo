import Foundation

public enum PlayMode: String, Codable, Sendable, CaseIterable, Identifiable {
    case passAndPlay
    case vsBots
    case teamUp2v2

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .passAndPlay: return "Pass & Play"
        case .vsBots: return "Offline vs Bots"
        case .teamUp2v2: return "2v2 Team Up"
        }
    }
}

public enum RuleVariant: String, Codable, Sendable, CaseIterable, Identifiable {
    case classic
    case quick
    case master

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .classic: return "Classic"
        case .quick: return "Quick"
        case .master: return "Master"
        }
    }

    public var subtitle: String {
        switch self {
        case .classic: return "Get all 4 soldiers to the Crown"
        case .quick: return "First soldier to the Crown wins"
        case .master: return "Twin Blockades & mandatory capture"
        }
    }

    public var pawnsRequiredToWin: Int {
        switch self {
        case .classic, .master: return 4
        case .quick: return 1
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
    /// Optional Ludo Star capture-gate toggle in Quick mode: requires >= 1 capture before entering `step >= 51`.
    public var quickCaptureGateEnabled: Bool
    public var turnTimer: TurnTimerOption
    public var seats: [PlayerSeatConfig]

    public init(
        playMode: PlayMode,
        variant: RuleVariant,
        quickCaptureGateEnabled: Bool = false,
        turnTimer: TurnTimerOption = .twenty,
        seats: [PlayerSeatConfig]
    ) {
        self.playMode = playMode
        self.variant = variant
        self.quickCaptureGateEnabled = quickCaptureGateEnabled
        self.turnTimer = turnTimer
        self.seats = seats.sorted { $0.seat.rawValue < $1.seat.rawValue }
    }

    /// Standard seat layouts enforcing diagonal seating for 1v1 (Seat 0 Red vs Seat 2 Yellow)
    /// and diagonal partners for 2v2 (0+2 vs 1+3).
    public static func standard(
        playMode: PlayMode,
        variant: RuleVariant,
        playerCount: Int = 4,
        quickCaptureGateEnabled: Bool = false,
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
                // Human plays Red (0) with Bot teammate Yellow (2) vs Bots Green (1) & Blue (3),
                // or customizable in Match Setup.
                controller = (seat == .red) ? .human : .bot
            }
            let fallbackName: String
            if controller == .bot {
                fallbackName = "\(seat.defaultName) Bot"
            } else {
                fallbackName = seat.defaultName
            }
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
            turnTimer: turnTimer,
            seats: seatConfigs
        )
    }

    public var activeSeats: [Seat] {
        seats.map(\.seat)
    }

    public func seatConfig(for seat: Seat) -> PlayerSeatConfig? {
        seats.first { $0.seat == seat }
    }
}
