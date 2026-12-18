import Foundation

/// Eight crisp Royal Avatar emblems selectable in the Player Profile (paired with our hero Lion King portrait).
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
        case .imperialCrown: return "Lion King"
        case .goldenLion:    return "Heraldic Shield"
        case .falconCrest:   return "Royal Eagle"
        case .knightShield:  return "Knight Crest"
        case .royalDiamond:  return "Crown Jewel"
        case .sunburstStar:  return "Sunburst Star"
        case .crossedSabers: return "Champion Bolt"
        case .kingScepter:   return "Grand Trophy"
        }
    }

    public var systemSymbolName: String {
        switch self {
        case .imperialCrown: return "crown.fill"
        case .goldenLion:    return "shield.checkered"
        case .falconCrest:   return "bird.fill"
        case .knightShield:  return "shield.lefthalf.filled"
        case .royalDiamond:  return "diamond.fill"
        case .sunburstStar:  return "star.circle.fill"
        case .crossedSabers: return "bolt.shield.fill"
        case .kingScepter:   return "trophy.fill"
        }
    }

    public var paintedAssetName: String? {
        switch self {
        case .imperialCrown, .goldenLion: return "arcade_avatar_lion"
        default: return nil
        }
    }
}

/// Core 6 quick-emote badges (preserved for bot reactions alongside the 21 Quick-Chat Taunts & 8 Super Reactions).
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
        case .niceMove:   return "Nice Roll!"
        case .crownFlex:  return "Royal Play!"
        case .shieldUp:   return "Safe!"
        case .snipeAlert: return "Gotcha!"
        case .closeCall:  return "Close One!"
        case .goodGame:   return "Well Played!"
        }
    }

    public var systemSymbolName: String {
        switch self {
        case .niceMove:   return "hand.thumbsup.fill"
        case .crownFlex:  return "crown.fill"
        case .shieldUp:   return "shield.fill"
        case .snipeAlert: return "scope"
        case .closeCall:  return "wind"
        case .goodGame:   return "trophy.fill"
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
    public var fusionsCrafted: Int

    public init(
        matchesPlayed: Int = 0,
        totalWins: Int = 0,
        winsByVariant: [String: Int] = [:],
        currentWinStreak: Int = 0,
        bestWinStreak: Int = 0,
        totalCaptures: Int = 0,
        totalCrowns: Int = 0,
        fusionsCrafted: Int = 0
    ) {
        self.matchesPlayed = matchesPlayed
        self.totalWins = totalWins
        self.winsByVariant = winsByVariant
        self.currentWinStreak = currentWinStreak
        self.bestWinStreak = bestWinStreak
        self.totalCaptures = totalCaptures
        self.totalCrowns = totalCrowns
        self.fusionsCrafted = fusionsCrafted
    }

    private enum CodingKeys: String, CodingKey {
        case matchesPlayed, totalWins, winsByVariant, currentWinStreak, bestWinStreak, totalCaptures, totalCrowns, fusionsCrafted
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.matchesPlayed = try c.decodeIfPresent(Int.self, forKey: .matchesPlayed) ?? 0
        self.totalWins = try c.decodeIfPresent(Int.self, forKey: .totalWins) ?? 0
        self.winsByVariant = try c.decodeIfPresent([String: Int].self, forKey: .winsByVariant) ?? [:]
        self.currentWinStreak = try c.decodeIfPresent(Int.self, forKey: .currentWinStreak) ?? 0
        self.bestWinStreak = try c.decodeIfPresent(Int.self, forKey: .bestWinStreak) ?? 0
        self.totalCaptures = try c.decodeIfPresent(Int.self, forKey: .totalCaptures) ?? 0
        self.totalCrowns = try c.decodeIfPresent(Int.self, forKey: .totalCrowns) ?? 0
        self.fusionsCrafted = try c.decodeIfPresent(Int.self, forKey: .fusionsCrafted) ?? 0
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
    public let trophiesDelta: Int
    public let awardedChestTier: ChestTier?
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
        trophiesDelta: Int = 0,
        awardedChestTier: ChestTier? = nil,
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
        self.trophiesDelta = trophiesDelta
        self.awardedChestTier = awardedChestTier
        self.previousLevel = previousLevel
        self.newLevel = newLevel
    }
}

/// Complete Player Profile storing economy, 4-slot chests, daily rewards, trophy leagues,
/// Season Pass, VIP passes, Undo card inventory, achievements, fusion shards, and FTUE status.
public struct OfflinePlayerProfile: Codable, Sendable, Equatable {
    public var displayName: String
    public var avatar: RoyalAvatarEmblem
    public var xp: Int
    public var coins: Int
    public var gems: Int
    public var trophies: Int
    public var fusionShards: Int
    public var stats: OfflineLifetimeStats

    // Chests (4 slots)
    public var chestSlots: [ChestSlotItem]
    // Undo inventory
    public var normalUndoCards: Int
    public var highUndoCards: Int
    public var lowUndoCards: Int
    // Daily rewards & mini-games
    public var dailyStreakDay: Int
    public var totalDailyClaims: Int
    public var lastDailyClaimDate: Date?
    public var lastLuckySpinDate: Date?
    public var lastMagicPickDate: Date?
    // Passes, Cosmetics & Achievements
    public var ownedPassIds: Set<String>
    public var ownedCosmeticIds: Set<String>
    public var claimedAchievementIds: Set<String>
    public var seasonPassPoints: Int
    public var claimedFreeSeasonTiers: Set<Int>
    public var claimedPremiumSeasonTiers: Set<Int>
    public var hasCompletedFTUE: Bool

    public static let starterChests: [ChestSlotItem] = [
        ChestSlotItem(tier: .trainee, unlockStartedAt: Date(), customDurationSeconds: 10),
        ChestSlotItem(tier: .gold, unlockStartedAt: nil)
    ]

    public init(
        displayName: String = "Royal Player",
        avatar: RoyalAvatarEmblem = .imperialCrown,
        xp: Int = 0,
        coins: Int = 25_000,
        gems: Int = 250,
        trophies: Int = 120,
        fusionShards: Int = 6,
        stats: OfflineLifetimeStats = OfflineLifetimeStats(),
        chestSlots: [ChestSlotItem] = OfflinePlayerProfile.starterChests,
        normalUndoCards: Int = 10,
        highUndoCards: Int = 5,
        lowUndoCards: Int = 5,
        dailyStreakDay: Int = 0,
        totalDailyClaims: Int = 0,
        lastDailyClaimDate: Date? = nil,
        lastLuckySpinDate: Date? = nil,
        lastMagicPickDate: Date? = nil,
        ownedPassIds: Set<String> = [],
        ownedCosmeticIds: Set<String> = [],
        claimedAchievementIds: Set<String> = [],
        seasonPassPoints: Int = 120,
        claimedFreeSeasonTiers: Set<Int> = [],
        claimedPremiumSeasonTiers: Set<Int> = [],
        hasCompletedFTUE: Bool = false
    ) {
        self.displayName = displayName
        self.avatar = avatar
        self.xp = max(0, xp)
        self.coins = max(0, coins)
        self.gems = max(0, gems)
        self.trophies = max(0, trophies)
        self.fusionShards = max(0, fusionShards)
        self.stats = stats
        self.chestSlots = chestSlots
        self.normalUndoCards = max(0, normalUndoCards)
        self.highUndoCards = max(0, highUndoCards)
        self.lowUndoCards = max(0, lowUndoCards)
        self.dailyStreakDay = max(0, dailyStreakDay)
        self.totalDailyClaims = max(0, totalDailyClaims)
        self.lastDailyClaimDate = lastDailyClaimDate
        self.lastLuckySpinDate = lastLuckySpinDate
        self.lastMagicPickDate = lastMagicPickDate
        self.ownedPassIds = ownedPassIds
        self.ownedCosmeticIds = ownedCosmeticIds
        self.claimedAchievementIds = claimedAchievementIds
        self.seasonPassPoints = max(0, seasonPassPoints)
        self.claimedFreeSeasonTiers = claimedFreeSeasonTiers
        self.claimedPremiumSeasonTiers = claimedPremiumSeasonTiers
        self.hasCompletedFTUE = hasCompletedFTUE
    }

    private enum CodingKeys: String, CodingKey {
        case displayName, avatar, xp, coins, gems, trophies, fusionShards, stats
        case chestSlots, normalUndoCards, highUndoCards, lowUndoCards
        case dailyStreakDay, totalDailyClaims, lastDailyClaimDate, lastLuckySpinDate, lastMagicPickDate
        case ownedPassIds, ownedCosmeticIds, claimedAchievementIds
        case seasonPassPoints, claimedFreeSeasonTiers, claimedPremiumSeasonTiers, hasCompletedFTUE
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.displayName = try c.decodeIfPresent(String.self, forKey: .displayName) ?? "Royal Player"
        self.avatar = try c.decodeIfPresent(RoyalAvatarEmblem.self, forKey: .avatar) ?? .imperialCrown
        self.xp = try c.decodeIfPresent(Int.self, forKey: .xp) ?? 0
        self.coins = try c.decodeIfPresent(Int.self, forKey: .coins) ?? 25_000
        self.gems = try c.decodeIfPresent(Int.self, forKey: .gems) ?? 250
        self.trophies = try c.decodeIfPresent(Int.self, forKey: .trophies) ?? 120
        self.fusionShards = try c.decodeIfPresent(Int.self, forKey: .fusionShards) ?? 6
        self.stats = try c.decodeIfPresent(OfflineLifetimeStats.self, forKey: .stats) ?? OfflineLifetimeStats()
        self.chestSlots = try c.decodeIfPresent([ChestSlotItem].self, forKey: .chestSlots) ?? Self.starterChests
        self.normalUndoCards = try c.decodeIfPresent(Int.self, forKey: .normalUndoCards) ?? 10
        self.highUndoCards = try c.decodeIfPresent(Int.self, forKey: .highUndoCards) ?? 5
        self.lowUndoCards = try c.decodeIfPresent(Int.self, forKey: .lowUndoCards) ?? 5
        self.dailyStreakDay = try c.decodeIfPresent(Int.self, forKey: .dailyStreakDay) ?? 0
        self.totalDailyClaims = try c.decodeIfPresent(Int.self, forKey: .totalDailyClaims) ?? 0
        self.lastDailyClaimDate = try c.decodeIfPresent(Date.self, forKey: .lastDailyClaimDate)
        self.lastLuckySpinDate = try c.decodeIfPresent(Date.self, forKey: .lastLuckySpinDate)
        self.lastMagicPickDate = try c.decodeIfPresent(Date.self, forKey: .lastMagicPickDate)
        self.ownedPassIds = try c.decodeIfPresent(Set<String>.self, forKey: .ownedPassIds) ?? []
        self.ownedCosmeticIds = try c.decodeIfPresent(Set<String>.self, forKey: .ownedCosmeticIds) ?? []
        self.claimedAchievementIds = try c.decodeIfPresent(Set<String>.self, forKey: .claimedAchievementIds) ?? []
        self.seasonPassPoints = try c.decodeIfPresent(Int.self, forKey: .seasonPassPoints) ?? 120
        self.claimedFreeSeasonTiers = try c.decodeIfPresent(Set<Int>.self, forKey: .claimedFreeSeasonTiers) ?? []
        self.claimedPremiumSeasonTiers = try c.decodeIfPresent(Set<Int>.self, forKey: .claimedPremiumSeasonTiers) ?? []
        self.hasCompletedFTUE = try c.decodeIfPresent(Bool.self, forKey: .hasCompletedFTUE) ?? false
    }

    public var league: RoyalLeague { RoyalLeague.league(for: trophies) }
    public var hasVIPKing: Bool { ownedPassIds.contains("vip_king") }
    public var hasVIPKnight: Bool { ownedPassIds.contains("vip_knight") || hasVIPKing }
    public var hasSeasonPassElite: Bool { ownedPassIds.contains("season_1_elite") }
    public var seasonPassTier: Int { min(30, max(1, 1 + seasonPassPoints / 100)) }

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

    public var xpSpanForCurrentLevel: Int { Self.xpRequiredForNextLevel(from: level) }

    public var levelProgressFraction: Double {
        let span = Double(max(1, xpSpanForCurrentLevel))
        return min(1.0, max(0.0, Double(xpIntoCurrentLevel) / span))
    }

    public func achievementProgress(for def: AchievementDefinition) -> Int {
        switch def.id {
        case "ach_first_win", "ach_ten_wins": return stats.totalWins
        case "ach_captures_25":               return stats.totalCaptures
        case "ach_crowns_20":                 return stats.totalCrowns
        case "ach_streak_5":                  return stats.bestWinStreak
        case "ach_fusion_1":                  return stats.fusionsCrafted
        default:                              return 0
        }
    }

    public func canClaimDailyReward(now: Date = Date()) -> Bool {
        guard let last = lastDailyClaimDate else { return true }
        return !Calendar.current.isDate(last, inSameDayAs: now)
    }

    @discardableResult
    public mutating func claimDailyReward(now: Date = Date()) -> DailyRewardDay? {
        guard canClaimDailyReward(now: now) else { return nil }
        let nextDay = (dailyStreakDay % 7) + 1
        guard let reward = DailyRewardDay.sevenDayTrack.first(where: { $0.day == nextDay }) else { return nil }
        dailyStreakDay = nextDay
        totalDailyClaims += 1
        lastDailyClaimDate = Date(timeIntervalSince1970: floor(now.timeIntervalSince1970))
        coins += reward.coins
        gems += reward.gems
        switch nextDay {
        case 2: normalUndoCards += 2
        case 3: enqueueChest(tier: .silver)
        case 4: highUndoCards += 2
        case 5: enqueueChest(tier: .gold)
        case 6: fusionShards += 5
        case 7: enqueueChest(tier: .titan)
        default: break
        }
        return reward
    }

    public mutating func enqueueChest(tier: ChestTier) {
        guard chestSlots.count < 4 else { return }
        chestSlots.append(ChestSlotItem(tier: tier, unlockStartedAt: nil))
    }

    public mutating func startUnlockingChest(id: UUID, now: Date = Date()) {
        guard let idx = chestSlots.firstIndex(where: { $0.id == id }) else { return }
        if chestSlots[idx].unlockStartedAt == nil {
            chestSlots[idx].unlockStartedAt = Date(timeIntervalSince1970: floor(now.timeIntervalSince1970))
        }
    }

    @discardableResult
    public mutating func openChest(id: UUID, forceInstant: Bool = false, now: Date = Date()) -> ChestOpenReward? {
        guard let idx = chestSlots.firstIndex(where: { $0.id == id }) else { return nil }
        let slot = chestSlots[idx]
        guard forceInstant || slot.isReadyToOpen(at: now) else { return nil }

        chestSlots.remove(at: idx)
        let tier = slot.tier
        let coinGain = (tier.rewardCoinsRange.lowerBound + tier.rewardCoinsRange.upperBound) / 2
        let gemGain = (tier.rewardGemsRange.lowerBound + tier.rewardGemsRange.upperBound) / 2
        let shards = tier.shardCount
        let normalGain = tier == .trainee ? 1 : 2
        let specialGain = (tier == .gold || tier == .diamond || tier == .crystal || tier == .titan) ? 2 : 0

        coins += coinGain
        gems += gemGain
        fusionShards += shards
        normalUndoCards += normalGain
        highUndoCards += specialGain / 2
        lowUndoCards += specialGain - (specialGain / 2)

        return ChestOpenReward(
            tier: tier,
            coins: coinGain,
            gems: gemGain,
            fusionShards: shards,
            normalUndos: normalGain,
            specialUndos: specialGain
        )
    }

    public mutating func applyStoreProduct(_ product: StoreProduct) {
        coins += product.grantCoins
        gems += product.grantGems
        normalUndoCards += product.grantNormalUndos
        highUndoCards += product.grantHighUndos
        lowUndoCards += product.grantLowUndos
        if let cosmetic = product.grantCosmeticId {
            ownedCosmeticIds.insert(cosmetic)
        }
        if let pass = product.grantPassId {
            ownedPassIds.insert(pass)
        }
    }

    public mutating func craftFusion(_ recipe: CosmeticFusionRecipe, freePreviewBypass: Bool = false) -> Bool {
        if !freePreviewBypass {
            guard fusionShards >= recipe.shardCost, coins >= recipe.coinCost else { return false }
            fusionShards -= recipe.shardCost
            coins -= recipe.coinCost
        }
        ownedCosmeticIds.insert(recipe.unlockedCosmeticId)
        stats.fusionsCrafted += 1
        return true
    }

    public mutating func claimAchievement(_ def: AchievementDefinition) -> Bool {
        guard !claimedAchievementIds.contains(def.id),
              achievementProgress(for: def) >= def.targetCount else { return false }
        claimedAchievementIds.insert(def.id)
        coins += def.coinReward
        gems += def.gemReward
        xp += 75
        return true
    }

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
            placementCoins = max(500, state.config.betTier.entryCoins(for: state.config.variant))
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

        let vipMultiplier = hasVIPKing ? 1.5 : (hasVIPKnight ? 1.2 : 1.0)
        let xpGain = placementXP + captures * 18 + crowns * 22
        let coinGain = Int(round(Double(placementCoins + captures * 45 + crowns * 60) * vipMultiplier))
        let gemGain = (didWin ? 10 : 3) + (captures >= 2 ? 3 : 0)
        let trophyDelta = didWin ? 45 : (placement == 2 ? 15 : 5)

        xp += xpGain
        coins += coinGain
        gems += gemGain
        trophies += trophyDelta
        seasonPassPoints += didWin ? 85 : 35

        var awardedChest: ChestTier? = nil
        if didWin && chestSlots.count < 4 {
            let chestTier = state.config.betTier.chestDropTier
            enqueueChest(tier: chestTier)
            awardedChest = chestTier
        }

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
            trophiesDelta: trophyDelta,
            awardedChestTier: awardedChest,
            previousLevel: oldLevel,
            newLevel: updatedLevel
        )
    }
}
