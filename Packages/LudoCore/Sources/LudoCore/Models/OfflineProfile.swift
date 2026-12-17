import Foundation

/// Eight crisp vector/SF-Symbol Royal Avatar emblems selectable in the offline Player Profile.
public enum RoyalAvatarEmblem: String, Codable, Sendable, CaseIterable, Identifiable {
    case imperialCrown
    case goldenLion
    case falconCrest
    case knightShield
    case royalDiamond
    case sunburstStar
    case crossedSabers
    case kingScepter

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .imperialCrown: return "Imperial Crown"
        case .goldenLion: return "Heraldic Shield"
        case .falconCrest: return "Royal Eagle"
        case .knightShield: return "Knight Crest"
        case .royalDiamond: return "Crown Jewel"
        case .sunburstStar: return "Sunburst Star"
        case .crossedSabers: return "Champion Bolt"
        case .kingScepter: return "Grand Trophy"
        }
    }

    public var systemSymbolName: String {
        switch self {
        case .imperialCrown: return "crown.fill"
        case .goldenLion: return "shield.checkered"
        case .falconCrest: return "bird.fill"
        case .knightShield: return "shield.lefthalf.filled"
        case .royalDiamond: return "diamond.fill"
        case .sunburstStar: return "star.circle.fill"
        case .crossedSabers: return "bolt.shield.fill"
        case .kingScepter: return "trophy.fill"
        }
    }
}

/// Six custom vector/SF-Symbol tabletop quick-emote reactions (zero raw Unicode emojis in UI chrome).
public enum TabletopEmote: String, Codable, Sendable, CaseIterable, Identifiable {
    case niceMove
    case crownFlex
    case shieldUp
    case snipeAlert
    case closeCall
    case goodGame

    public var id: String { rawValue }

    public var shortText: String {
        switch self {
        case .niceMove: return "Nice Roll!"
        case .crownFlex: return "Royal Play!"
        case .shieldUp: return "Safe!"
        case .snipeAlert: return "Gotcha!"
        case .closeCall: return "Close One!"
        case .goodGame: return "Well Played!"
        }
    }

    public var systemSymbolName: String {
        switch self {
        case .niceMove: return "hand.thumbsup.fill"
        case .crownFlex: return "crown.fill"
        case .shieldUp: return "shield.fill"
        case .snipeAlert: return "scope"
        case .closeCall: return "wind"
        case .goodGame: return "trophy.fill"
        }
    }
}

public struct OfflineLifetimeStats: Codable, Sendable, Equatable {
    public var matchesPlayed: Int
    public var totalWins: Int
    public var winsByVariant: [String: Int]
    public var currentWinStreak: Int
    public var bestWinStreak: Int
    public var totalCaptures: Int
    public var totalCrowns: Int

    public init(
        matchesPlayed: Int = 0,
        totalWins: Int = 0,
        winsByVariant: [String: Int] = [:],
        currentWinStreak: Int = 0,
        bestWinStreak: Int = 0,
        totalCaptures: Int = 0,
        totalCrowns: Int = 0
    ) {
        self.matchesPlayed = matchesPlayed
        self.totalWins = totalWins
        self.winsByVariant = winsByVariant
        self.currentWinStreak = currentWinStreak
        self.bestWinStreak = bestWinStreak
        self.totalCaptures = totalCaptures
        self.totalCrowns = totalCrowns
    }

    public func wins(for variant: RuleVariant) -> Int {
        winsByVariant[variant.rawValue] ?? 0
    }

    public var winRatePercent: Int {
        guard matchesPlayed > 0 else { return 0 }
        return Int(round((Double(totalWins) / Double(matchesPlayed)) * 100.0))
    }
}

public struct MatchRewardBreakdown: Codable, Sendable, Equatable {
    public let didWin: Bool
    public let placement: Int
    public let capturesCount: Int
    public let crownsCount: Int
    public let xpEarned: Int
    public let coinsEarned: Int
    public let gemsEarned: Int
    public let previousLevel: Int
    public let newLevel: Int

    public var didLevelUp: Bool { newLevel > previousLevel }

    public init(
        didWin: Bool,
        placement: Int,
        capturesCount: Int,
        crownsCount: Int,
        xpEarned: Int,
        coinsEarned: Int,
        gemsEarned: Int,
        previousLevel: Int,
        newLevel: Int
    ) {
        self.didWin = didWin
        self.placement = placement
        self.capturesCount = capturesCount
        self.crownsCount = crownsCount
        self.xpEarned = xpEarned
        self.coinsEarned = coinsEarned
        self.gemsEarned = gemsEarned
        self.previousLevel = previousLevel
        self.newLevel = newLevel
    }
}

