import Foundation

public enum PlayMode: String, Codable, Sendable, CaseIterable, Identifiable {
    case passAndPlay
    case vsBots
    case teamUp2v2
    case onlineQuickMatch
    case onlinePrivateRoom
    case onlineClubTwist

    public var id: String { rawValue }

    public var isOnline: Bool {
        switch self {
        case .onlineQuickMatch, .onlinePrivateRoom, .onlineClubTwist:
            return true
        case .passAndPlay, .vsBots, .teamUp2v2:
            return false
        }
    }

    public var title: String {
        switch self {
        case .passAndPlay:       return "Pass & Play"
        case .vsBots:            return "Vs Computer"
        case .teamUp2v2:         return "2v2 Team Up"
        case .onlineQuickMatch:  return "Online Match"
        case .onlinePrivateRoom: return "Private Room"
        case .onlineClubTwist:   return "Club Ludo Twist"
        }
    }
}

public enum MasterBlockadeStyle: String, Codable, Sendable, CaseIterable, Identifiable {
    /// Authentic Ludo Star Joint Token: 2 same-seat tokens on non-safe outer tile pair with King crown,
    /// move together on EVEN rolls (2/4/6) by roll/2 (1/2/3) steps, block single enemies, capture/be captured as pair,
    /// and auto-split on safe squares or entering Home Stretch.
    case jointTokenAuthentic
    /// Legacy Twin Blockade: 2 same-seat tokens block enemies while moving individually 1..6 + mandatory capture.
    case classicTwinBlockade

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .jointTokenAuthentic: return "Joint Token (Even 2/4/6)"
        case .classicTwinBlockade: return "Classic Twin Blockade"
        }
    }
}

public enum RuleVariant: String, Codable, Sendable, CaseIterable, Identifiable {
    case classic
    case quick
    case arrow
    case blitz
    case master
    case timedTournament

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .classic:         return "Classic"
        case .quick:           return "Quick"
        case .arrow:           return "Arrow"
        case .blitz:           return "Blitz"
        case .master:          return "Master"
        case .timedTournament: return "8-Min Arena"
        }
    }

    public var badgeLabel: String {
        switch self {
        case .timedTournament: return "8-MIN"
        default: return rawValue.uppercased()
        }
    }

    public var subtitle: String {
        switch self {
        case .classic:         return "All 4 tokens in Base • Get 4 to Crown"
        case .quick:           return "1 token starts out • First 1 to Crown wins"
        case .arrow:           return "Cross-arm +10 Arrow shortcuts + Bonus Roll"
        case .blitz:           return "Quick Arrow • Safe Pairs • 1 Crown Wins • 2x"
        case .master:          return "Joint Token Pairs • Capture Gate • High Skill"
        case .timedTournament: return "8-Minute Clock • Most Crowns & Kills Win"
        }
    }

    public var pawnsRequiredToWin: Int {
        switch self {
        case .classic, .arrow, .master, .timedTournament: return 4
        case .quick, .blitz: return 1
        }
    }

    public var defaultCaptureGateEnabled: Bool {
        switch self {
        case .quick, .blitz, .master: return true
        case .classic, .arrow, .timedTournament: return false
        }
    }

    public var usesArrowShortcuts: Bool {
        self == .arrow || self == .blitz
    }

    public var startsWithOneTokenOut: Bool {
        self == .quick || self == .blitz
    }

    public var stakeMultiplier: Double {
        switch self {
        case .arrow: return 1.5
        case .blitz: return 2.0
        default:     return 1.0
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
    public var seconds: Int? { rawValue == 0 ? nil : rawValue }
    public var label: String { rawValue == 0 ? "Off" : "\(rawValue)s" }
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
        case .fast:   return "Fast"
        case .turbo:  return "Turbo"
        }
    }

    public var pawnHopSeconds: Double {
        switch self {
        case .normal: return 0.145
        case .fast:   return 0.105
        case .turbo:  return 0.075
        }
    }

    public var arrowGlideSeconds: Double {
        switch self {
        case .normal: return 0.24
        case .fast:   return 0.18
        case .turbo:  return 0.13
        }
    }

    public var captureZipStepSeconds: Double {
        switch self {
        case .normal: return 0.028
        case .fast:   return 0.020
        case .turbo:  return 0.014
        }
    }

    public var botThinkRange: ClosedRange<Double> {
        switch self {
        case .normal: return 0.48...0.85
        case .fast:   return 0.30...0.55
        case .turbo:  return 0.18...0.34
        }
    }
}

public enum SeatController: String, Codable, Sendable, Hashable {
    case human
    case bot
    case remoteHuman
}

public struct PlayerSeatConfig: Codable, Sendable, Hashable, Identifiable {
    public let seat: Seat
    public var name: String
    public var controller: SeatController
    public var avatarAsset: String?
    public var frameTheme: ProfileFrameTheme?

    public var id: Seat { seat }

    public init(
        seat: Seat,
        name: String? = nil,
        controller: SeatController,
        avatarAsset: String? = nil,
        frameTheme: ProfileFrameTheme? = nil
    ) {
        self.seat = seat
        self.name = name ?? seat.defaultName
        self.controller = controller
        self.avatarAsset = avatarAsset
        self.frameTheme = frameTheme
    }
}

