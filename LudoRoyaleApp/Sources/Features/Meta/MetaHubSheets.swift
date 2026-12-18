import SwiftUI
import LudoCore

// MARK: - 1. Daily Rewards (7-Day Streak + 30-Day Cumulative Track)

struct DailyRewardsView: View {
    @Environment(\.dismiss) private var dismiss
    let coordinator: AppCoordinator
    @State private var claimedToast: String?

    var body: some View {
        let profile = coordinator.profileStore.profile
        ArcadeModalShell(
            title: "DAILY REWARDS",
            subtitle: "Day \(profile.dailyStreakDay % 7)/7 Streak • \(profile.totalDailyClaims)/30 Monthly Claims",
            onClose: { coordinator.audio.playUITap(); dismiss() }
        ) {
            ScrollView(showsIndicators: false) {
                VStack(spacing: 12) {
                    LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 10) {
                        ForEach(DailyRewardDay.sevenDayTrack) { day in
                            let alreadyClaimed = day.day <= profile.dailyStreakDay
                            let isNext = (day.day == (profile.dailyStreakDay % 7) + 1) && profile.canClaimDailyReward()
                            ArcadeVelvetCard(
                                topColor: isNext ? ArcadePalette.plumMagenta : ArcadePalette.plumCard,
                                bottomColor: ArcadePalette.plumDeepest,
                                borderWidth: isNext ? 2.6 : 1.4,
                                cornerRadius: 16,
                                shineEnabled: isNext || day.day == 7
                            ) {
                                VStack(spacing: 6) {
                                    HStack {
                                        Text("DAY \(day.day)")
                                            .font(ArcadeFont.display(15))
                                            .foregroundStyle(ArcadePalette.goldLight)
                                        Spacer()
                                        if alreadyClaimed {
                                            Image(systemName: "checkmark.seal.fill")
                                                .foregroundStyle(ArcadePalette.emeraldButton.top)
                                        }
                                    }
                                    Image(day.day == 7 ? "arcade_chest_titan" : "arcade_coin_pile")
                                        .resizable().scaledToFit().frame(height: 44)
                                    Text("+\(day.coins.formatted()) Coins")
                                        .font(ArcadeFont.extraBold(12))
                                        .foregroundStyle(ArcadePalette.goldBright)
                                    Text("+\(day.gems) Gems" + (day.bonusLabel.map { " • \($0)" } ?? ""))
                                        .font(ArcadeFont.bold(9.5))
                                        .foregroundStyle(.white.opacity(0.84))
                                        .multilineTextAlignment(.center)
                                }
                                .padding(10)
                            }
                        }
                    }

                    ArcadeButton3D(
                        title: profile.canClaimDailyReward() ? "CLAIM TODAY'S REWARD!" : "CLAIMED TODAY — COME BACK TOMORROW",
                        ramp: profile.canClaimDailyReward() ? ArcadePalette.emeraldButton : ArcadePalette.plumGlassButton,
                        height: 52,
                        fontSize: 16
                    ) {
                        if let claimed = coordinator.profileStore.claimDailyReward() {
                            coordinator.audio.playCoinCollect()
                            coordinator.audio.playLevelUp()
                            claimedToast = "Claimed Day \(claimed.day): +\(claimed.coins.formatted()) Coins!"
                        }
                    }
                    .disabled(!profile.canClaimDailyReward())

                    if let claimedToast {
                        Text(claimedToast)
                            .font(ArcadeFont.extraBold(12))
                            .foregroundStyle(ArcadePalette.goldLight)
                    }
                }
                .padding(.horizontal, 16)
                .padding(.bottom, 26)
            }
        }
    }
}

// MARK: - 2. Trophy Legends & Weekly Leagues (`Trainee -> Legend`)

struct TrophyRoadView: View {
    @Environment(\.dismiss) private var dismiss
    let coordinator: AppCoordinator

