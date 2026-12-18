import Foundation
import Observation
import LudoCore

/// Atomic JSON + UserDefaults player profile store backing Coins, Gems, Trophies, Leagues,
/// 4-Slot Jewel Chests, Daily Rewards, Season Pass, VIP Passes, Achievements, Fusion Shards,
/// Undo Card inventory, and FTUE status.
@MainActor
@Observable
final class OfflineProfileStore {
    private static let backupDefaultsKey = "ludo.offlinePlayerProfile.v1"

    private(set) var profile: OfflinePlayerProfile
    private let fileURL: URL

    init() {
        let docs = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first
            ?? FileManager.default.temporaryDirectory
        self.fileURL = docs.appendingPathComponent("ludo_royale_offline_profile.json")

        if FileManager.default.fileExists(atPath: fileURL.path) {
            self.profile = MatchPersistence.loadOfflineProfile(from: fileURL)
        } else if let backupData = UserDefaults.standard.data(forKey: Self.backupDefaultsKey),
                  let decoded = try? MatchPersistence.decodeOfflineProfile(from: backupData) {
            self.profile = decoded
            try? MatchPersistence.saveOfflineProfile(decoded, to: fileURL)
        } else {
            self.profile = OfflinePlayerProfile()
        }
    }

    func updateDisplayName(_ rawName: String) {
        let trimmed = rawName.trimmingCharacters(in: .whitespacesAndNewlines)
        profile.displayName = trimmed.isEmpty ? "Royal Player" : String(trimmed.prefix(18))
        persist()
    }

    func selectAvatar(_ avatar: RoyalAvatarEmblem) {
        profile.avatar = avatar
        persist()
    }

    @discardableResult
    func recordMatchFinished(state: MatchState) -> MatchRewardBreakdown {
        let primaryHumanSeat = state.config.seats.first(where: { $0.controller == .human })?.seat
            ?? state.config.activeSeats.first
            ?? .red
        let breakdown = profile.recordCompletedMatch(state: state, profileSeat: primaryHumanSeat)
        persist()
        return breakdown
    }

    @discardableResult
    func claimDailyReward() -> DailyRewardDay? {
        let reward = profile.claimDailyReward()
        if reward != nil { persist() }
        return reward
    }

    func startUnlockingChest(id: UUID) {
        profile.startUnlockingChest(id: id)
        persist()
    }

    @discardableResult
    func openChest(id: UUID, forceInstant: Bool = false) -> ChestOpenReward? {
        let reward = profile.openChest(id: id, forceInstant: forceInstant)
        if reward != nil { persist() }
        return reward
    }

    func applyStoreProduct(_ product: StoreProduct) {
        profile.applyStoreProduct(product)
        persist()
    }

    @discardableResult
    func craftFusion(_ recipe: CosmeticFusionRecipe, freePreviewBypass: Bool = true) -> Bool {
        let ok = profile.craftFusion(recipe, freePreviewBypass: freePreviewBypass)
        if ok { persist() }
        return ok
    }

    @discardableResult
    func claimAchievement(_ def: AchievementDefinition) -> Bool {
        let ok = profile.claimAchievement(def)
        if ok { persist() }
        return ok
    }

    func claimSeasonTier(_ tier: Int, isPremium: Bool) {
        guard tier <= profile.seasonPassTier else { return }
        if isPremium {
            guard profile.hasSeasonPassElite, !profile.claimedPremiumSeasonTiers.contains(tier) else { return }
            profile.claimedPremiumSeasonTiers.insert(tier)
            profile.coins += tier * 1_500
            profile.gems += 30
            profile.fusionShards += 2
        } else {
            guard !profile.claimedFreeSeasonTiers.contains(tier) else { return }
            profile.claimedFreeSeasonTiers.insert(tier)
            profile.coins += tier * 600
            profile.gems += 10
        }
        persist()
    }

    func consumeUndoCardOrFreePreview(kind: UndoRollKind) {
        switch kind {
        case .normal:
            if profile.normalUndoCards > 0 { profile.normalUndoCards -= 1 }
        case .highDice:
            if profile.highUndoCards > 0 { profile.highUndoCards -= 1 }
        case .lowDice:
            if profile.lowUndoCards > 0 { profile.lowUndoCards -= 1 }
        }
        persist()
    }

    func applyMiniGameReward(coins: Int, gems: Int, shards: Int = 0, isLuckySpin: Bool) {
        profile.coins += coins
        profile.gems += gems
        profile.fusionShards += shards
        if isLuckySpin {
            profile.lastLuckySpinDate = Date()
        } else {
            profile.lastMagicPickDate = Date()
        }
        persist()
    }

    func markFTUECompleted() {
        profile.hasCompletedFTUE = true
        persist()
    }

    func syncFromCloudProfile(displayName: String?, coins: Int?, gems: Int?, trophies: Int?) {
        if let displayName, !displayName.isEmpty { profile.displayName = displayName }
        if let coins { profile.coins = max(profile.coins, coins) }
        if let gems { profile.gems = max(profile.gems, gems) }
        if let trophies { profile.trophies = max(profile.trophies, trophies) }
        persist()
    }

    private func persist() {
        try? MatchPersistence.saveOfflineProfile(profile, to: fileURL)
        if let data = try? MatchPersistence.encodeOfflineProfile(profile) {
            UserDefaults.standard.set(data, forKey: Self.backupDefaultsKey)
        }
    }
}
