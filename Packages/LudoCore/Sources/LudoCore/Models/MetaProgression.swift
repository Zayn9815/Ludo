import Foundation

// MARK: - 7-Tier Chest System (`Trainee -> Titan`, 4 Slots)

public enum ChestTier: String, Codable, Sendable, CaseIterable, Identifiable {
    case trainee
    case bronze
    case silver
    case gold
    case diamond
    case crystal
    case titan

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .trainee: return "Trainee Chest"
        case .bronze:  return "Bronze Chest"
        case .silver:  return "Silver Chest"
        case .gold:    return "Gold Chest"
        case .diamond: return "Diamond Chest"
        case .crystal: return "Crystal Chest"
        case .titan:   return "Titan Chest"
        }
    }

    /// Standard unlock timer in seconds (Trainee FTUE first chest overrides to 10 s).
    public var unlockDurationSeconds: Int {
        switch self {
        case .trainee: return 3_600      // 1h (10s in FTUE)
        case .bronze:  return 7_200      // 2h
        case .silver:  return 10_800     // 3h
        case .gold:    return 18_000     // 5h
        case .diamond: return 28_800     // 8h
        case .crystal: return 28_800     // 8h
        case .titan:   return 28_800     // 8h
        }
    }

    public var assetName: String {
        switch self {
        case .trainee, .bronze: return "arcade_chest_wooden"
        case .silver:           return "arcade_chest_silver"
        case .gold:             return "arcade_chest_gold"
        case .diamond:          return "arcade_chest_diamond"
        case .crystal, .titan:  return "arcade_chest_titan"
        }
    }

    public var rewardCoinsRange: ClosedRange<Int> {
        switch self {
        case .trainee: return 400...900
        case .bronze:  return 1_000...2_200
        case .silver:  return 2_500...5_000
        case .gold:    return 6_000...12_000
        case .diamond: return 15_000...30_000
        case .crystal: return 25_000...50_000
        case .titan:   return 60_000...120_000
        }
    }

    public var rewardGemsRange: ClosedRange<Int> {
        switch self {
        case .trainee: return 5...12
        case .bronze:  return 12...25
        case .silver:  return 25...45
        case .gold:    return 50...95
        case .diamond: return 100...180
        case .crystal: return 140...250
        case .titan:   return 260...500
        }
    }

    public var shardCount: Int {
        switch self {
        case .trainee: return 1
        case .bronze:  return 2
        case .silver:  return 3
        case .gold:    return 5
        case .diamond: return 8
        case .crystal: return 10
        case .titan:   return 15
        }
    }
}

public struct ChestSlotItem: Codable, Sendable, Identifiable, Equatable {
    public let id: UUID
    public let tier: ChestTier
    public var unlockStartedAt: Date?
    public var customDurationSeconds: Int?

    public init(
        id: UUID = UUID(),
        tier: ChestTier,
        unlockStartedAt: Date? = nil,
        customDurationSeconds: Int? = nil
    ) {
        self.id = id
        self.tier = tier
        self.unlockStartedAt = unlockStartedAt.map { Date(timeIntervalSince1970: floor($0.timeIntervalSince1970)) }
        self.customDurationSeconds = customDurationSeconds
    }

    public var totalDurationSeconds: Int {
        customDurationSeconds ?? tier.unlockDurationSeconds
    }

    public func remainingSeconds(at now: Date = Date()) -> Int {
        guard let started = unlockStartedAt else { return totalDurationSeconds }
        let elapsed = Int(now.timeIntervalSince(started))
        return max(0, totalDurationSeconds - elapsed)
    }

    public func isReadyToOpen(at now: Date = Date()) -> Bool {
        unlockStartedAt != nil && remainingSeconds(at: now) == 0
    }
}

public struct ChestOpenReward: Codable, Sendable, Equatable {
    public let tier: ChestTier
    public let coins: Int
    public let gems: Int
    public let fusionShards: Int
    public let normalUndos: Int
    public let specialUndos: Int
    public let bonusCosmeticName: String?

    public init(
        tier: ChestTier,
        coins: Int,
        gems: Int,
        fusionShards: Int,
        normalUndos: Int,
        specialUndos: Int,
        bonusCosmeticName: String? = nil
    ) {
        self.tier = tier
        self.coins = coins
        self.gems = gems
        self.fusionShards = fusionShards
        self.normalUndos = normalUndos
        self.specialUndos = specialUndos
        self.bonusCosmeticName = bonusCosmeticName
    }
}

// MARK: - Weekly Leagues & Trophy Road