    var body: some View {
        let profile = coordinator.profileStore.profile
        ArcadeModalShell(
            title: "TROPHY LEGENDS",
            subtitle: "\(profile.league.title.uppercased()) LEAGUE • \(profile.trophies) TROPHIES",
            onClose: { coordinator.audio.playUITap(); dismiss() }
        ) {
            ScrollView(showsIndicators: false) {
                VStack(spacing: 10) {
                    ForEach(RoyalLeague.allCases) { league in
                        let unlocked = profile.trophies >= league.minTrophies
                        let current = profile.league == league
                        ArcadeVelvetCard(
                            topColor: current ? ArcadePalette.plumMagenta : ArcadePalette.plumCard,
                            bottomColor: ArcadePalette.plumDeepest,
                            borderWidth: current ? 2.6 : 1.3,
                            cornerRadius: 16,
                            shineEnabled: current
                        ) {
                            HStack(spacing: 12) {
                                Image("arcade_trophy_cup")
                                    .resizable().scaledToFit().frame(width: 44, height: 44)
                                    .opacity(unlocked ? 1.0 : 0.35)
                                VStack(alignment: .leading, spacing: 2) {
                                    Text("\(league.title.uppercased()) LEAGUE")
                                        .font(ArcadeFont.display(16))
                                        .foregroundStyle(unlocked ? ArcadePalette.goldBright : .white.opacity(0.6))
                                    Text("\(league.minTrophies)+ Trophies Required")
                                        .font(ArcadeFont.bold(10.5))
                                        .foregroundStyle(.white.opacity(0.8))
                                }
                                Spacer()
                                Text(current ? "CURRENT" : (unlocked ? "REACHED" : "LOCKED"))
                                    .font(ArcadeFont.extraBold(9.5))
                                    .foregroundStyle(current ? .black : .white)
                                    .padding(.horizontal, 9)
                                    .padding(.vertical, 4)
                                    .background(current ? ArcadePalette.goldBright : (unlocked ? ArcadePalette.emeraldButton.top : ArcadePalette.plumDeepest), in: Capsule())
                            }
                            .padding(12)
                        }
                    }
                }
                .padding(.horizontal, 16)
                .padding(.bottom, 26)
            }
        }
    }
}

// MARK: - 3. Royal Season Pass (30-Tier Free + Elite Pass)

struct SeasonPassView: View {
    @Environment(\.dismiss) private var dismiss
    let coordinator: AppCoordinator

    var body: some View {
        let profile = coordinator.profileStore.profile
        ArcadeModalShell(
            title: "ROYAL SEASON PASS",
            subtitle: "Tier \(profile.seasonPassTier)/30 • \(profile.hasSeasonPassElite ? "ELITE ACTIVE" : "FREE TRACK")",
            onClose: { coordinator.audio.playUITap(); dismiss() }
        ) {
            VStack(spacing: 12) {
                if !profile.hasSeasonPassElite {
                    ArcadeButton3D(
                        title: "ACTIVATE ELITE PASS (FREE PREVIEW)",
                        subtitle: "Unlocks All 30 Elite Tiers + 50,000 Coins + 400 Gems",
                        ramp: ArcadePalette.goldButton,
                        height: 54,
                        fontSize: 15
                    ) {
                        if let elite = FreePreviewStoreService.defaultCatalog.first(where: { $0.kind == .seasonPassPremium }) {
                            Task { _ = await coordinator.purchaseStoreProduct(elite) }
                        }
                    }
                    .padding(.horizontal, 16)
                }

                ScrollView(showsIndicators: false) {
                    VStack(spacing: 8) {
                        ForEach(1...30, id: \.self) { tier in
                            let reached = tier <= profile.seasonPassTier
                            let freeClaimed = profile.claimedFreeSeasonTiers.contains(tier)
                            let eliteClaimed = profile.claimedPremiumSeasonTiers.contains(tier)

                            HStack(spacing: 8) {
                                Text("T\(tier)")
                                    .font(ArcadeFont.display(16))
                                    .foregroundStyle(reached ? ArcadePalette.goldBright : .white.opacity(0.45))
                                    .frame(width: 34)

                                tierRewardPill(
                                    title: "FREE",
                                    reward: "+\(tier * 600) Coins",
                                    claimed: freeClaimed,
                                    enabled: reached && !freeClaimed
                                ) {
                                    coordinator.profileStore.claimSeasonTier(tier, isPremium: false)
                                    coordinator.audio.playCoinCollect()
                                }

                                tierRewardPill(
                                    title: "ELITE",
                                    reward: "+\(tier * 1500) + 30💎",
                                    claimed: eliteClaimed,
                                    enabled: reached && profile.hasSeasonPassElite && !eliteClaimed
                                ) {
                                    coordinator.profileStore.claimSeasonTier(tier, isPremium: true)
                                    coordinator.audio.playChestOpen()
                                }
                            }
                            .padding(8)
                            .background(ArcadePalette.plumCard, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                            .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(reached ? ArcadePalette.goldBright.opacity(0.6) : ArcadePalette.subtleRim, lineWidth: 1.2))
                        }
                    }
                    .padding(.horizontal, 16)
                    .padding(.bottom, 26)
                }
            }
        }
    }