/// Offline player profile with deterministic XP/Level curve, Coins & Gems economy, and Lifetime Stats.
public struct OfflinePlayerProfile: Codable, Sendable, Equatable {
    public var displayName: String
    public var avatar: RoyalAvatarEmblem
    public var xp: Int
    public var coins: Int
    public var gems: Int
    public var stats: OfflineLifetimeStats

    public init(
        displayName: String = "Player 1",
        avatar: RoyalAvatarEmblem = .imperialCrown,
        xp: Int = 0,
        coins: Int = 2_500,
        gems: Int = 50,
        stats: OfflineLifetimeStats = OfflineLifetimeStats()
    ) {
        self.displayName = displayName
        self.avatar = avatar
        self.xp = max(0, xp)
        self.coins = max(0, coins)
        self.gems = max(0, gems)
        self.stats = stats
    }

    /// XP required to advance from `level` to `level + 1` (`200, 260, 320, ...`).
    public static func xpRequiredForNextLevel(from level: Int) -> Int {
        200 + max(0, level - 1) * 60
    }

    public var level: Int {
        var remaining = max(0, xp)
        var lvl = 1
        while remaining >= Self.xpRequiredForNextLevel(from: lvl) {
            remaining -= Self.xpRequiredForNextLevel(from: lvl)
            lvl += 1
        }
        return lvl
    }

    public var xpIntoCurrentLevel: Int {
        var remaining = max(0, xp)
        var lvl = 1
        while remaining >= Self.xpRequiredForNextLevel(from: lvl) {
            remaining -= Self.xpRequiredForNextLevel(from: lvl)
            lvl += 1
        }
        return remaining
    }

    public var xpSpanForCurrentLevel: Int {
        Self.xpRequiredForNextLevel(from: level)
    }

    public var levelProgressFraction: Double {
        let span = Double(max(1, xpSpanForCurrentLevel))
        return min(1.0, max(0.0, Double(xpIntoCurrentLevel) / span))
    }

    /// Computes and applies offline rewards and lifetime statistics for `profileSeat` at the end of a finished match.
    @discardableResult
    public mutating func recordCompletedMatch(state: MatchState, profileSeat: Seat) -> MatchRewardBreakdown {
        let oldLevel = level
        let ranking = state.podiumRanking
        let placement = (ranking.firstIndex(of: profileSeat) ?? (ranking.count - 1)) + 1

        let didWin: Bool
        switch state.winner {
        case .seat(let winningSeat):
            didWin = (winningSeat == profileSeat)
        case .team(let winningTeam):
            didWin = (state.config.playMode == .teamUp2v2 && profileSeat.teamIndex == winningTeam)
        case .none:
            didWin = (placement == 1)
        }

        let captures = state.capturesBySeat[profileSeat] ?? 0
        let crowns = state.finishedCount(for: profileSeat)

        let placementXP: Int
        let placementCoins: Int
        switch placement {
        case 1:
            placementXP = 120
            placementCoins = 500
        case 2:
            placementXP = 70
            placementCoins = 240
        case 3:
            placementXP = 45
            placementCoins = 120
        default:
            placementXP = 30
            placementCoins = 75
        }

        let xpGain = placementXP + captures * 18 + crowns * 22
        let coinGain = placementCoins + captures * 45 + crowns * 60
        let gemGain = (didWin ? 8 : 2) + (captures >= 2 ? 2 : 0)

        xp += xpGain
        coins += coinGain
        gems += gemGain

        stats.matchesPlayed += 1
        stats.totalCaptures += captures
        stats.totalCrowns += crowns
        if didWin {
            stats.totalWins += 1
            stats.winsByVariant[state.config.variant.rawValue, default: 0] += 1
            stats.currentWinStreak += 1
            stats.bestWinStreak = max(stats.bestWinStreak, stats.currentWinStreak)
        } else {
            stats.currentWinStreak = 0
        }

        let updatedLevel = level
        if updatedLevel > oldLevel {
            gems += (updatedLevel - oldLevel) * 10
        }

        return MatchRewardBreakdown(
            didWin: didWin,
            placement: placement,
            capturesCount: captures,
            crownsCount: crowns,
            xpEarned: xpGain,
            coinsEarned: coinGain,
            gemsEarned: gemGain + max(0, updatedLevel - oldLevel) * 10,
            previousLevel: oldLevel,
            newLevel: updatedLevel
        )
    }
}
