import SwiftUI
import LudoCore

/// Jewel Chest Opening Theatre (`chestEntry` + `chestFirstOpen` + `0.50 s` reward card flips).
/// Supports immediate `$0` Free Preview instant-open in v1 alongside standard countdowns.
struct ChestOpeningTheatreView: View {
    @Environment(\.dismiss) private var dismiss

    let coordinator: AppCoordinator
    let slot: ChestSlotItem

    @State private var openedReward: ChestOpenReward?
    @State private var shakePhase: CGFloat = 0
    @State private var cardsRevealed: Bool = false

    var body: some View {
        ArcadeModalShell(
            title: slot.tier.title.uppercased(),
            subtitle: openedReward == nil ? "Royal Treasury Vault" : "Loot Collected!",
            onClose: {
                coordinator.audio.playUITap()
                dismiss()
            }
        ) {
            VStack(spacing: 20) {
                Spacer()

                ZStack {
                    Circle()
                        .fill(
                            RadialGradient(
                                colors: [ArcadePalette.goldBright.opacity(openedReward != nil ? 0.65 : 0.32), .clear],
                                center: .center,
                                startRadius: 10,
                                endRadius: 110
                            )
                        )
                        .frame(width: 220, height: 220)

                    Image(slot.tier.assetName)
                        .resizable()
                        .scaledToFit()
                        .frame(width: 158, height: 158)
                        .rotationEffect(.degrees(Double(sin(shakePhase * .pi * 6.0)) * 7.0))
                        .scaleEffect(openedReward != nil ? 1.12 : 1.0)
                        .shadow(color: .black.opacity(0.55), radius: 12, x: 0, y: 6)
                }

                if let reward = openedReward {
                    LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 12) {
                        lootFlipCard(asset: "arcade_coin_pile", label: "COINS", value: "+\(reward.coins.formatted())", color: ArcadePalette.goldBright)
                        lootFlipCard(asset: "arcade_gem_cluster", label: "GEMS", value: "+\(reward.gems)", color: ArcadePalette.skyButton.top)
                        lootFlipCard(symbol: "sparkles", label: "FUSION SHARDS", value: "+\(reward.fusionShards)", color: ArcadePalette.amethystButton.top)
                        lootFlipCard(symbol: "arrow.uturn.backward.circle.fill", label: "UNDO CARDS", value: "+\(reward.normalUndos + reward.specialUndos)", color: ArcadePalette.emeraldButton.top)
                    }
                    .padding(.horizontal, 18)
                    .scaleEffect(cardsRevealed ? 1.0 : 0.72)
                    .opacity(cardsRevealed ? 1.0 : 0.0)

                    ArcadeButton3D(
                        title: "COLLECT ALL",
                        ramp: ArcadePalette.emeraldButton,
                        height: 52,
                        fontSize: 19
                    ) {
                        coordinator.audio.playCoinEndTing()
                        dismiss()
                    }
                    .padding(.horizontal, 24)
                } else {
                    let ready = slot.isReadyToOpen()
                    VStack(spacing: 10) {
                        Text(ready ? "READY TO OPEN!" : "UNLOCKING • \(formattedRemaining(slot.remainingSeconds()))")
                            .font(ArcadeFont.display(20))
                            .foregroundStyle(ArcadePalette.goldLight)

                        Text("Contains \(slot.tier.rewardCoinsRange.lowerBound.formatted())–\(slot.tier.rewardCoinsRange.upperBound.formatted()) Coins, \(slot.tier.rewardGemsRange.lowerBound)–\(slot.tier.rewardGemsRange.upperBound) Gems & \(slot.tier.shardCount) Fusion Shards")
                            .font(ArcadeFont.bold(11.5))
                            .foregroundStyle(.white.opacity(0.84))
                            .multilineTextAlignment(.center)
                            .padding(.horizontal, 24)

                        ArcadeButton3D(
                            title: ready ? "OPEN CHEST NOW!" : "INSTANT OPEN (FREE PREVIEW)",
                            ramp: ready ? ArcadePalette.emeraldButton : ArcadePalette.goldButton,
                            height: 54,
                            fontSize: 17
                        ) {
                            triggerChestOpen()
                        }
                        .padding(.horizontal, 24)
                    }
                }

                Spacer()
            }
            .onAppear {
                coordinator.audio.playChestDrop()
            }
        }
    }

    private func triggerChestOpen() {
        withAnimation(.linear(duration: 0.45)) {
            shakePhase = 1.0
        }
        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(350))
            if let reward = coordinator.profileStore.openChest(id: slot.id, forceInstant: true) {
                coordinator.audio.playChestOpen()
                coordinator.audio.playCoinCollect()
                openedReward = reward
                withAnimation(AnimationTimingSpec.backOut(duration: AnimationTimingSpec.chestCardFlip)) {
                    cardsRevealed = true
                }
            }
        }
    }

    private func lootFlipCard(asset: String? = nil, symbol: String? = nil, label: String, value: String, color: Color) -> some View {
        ArcadeVelvetCard(borderWidth: 2.0, cornerRadius: 16, shineEnabled: true) {
            VStack(spacing: 6) {
                if let asset {
                    Image(asset).resizable().scaledToFit().frame(height: 36)
                } else if let symbol {
                    Image(systemName: symbol).font(.system(size: 28, weight: .black)).foregroundStyle(color)
                }
                Text(value)
                    .font(ArcadeFont.display(20))
                    .foregroundStyle(color)
                Text(label)
                    .font(ArcadeFont.extraBold(9))
                    .foregroundStyle(.white.opacity(0.8))
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 12)
        }
    }

    private func formattedRemaining(_ seconds: Int) -> String {
        if seconds >= 3600 { return "\(seconds / 3600)h \((seconds % 3600) / 60)m" }
        return String(format: "%02d:%02d", seconds / 60, seconds % 60)
    }
}