public enum RoyalLeague: String, Codable, Sendable, CaseIterable, Identifiable {
    case trainee
    case bronze
    case silver
    case gold
    case diamond
    case titan
    case legend

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .trainee: return "Trainee"
        case .bronze:  return "Bronze"
        case .silver:  return "Silver"
        case .gold:    return "Gold"
        case .diamond: return "Diamond"
        case .titan:   return "Titan"
        case .legend:  return "Legend"
        }
    }

    public var minTrophies: Int {
        switch self {
        case .trainee: return 0
        case .bronze:  return 200
        case .silver:  return 600
        case .gold:    return 1_200
        case .diamond: return 2_200
        case .titan:   return 3_600
        case .legend:  return 5_500
        }
    }

    public static func league(for trophies: Int) -> RoyalLeague {
        for tier in RoyalLeague.allCases.reversed() {
            if trophies >= tier.minTrophies { return tier }
        }
        return .trainee
    }
}

// MARK: - Tabletop Bet Cards (`1x` Classic, `1.5x` Arrow, `2x` Blitz)

public enum BetTableTier: String, Codable, Sendable, CaseIterable, Identifiable {
    case trainee
    case bronze
    case silver
    case gold
    case diamond
    case crystal
    case titan

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .trainee: return "ROYAL COURTYARD"
        case .bronze:  return "BRONZE PALACE"
        case .silver:  return "SILVER PAVILION"
        case .gold:    return "GOLD IMPERIAL"
        case .diamond: return "DIAMOND CITADEL"
        case .crystal: return "CRYSTAL SANCTUM"
        case .titan:   return "TITAN THRONE"
        }
    }

    public var baseEntryCoins: Int {
        switch self {
        case .trainee: return 500
        case .bronze:  return 2_500
        case .silver:  return 10_000
        case .gold:    return 50_000
        case .diamond: return 250_000
        case .crystal: return 1_000_000
        case .titan:   return 5_000_000
        }
    }

    public var chestDropTier: ChestTier {
        switch self {
        case .trainee: return .trainee
        case .bronze:  return .bronze
        case .silver:  return .silver
        case .gold:    return .gold
        case .diamond: return .diamond
        case .crystal: return .crystal
        case .titan:   return .titan
        }
    }

    public func entryCoins(for variant: RuleVariant) -> Int {
        Int(round(Double(baseEntryCoins) * variant.stakeMultiplier))
    }

    public func prizePoolCoins(for variant: RuleVariant, playerCount: Int) -> Int {
        entryCoins(for: variant) * max(2, playerCount)
    }
}

// MARK: - Achievements & Daily Rewards

public struct AchievementDefinition: Sendable, Identifiable, Equatable {
    public let id: String
    public let title: String
    public let detail: String
    public let targetCount: Int
    public let gemReward: Int
    public let coinReward: Int
    public let systemSymbol: String

    public static let all: [AchievementDefinition] = [
        AchievementDefinition(id: "ach_first_win", title: "First Crown", detail: "Win your very first Ludo match", targetCount: 1, gemReward: 25, coinReward: 1_500, systemSymbol: "crown.fill"),
        AchievementDefinition(id: "ach_ten_wins", title: "Royal Striker", detail: "Win 10 matches across any mode", targetCount: 10, gemReward: 80, coinReward: 10_000, systemSymbol: "trophy.fill"),
        AchievementDefinition(id: "ach_captures_25", title: "Ruthless Snipe", detail: "Capture 25 enemy tokens", targetCount: 25, gemReward: 60, coinReward: 7_500, systemSymbol: "scope"),
        AchievementDefinition(id: "ach_crowns_20", title: "Home Monarch", detail: "Bring 20 tokens safely to Home Crown", targetCount: 20, gemReward: 50, coinReward: 6_000, systemSymbol: "star.circle.fill"),
        AchievementDefinition(id: "ach_streak_5", title: "Unstoppable", detail: "Reach a 5-match win streak", targetCount: 5, gemReward: 120, coinReward: 20_000, systemSymbol: "flame.fill"),
        AchievementDefinition(id: "ach_fusion_1", title: "Master Alchemist", detail: "Craft a Fusion cosmetic in the Vault", targetCount: 1, gemReward: 100, coinReward: 15_000, systemSymbol: "sparkles")
    ]
}

public struct DailyRewardDay: Sendable, Identifiable, Equatable {
    public let day: Int
    public let coins: Int
    public let gems: Int
    public let bonusLabel: String?
    public var id: Int { day }