    private func tierRewardPill(title: String, reward: String, claimed: Bool, enabled: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(spacing: 2) {
                Text(title)
                    .font(ArcadeFont.extraBold(8.5))
                    .foregroundStyle(ArcadePalette.goldLight)
                Text(claimed ? "CLAIMED ✓" : reward)
                    .font(ArcadeFont.bold(10.5))
                    .foregroundStyle(claimed ? ArcadePalette.emeraldButton.top : .white)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 8)
            .background(enabled ? ArcadePalette.emeraldButton.bottom.opacity(0.65) : ArcadePalette.plumDeepest.opacity(0.75), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).strokeBorder(enabled ? ArcadePalette.emeraldButton.top : Color.white.opacity(0.14), lineWidth: 1.2))
        }
        .buttonStyle(ArcadePressStyle())
        .disabled(!enabled)
    }
}

// MARK: - 4. Achievements Modal

struct AchievementsView: View {
    @Environment(\.dismiss) private var dismiss
    let coordinator: AppCoordinator

    var body: some View {
        let profile = coordinator.profileStore.profile
        ArcadeModalShell(
            title: "ROYAL ACHIEVEMENTS",
            subtitle: "Complete Goals to Earn Gems & Coins",
            onClose: { coordinator.audio.playUITap(); dismiss() }
        ) {
            ScrollView(showsIndicators: false) {
                VStack(spacing: 10) {
                    ForEach(AchievementDefinition.all) { def in
                        let progress = profile.achievementProgress(for: def)
                        let claimed = profile.claimedAchievementIds.contains(def.id)
                        let canClaim = !claimed && progress >= def.targetCount

                        ArcadeVelvetCard(borderWidth: canClaim ? 2.4 : 1.3, cornerRadius: 16, shineEnabled: canClaim) {
                            HStack(spacing: 12) {
                                Image(systemName: def.systemSymbol)
                                    .font(.system(size: 24, weight: .black))
                                    .foregroundStyle(ArcadePalette.goldBright)
                                    .frame(width: 40)

                                VStack(alignment: .leading, spacing: 3) {
                                    Text(def.title.uppercased())
                                        .font(ArcadeFont.display(15))
                                        .foregroundStyle(.white)
                                    Text(def.detail)
                                        .font(ArcadeFont.bold(10))
                                        .foregroundStyle(.white.opacity(0.8))
                                    Text("Progress: \(min(progress, def.targetCount))/\(def.targetCount) • +\(def.gemReward) Gems")
                                        .font(ArcadeFont.extraBold(10))
                                        .foregroundStyle(ArcadePalette.goldLight)
                                }
                                Spacer()

                                if claimed {
                                    Image(systemName: "checkmark.seal.fill")
                                        .font(.system(size: 22))
                                        .foregroundStyle(ArcadePalette.emeraldButton.top)
                                } else if canClaim {
                                    ArcadeButton3D(title: "CLAIM", ramp: ArcadePalette.emeraldButton, height: 36, cornerRadius: 10, fontSize: 12) {
                                        if coordinator.profileStore.claimAchievement(def) {
                                            coordinator.audio.playLevelUp()
                                        }
                                    }
                                    .frame(width: 78)
                                }
                            }
                            .padding(12)
                        }
                    }
                }
                .padding(.horizontal, 16)
                .padding(.bottom, 26)
            }
        }
    }
}