public struct MatchConfig: Codable, Sendable, Equatable {
    public var playMode: PlayMode
    public var variant: RuleVariant
    public var quickCaptureGateEnabled: Bool
    public var masterBlockadeStyle: MasterBlockadeStyle
    public var continueForPodium: Bool
    public var turnTimer: TurnTimerOption
    public var undoEnabled: Bool
    public var betTier: BetTableTier
    public var timedDurationSeconds: Int?
    public var seats: [PlayerSeatConfig]
    public var onlineRoomCode: String?

    public init(
        playMode: PlayMode,
        variant: RuleVariant,
        quickCaptureGateEnabled: Bool? = nil,
        masterBlockadeStyle: MasterBlockadeStyle = .jointTokenAuthentic,
        continueForPodium: Bool = false,
        turnTimer: TurnTimerOption = .twenty,
        undoEnabled: Bool = true,
        betTier: BetTableTier = .trainee,
        timedDurationSeconds: Int? = nil,
        seats: [PlayerSeatConfig],
        onlineRoomCode: String? = nil
    ) {
        self.playMode = playMode
        self.variant = variant
        self.quickCaptureGateEnabled = quickCaptureGateEnabled ?? variant.defaultCaptureGateEnabled
        self.masterBlockadeStyle = masterBlockadeStyle
        self.continueForPodium = continueForPodium
        self.turnTimer = turnTimer
        self.undoEnabled = undoEnabled
        self.betTier = betTier
        self.timedDurationSeconds = timedDurationSeconds ?? (variant == .timedTournament ? 480 : nil)
        self.seats = seats.sorted { $0.seat.rawValue < $1.seat.rawValue }
        self.onlineRoomCode = onlineRoomCode
    }

    private enum CodingKeys: String, CodingKey {
        case playMode, variant, quickCaptureGateEnabled, masterBlockadeStyle, continueForPodium
        case turnTimer, undoEnabled, betTier, timedDurationSeconds, seats, onlineRoomCode
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let variant = try c.decode(RuleVariant.self, forKey: .variant)
        self.playMode = try c.decode(PlayMode.self, forKey: .playMode)
        self.variant = variant
        self.quickCaptureGateEnabled = try c.decodeIfPresent(Bool.self, forKey: .quickCaptureGateEnabled) ?? variant.defaultCaptureGateEnabled
        self.masterBlockadeStyle = try c.decodeIfPresent(MasterBlockadeStyle.self, forKey: .masterBlockadeStyle) ?? .jointTokenAuthentic
        self.continueForPodium = try c.decodeIfPresent(Bool.self, forKey: .continueForPodium) ?? false
        self.turnTimer = try c.decodeIfPresent(TurnTimerOption.self, forKey: .turnTimer) ?? .twenty
        self.undoEnabled = try c.decodeIfPresent(Bool.self, forKey: .undoEnabled) ?? true
        self.betTier = try c.decodeIfPresent(BetTableTier.self, forKey: .betTier) ?? .trainee
        self.timedDurationSeconds = try c.decodeIfPresent(Int.self, forKey: .timedDurationSeconds) ?? (variant == .timedTournament ? 480 : nil)
        self.seats = try c.decode([PlayerSeatConfig].self, forKey: .seats)
        self.onlineRoomCode = try c.decodeIfPresent(String.self, forKey: .onlineRoomCode)
    }

    public static func standard(
        playMode: PlayMode,
        variant: RuleVariant,
        playerCount: Int = 4,
        quickCaptureGateEnabled: Bool? = nil,
        masterBlockadeStyle: MasterBlockadeStyle = .jointTokenAuthentic,
        continueForPodium: Bool = false,
        turnTimer: TurnTimerOption = .twenty,
        undoEnabled: Bool = true,
        betTier: BetTableTier = .trainee,
        customNames: [Seat: String] = [:],
        onlineRoomCode: String? = nil
    ) -> MatchConfig {
        let clampedCount = playMode == .teamUp2v2 ? 4 : max(2, min(4, playerCount))
        let activeSeats: [Seat]
        switch clampedCount {
        case 2: activeSeats = [.red, .yellow]
        case 3: activeSeats = [.red, .green, .yellow]
        default: activeSeats = [.red, .green, .yellow, .blue]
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
            case .onlineQuickMatch, .onlinePrivateRoom, .onlineClubTwist:
                controller = (idx == 0) ? .human : .remoteHuman
            }
            let fallbackName: String
            switch controller {
            case .bot: fallbackName = "\(seat.defaultName) Bot"
            case .remoteHuman: fallbackName = "\(seat.defaultName) Rival"
            case .human: fallbackName = seat.defaultName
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
            masterBlockadeStyle: masterBlockadeStyle,
            continueForPodium: continueForPodium,
            turnTimer: turnTimer,
            undoEnabled: undoEnabled,
            betTier: betTier,
            seats: seatConfigs,
            onlineRoomCode: onlineRoomCode
        )
    }

    public var activeSeats: [Seat] { seats.map(\.seat) }

    public var enforcesCaptureGate: Bool {
        switch variant {
        case .master:
            return true
        case .quick, .blitz:
            return quickCaptureGateEnabled
        case .classic, .arrow, .timedTournament:
            return false
        }
    }

    public var usesAuthenticJointTokens: Bool {
        variant == .master && masterBlockadeStyle == .jointTokenAuthentic
    }

    public func seatConfig(for seat: Seat) -> PlayerSeatConfig? {
        seats.first { $0.seat == seat }
    }
}