    public static let sevenDayTrack: [DailyRewardDay] = [
        DailyRewardDay(day: 1, coins: 1_500, gems: 15, bonusLabel: nil),
        DailyRewardDay(day: 2, coins: 3_000, gems: 25, bonusLabel: "2x Undo"),
        DailyRewardDay(day: 3, coins: 5_000, gems: 40, bonusLabel: "Silver Chest"),
        DailyRewardDay(day: 4, coins: 8_000, gems: 60, bonusLabel: "2x High Undo"),
        DailyRewardDay(day: 5, coins: 12_000, gems: 80, bonusLabel: "Gold Chest"),
        DailyRewardDay(day: 6, coins: 20_000, gems: 120, bonusLabel: "5 Shards"),
        DailyRewardDay(day: 7, coins: 50_000, gems: 300, bonusLabel: "TITAN CHEST")
    ]
}

// MARK: - 21 Quick-Chat Taunts + 8 Animated Super Reactions (2.5 s)

public struct QuickChatTaunt: Codable, Sendable, Identifiable, Hashable {
    public let id: Int
    public let text: String
    public let category: String

    public static let all21: [QuickChatTaunt] = [
        QuickChatTaunt(id: 1,  text: "Hi everyone!", category: "Greeting"),
        QuickChatTaunt(id: 2,  text: "Good luck!", category: "Greeting"),
        QuickChatTaunt(id: 3,  text: "Play fast please!", category: "Pace"),
        QuickChatTaunt(id: 4,  text: "Nice move!", category: "Praise"),
        QuickChatTaunt(id: 5,  text: "Unlucky roll!", category: "Banter"),
        QuickChatTaunt(id: 6,  text: "Oops! Sorry!", category: "Banter"),
        QuickChatTaunt(id: 7,  text: "Gotcha!", category: "Capture"),
        QuickChatTaunt(id: 8,  text: "Don't kill me!", category: "Capture"),
        QuickChatTaunt(id: 9,  text: "You're next!", category: "Capture"),
        QuickChatTaunt(id: 10, text: "Need a 6!", category: "Dice"),
        QuickChatTaunt(id: 11, text: "What a 6!!", category: "Dice"),
        QuickChatTaunt(id: 12, text: "Close call!", category: "Banter"),
        QuickChatTaunt(id: 13, text: "Safe star!", category: "Defense"),
        QuickChatTaunt(id: 14, text: "Watch my blockade!", category: "Master"),
        QuickChatTaunt(id: 15, text: "Arrow Express!", category: "Arrow"),
        QuickChatTaunt(id: 16, text: "Great teamwork!", category: "Team"),
        QuickChatTaunt(id: 17, text: "Share the dice!", category: "Team"),
        QuickChatTaunt(id: 18, text: "Duo Dash!!", category: "Team"),
        QuickChatTaunt(id: 19, text: "Well played!", category: "Ending"),
        QuickChatTaunt(id: 20, text: "Rematch?", category: "Ending"),
        QuickChatTaunt(id: 21, text: "Crown is mine!", category: "Victory")
    ]
}

public enum SuperReaction: String, Codable, Sendable, CaseIterable, Identifiable {
    case coolShades
    case laughTears
    case heartEyes
    case fieryRage
    case shockedGasp
    case cryRiver
    case goldenFist
    case royalCrownFlex

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .coolShades:     return "Boss Move"
        case .laughTears:     return "LOL!"
        case .heartEyes:      return "Love It"
        case .fieryRage:      return "No Way!"
        case .shockedGasp:    return "Whoa!"
        case .cryRiver:       return "Oh No!"
        case .goldenFist:     return "Boom!"
        case .royalCrownFlex: return "King!"
        }
    }

    public var glyph: String {
        switch self {
        case .coolShades:     return "😎"
        case .laughTears:     return "😂"
        case .heartEyes:      return "😍"
        case .fieryRage:      return "😡"
        case .shockedGasp:    return "😱"
        case .cryRiver:       return "😭"
        case .goldenFist:     return "👊"
        case .royalCrownFlex: return "👑"
        }
    }
}

/// Unified in-match social reaction payload (Quick-Chat Taunt, Classic Emote, or 2.5s Super Reaction).
public struct ActiveSeatReaction: Codable, Sendable, Equatable {
    public let id: UUID
    public let text: String
    public let symbolName: String?
    public let superReaction: SuperReaction?
    public let durationSeconds: Double

    public init(
        id: UUID = UUID(),
        text: String,
        symbolName: String? = nil,
        superReaction: SuperReaction? = nil,
        durationSeconds: Double = 2.5
    ) {
        self.id = id
        self.text = text
        self.symbolName = symbolName
        self.superReaction = superReaction
        self.durationSeconds = durationSeconds
    }
}