// MARK: - 5. Cosmetic Fusion Lab (`token_fusion_popup_Timeline` crafting)

struct CosmeticFusionView: View {
    @Environment(\.dismiss) private var dismiss
    let coordinator: AppCoordinator
    @State private var craftedBanner: String?

    var body: some View {
        let profile = coordinator.profileStore.profile
        ArcadeModalShell(
            title: "COSMETIC FUSION LAB",
            subtitle: "You Have \(profile.fusionShards) Fusion Shards (Free Preview Active)",
            onClose: { coordinator.audio.playUITap(); dismiss() }
        ) {
            ScrollView(showsIndicators: false) {
                VStack(spacing: 12) {
                    if let craftedBanner {
                        Text(craftedBanner)
                            .font(ArcadeFont.display(16))
                            .foregroundStyle(.black)
                            .padding(.horizontal, 16)
                            .padding(.vertical, 8)
                            .background(ArcadePalette.goldBright, in: Capsule())
                    }

                    ForEach(CosmeticFusionRecipe.all) { recipe in
                        let owned = profile.ownedCosmeticIds.contains(recipe.unlockedCosmeticId)
                        ArcadeVelvetCard(borderWidth: 2.0, cornerRadius: 18, shineEnabled: true) {
                            VStack(alignment: .leading, spacing: 8) {
                                HStack {
                                    Text(recipe.resultTitle.uppercased())
                                        .font(ArcadeFont.display(16))
                                        .foregroundStyle(ArcadePalette.goldLight)
                                    Spacer()
                                    Text(recipe.rarity.title)
                                        .font(ArcadeFont.extraBold(8.5))
                                        .foregroundStyle(.white)
                                        .padding(.horizontal, 7)
                                        .padding(.vertical, 2)
                                        .background(ArcadePalette.rubyButton.top, in: Capsule())
                                }
                                Text("Fuse: \(recipe.ingredientA) + \(recipe.ingredientB) → \(recipe.resultSlotLabel)")
                                    .font(ArcadeFont.bold(11))
                                    .foregroundStyle(.white.opacity(0.85))

                                ArcadeButton3D(
                                    title: owned ? "CRAFTED & UNLOCKED ✓" : "FUSE NOW (FREE PREVIEW)",
                                    ramp: owned ? ArcadePalette.amethystButton : ArcadePalette.goldButton,
                                    height: 44,
                                    fontSize: 14
                                ) {
                                    if coordinator.profileStore.craftFusion(recipe, freePreviewBypass: true) {
                                        coordinator.audio.playChestOpen()
                                        craftedBanner = "FUSED \(recipe.resultTitle.uppercased())!"
                                    }
                                }
                            }
                            .padding(14)
                        }
                    }
                }
                .padding(.horizontal, 16)
                .padding(.bottom, 26)
            }
        }
    }
}

// MARK: - 6. Lucky Dice Wheel Mini-Game

struct LuckyDiceWheelView: View {
    @Environment(\.dismiss) private var dismiss
    let coordinator: AppCoordinator
    @State private var rotationDegrees: Double = 0
    @State private var isSpinning: Bool = false
    @State private var winMessage: String?

    var body: some View {
        ArcadeModalShell(
            title: "LUCKY DICE WHEEL",
            subtitle: "Spin the Golden Wheel for Coins, Gems & Shards",
            onClose: { coordinator.audio.playUITap(); dismiss() }
        ) {
            VStack(spacing: 18) {
                Spacer()

                Image("arcade_lucky_wheel")
                    .resizable()
                    .scaledToFit()
                    .frame(width: 240, height: 240)
                    .rotationEffect(.degrees(rotationDegrees))
                    .shadow(color: ArcadePalette.goldBright.opacity(0.45), radius: 14, x: 0, y: 6)

                if let winMessage {
                    Text(winMessage)
                        .font(ArcadeFont.display(20))
                        .foregroundStyle(ArcadePalette.goldLight)
                        .multilineTextAlignment(.center)
                }

                ArcadeButton3D(
                    title: isSpinning ? "SPINNING..." : "SPIN WHEEL!",
                    ramp: ArcadePalette.emeraldButton,
                    height: 56,
                    fontSize: 20
                ) {
                    guard !isSpinning else { return }
                    isSpinning = true
                    winMessage = nil
                    coordinator.audio.playDiceShake()
                    let extra = Double(Int.random(in: 1080...1620))
                    withAnimation(.timingCurve(0.12, 0.88, 0.24, 1.0, duration: 2.2)) {
                        rotationDegrees += extra
                    }
                    Task { @MainActor in
                        try? await Task.sleep(for: .milliseconds(2250))
                        let coins = [2_500, 5_000, 10_000, 25_000].randomElement() ?? 5_000
                        let gems = [15, 30, 50, 100].randomElement() ?? 30
                        coordinator.profileStore.applyMiniGameReward(coins: coins, gems: gems, shards: 1, isLuckySpin: true)
                        coordinator.audio.playLevelUp()
                        winMessage = "WON +\(coins.formatted()) COINS & +\(gems) GEMS!"
                        isSpinning = false
                    }
                }
                .disabled(isSpinning)
                .padding(.horizontal, 24)

                Spacer()
            }
        }
    }
}

// MARK: - 7. Magic Pick 4-Card Treasure Mini-Game

struct MagicPickView: View {
    @Environment(\.dismiss) private var dismiss
    let coordinator: AppCoordinator
    @State private var pickedIndex: Int?
    @State private var rewards: [(Int, Int)] = [(2_000, 15), (7_500, 40), (15_000, 80), (5_000, 25)].shuffled()

    var body: some View {
        ArcadeModalShell(
            title: "MAGIC TREASURE PICK",
            subtitle: "Choose 1 of 4 Enchanted Royal Cards",
            onClose: { coordinator.audio.playUITap(); dismiss() }
        ) {
            VStack(spacing: 16) {
                Spacer()

                LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 14) {
                    ForEach(0..<4, id: \.self) { idx in
                        let revealed = (pickedIndex != nil)
                        let isChosen = (pickedIndex == idx)
                        let prize = rewards[idx]

                        Button {
                            guard pickedIndex == nil else { return }
                            pickedIndex = idx
                            coordinator.profileStore.applyMiniGameReward(coins: prize.0, gems: prize.1, shards: 1, isLuckySpin: false)
                            coordinator.audio.playChestOpen()
                        } label: {
                            ArcadeVelvetCard(
                                topColor: isChosen ? ArcadePalette.goldRich : ArcadePalette.plumMagenta,
                                bottomColor: ArcadePalette.plumDeepest,
                                borderWidth: isChosen ? 3.0 : 1.8,
                                cornerRadius: 20,
                                shineEnabled: isChosen || !revealed
                            ) {
                                VStack(spacing: 8) {
                                    if revealed {
                                        Image("arcade_coin_pile").resizable().scaledToFit().frame(height: 52)
                                        Text("+\(prize.0.formatted())")
                                            .font(ArcadeFont.display(20))
                                            .foregroundStyle(ArcadePalette.goldLight)
                                        Text("+\(prize.1) GEMS")
                                            .font(ArcadeFont.extraBold(11))
                                            .foregroundStyle(ArcadePalette.skyButton.top)
                                    } else {
                                        Image("arcade_royal_crown").resizable().scaledToFit().frame(height: 62)
                                        Text("TAP TO PICK")
                                            .font(ArcadeFont.display(14))
                                            .foregroundStyle(ArcadePalette.goldLight)
                                    }
                                }
                                .frame(maxWidth: .infinity)
                                .frame(height: 152)
                            }
                        }
                        .buttonStyle(ArcadePressStyle())
                    }
                }
                .padding(.horizontal, 18)

                if pickedIndex != nil {
                    ArcadeButton3D(title: "PLAY AGAIN", ramp: ArcadePalette.emeraldButton, height: 48, fontSize: 16) {
                        pickedIndex = nil
                        rewards.shuffle()
                    }
                    .padding(.horizontal, 28)
                }

                Spacer()
            }
        }
    }
}

// MARK: - 8. Skippable 3-Step FTUE Onboarding Overlay

struct FTUETutorialOverlayView: View {
    let onComplete: () -> Void
    @State private var stepIndex: Int = 0

    private let steps: [(title: String, body: String, asset: String)] = [
        ("WELCOME TO LUDO ROYALE!", "Roll 6 to launch tokens onto the board, stack consecutive 6s, and trigger 3-layer Dice Auras!", "arcade_royal_crown"),
        ("ARROWS, BLITZ & JOINT TOKENS", "Ride +10 Arrow bridges for extra rolls, stack safe pairs in Blitz, or pair Master Joint Tokens!", "arcade_mode_1on1"),
        ("CHESTS, SHOP & LIVE ONLINE", "Open 7-tier jewel chests, claim Free Preview passes in the Shop, and battle friends in 7-digit rooms!", "arcade_chest_gold")
    ]

    var body: some View {
        ZStack {
            Color.black.opacity(0.76).ignoresSafeArea()

            ArcadeVelvetCard(topColor: ArcadePalette.plumMagenta, bottomColor: ArcadePalette.plumDeepest, borderWidth: 2.6, cornerRadius: 26, shineEnabled: true) {
                VStack(spacing: 16) {
                    HStack {
                        Text("STEP \(stepIndex + 1) OF 3")
                            .font(ArcadeFont.extraBold(10))
                            .foregroundStyle(ArcadePalette.goldLight)
                        Spacer()
                        Button("SKIP") { onComplete() }
                            .font(ArcadeFont.extraBold(11))
                            .foregroundStyle(.white.opacity(0.8))
                    }

                    Image(steps[stepIndex].asset)
                        .resizable().scaledToFit().frame(height: 112)

                    Text(steps[stepIndex].title)
                        .font(ArcadeFont.display(22))
                        .foregroundStyle(ArcadePalette.goldBright)
                        .multilineTextAlignment(.center)

                    Text(steps[stepIndex].body)
                        .font(ArcadeFont.bold(13))
                        .foregroundStyle(.white.opacity(0.9))
                        .multilineTextAlignment(.center)

                    ArcadeButton3D(
                        title: stepIndex < 2 ? "NEXT" : "ENTER ROYAL LOBBY!",
                        ramp: ArcadePalette.emeraldButton,
                        height: 50,
                        fontSize: 17
                    ) {
                        if stepIndex < 2 {
                            withAnimation(AnimationTimingSpec.backOutPop) { stepIndex += 1 }
                        } else {
                            onComplete()
                        }
                    }
                }
                .padding(22)
            }
            .padding(.horizontal, 24)
        }
    }
}
