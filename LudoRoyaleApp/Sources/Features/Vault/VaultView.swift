import SwiftUI
import LudoCore

/// Brand-new 8-Slot Gameplay Cosmetics + Profile Frames Collection Vault (`VaultView`)
/// with live 3D RealityKit preview turntable, rarity tiers (`Common -> Mythic`),
/// Metal diagonal shine sweeps, and direct entry to the Cosmetic Fusion Lab.
struct VaultView: View {
    @Environment(\.dismiss) private var dismiss

    /// Preserved 3-case enum required by `VaultPreview3DView`.
    enum Category: String, CaseIterable, Identifiable {
        case boards = "BOARDS"
        case dices = "DICES"
        case soldiers = "TOKENS"
        var id: String { rawValue }
    }

    enum SlotTab: String, CaseIterable, Identifiable {
        case boards = "BOARDS"
        case dices = "DICES"
        case auras = "AURAS"
        case tokens = "TOKENS"
        case killFX = "KILL FX"
        case safeFX = "SAFE FX"
        case trails = "TRAILS"
        case entryFX = "ENTRY FX"
        case frames = "FRAMES"

        var id: String { rawValue }

        var preview3DCategory: Category {
            switch self {
            case .boards, .entryFX, .frames: return .boards
            case .dices, .auras: return .dices
            case .tokens, .killFX, .safeFX, .trails: return .soldiers
            }
        }
    }

    let coordinator: AppCoordinator
    @State private var selectedTab: SlotTab = .boards

    var body: some View {
        ArcadeModalShell(
            title: "COLLECTION VAULT",
            subtitle: "8 Gameplay Cosmetic Slots + Profile Flair",
            onClose: {
                coordinator.audio.playUITap()
                dismiss()
            }
        ) {
            VStack(spacing: 10) {
                // Live 3D RealityKit Turntable Stage + Fusion Lab CTA
                ZStack(alignment: .bottomTrailing) {
                    VaultPreview3DView(
                        category: selectedTab.preview3DCategory,
                        cosmetics: coordinator.settings.cosmetics
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 20, style: .continuous)
                            .strokeBorder(ArcadePalette.goldBorderGradient, lineWidth: 2)
                    )

                    Button {
                        coordinator.audio.playUITap()
                        coordinator.presentedSheet = .fusion
                    } label: {
                        HStack(spacing: 4) {
                            Image(systemName: "sparkles")
                            Text("FUSION LAB (\(coordinator.profileStore.profile.fusionShards))")
                                .font(ArcadeFont.extraBold(10))
                        }
                        .foregroundStyle(Color.black)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 6)
                        .background(ArcadePalette.goldBright, in: Capsule())
                        .shadow(color: .black.opacity(0.45), radius: 4, x: 0, y: 2)
                    }
                    .buttonStyle(ArcadePressStyle())
                    .padding(10)
                }
                .padding(.horizontal, 14)

                // Horizontally Scrollable 9-Slot Tab Ribbon
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(SlotTab.allCases) { tab in
                            let selected = (selectedTab == tab)
                            Button {
                                coordinator.audio.playUITap()
                                selectedTab = tab
                            } label: {
                                Text(tab.rawValue)
                                    .font(ArcadeFont.extraBold(11))
                                    .foregroundStyle(selected ? Color.black : .white)
                                    .padding(.horizontal, 14)
                                    .padding(.vertical, 8)
                                    .background(selected ? ArcadePalette.goldBright : ArcadePalette.plumCard, in: Capsule())
                                    .overlay(
                                        Capsule()
                                            .strokeBorder(selected ? .white : ArcadePalette.subtleRim, lineWidth: selected ? 1.8 : 1.1)
                                    )
                            }
                            .buttonStyle(ArcadePressStyle())
                        }
                    }
                    .padding(.horizontal, 14)
                }

                // Active Slot Card Grid
                ScrollView(showsIndicators: false) {
                    LazyVGrid(
                        columns: [
                            GridItem(.flexible(), spacing: 10),
                            GridItem(.flexible(), spacing: 10)
                        ],
                        spacing: 10
                    ) {
                        slotGridContent
                    }
                    .padding(.horizontal, 14)
                    .padding(.bottom, 26)
                }
            }
        }
    }

    @ViewBuilder
    private var slotGridContent: some View {
        switch selectedTab {
        case .boards:
            ForEach(BoardTheme.allCases) { item in
                cosmeticCard(
                    title: item.title,
                    subtitle: item.subtitle,
                    rarity: item.rarity,
                    equipped: coordinator.settings.cosmetics.board == item,
                    thumbImage: item.thumbnailAssetName,
                    symbol: nil
                ) {
                    coordinator.settings.cosmetics.board = item
                }
            }
        case .dices:
            ForEach(DiceTheme.allCases) { item in
                cosmeticCard(
                    title: item.title,
                    subtitle: item.subtitle,
                    rarity: item.rarity,
                    equipped: coordinator.settings.cosmetics.dice == item,
                    thumbImage: nil,
                    symbol: "die.face.6.fill"
                ) {
                    coordinator.settings.cosmetics.dice = item
                }
            }
        case .auras:
            ForEach(DiceAuraTheme.allCases) { item in
                cosmeticCard(
                    title: item.title,
                    subtitle: "3-Layer Roll & Six FX",
                    rarity: item.rarity,
                    equipped: coordinator.settings.cosmetics.diceAura == item,
                    thumbImage: nil,
                    symbol: "flame.circle.fill"
                ) {
                    coordinator.settings.cosmetics.diceAura = item
                }
            }
        case .tokens:
            ForEach(SoldierTheme.allCases) { item in
                cosmeticCard(
                    title: item.title,
                    subtitle: item.subtitle,
                    rarity: item.rarity,
                    equipped: coordinator.settings.cosmetics.soldier == item,
                    thumbImage: nil,
                    symbol: "crown.fill"
                ) {
                    coordinator.settings.cosmetics.soldier = item
                }
            }
        case .killFX:
            ForEach(KillFXTheme.allCases) { item in
                cosmeticCard(
                    title: item.title,
                    subtitle: "Capture Shockwave FX",
                    rarity: item.rarity,
                    equipped: coordinator.settings.cosmetics.killFX == item,
                    thumbImage: nil,
                    symbol: "burst.fill"
                ) {
                    coordinator.settings.cosmetics.killFX = item
                }
            }
        case .safeFX:
            ForEach(SafeFXTheme.allCases) { item in
                cosmeticCard(
                    title: item.title,
                    subtitle: "Safe Star Shield FX",
                    rarity: item.rarity,
                    equipped: coordinator.settings.cosmetics.safeFX == item,
                    thumbImage: nil,
                    symbol: "shield.checkered"
                ) {
                    coordinator.settings.cosmetics.safeFX = item
                }
            }
        case .trails:
            ForEach(TrailFXTheme.allCases) { item in
                cosmeticCard(
                    title: item.title,
                    subtitle: "Moving Hop Trail FX",
                    rarity: item.rarity,
                    equipped: coordinator.settings.cosmetics.trailFX == item,
                    thumbImage: nil,
                    symbol: "sparkles"
                ) {
                    coordinator.settings.cosmetics.trailFX = item
                }
            }
        case .entryFX:
            ForEach(MatchEntryFXTheme.allCases) { item in
                cosmeticCard(
                    title: item.title,
                    subtitle: "1.0s Match Launch Banner",
                    rarity: item.rarity,
                    equipped: coordinator.settings.cosmetics.entryFX == item,
                    thumbImage: nil,
                    symbol: "flag.2.crossed.fill"
                ) {
                    coordinator.settings.cosmetics.entryFX = item
                }
            }
        case .frames:
            ForEach(ProfileFrameTheme.allCases) { item in
                cosmeticCard(
                    title: item.title,
                    subtitle: "Avatar Portrait Frame",
                    rarity: item.rarity,
                    equipped: coordinator.settings.cosmetics.profileFrame == item,
                    thumbImage: nil,
                    symbol: "person.crop.circle.badge.checkmark"
                ) {
                    coordinator.settings.cosmetics.profileFrame = item
                }
            }
        }
    }

    private func cosmeticCard(
        title: String,
        subtitle: String,
        rarity: CosmeticRarity,
        equipped: Bool,
        thumbImage: String?,
        symbol: String?,
        onEquip: @escaping () -> Void
    ) -> some View {
        let rarityColor = color(for: rarity)
        return Button {
            coordinator.audio.playUITap()
            onEquip()
        } label: {
            VStack(alignment: .leading, spacing: 6) {
                ZStack(alignment: .topTrailing) {
                    if let thumbImage {
                        Image(thumbImage)
                            .resizable()
                            .scaledToFill()
                            .frame(height: 86)
                            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                    } else {
                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .fill(
                                LinearGradient(
                                    colors: [rarityColor.opacity(0.45), ArcadePalette.plumDeepest],
                                    startPoint: .topLeading,
                                    endPoint: .bottomTrailing
                                )
                            )
                            .frame(height: 86)
                            .overlay {
                                if let symbol {
                                    Image(systemName: symbol)
                                        .font(.system(size: 32, weight: .black))
                                        .foregroundStyle(rarityColor)
                                        .shadow(color: .black.opacity(0.45), radius: 3, x: 0, y: 2)
                                }
                            }
                    }

                    Text(rarity.title)
                        .font(ArcadeFont.extraBold(8))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(rarityColor, in: Capsule())
                        .padding(6)
                }

                Text(title)
                    .font(ArcadeFont.extraBold(12.5))
                    .foregroundStyle(.white)
                    .lineLimit(1)

                HStack {
                    Text(equipped ? "EQUIPPED" : subtitle)
                        .font(ArcadeFont.bold(9.5))
                        .foregroundStyle(equipped ? ArcadePalette.emeraldButton.top : .white.opacity(0.70))
                        .lineLimit(1)
                    Spacer(minLength: 2)
                    if equipped {
                        Image(systemName: "checkmark.circle.fill")
                            .font(.system(size: 14))
                            .foregroundStyle(ArcadePalette.emeraldButton.top)
                    }
                }
            }
            .padding(10)
            .background(ArcadePalette.plumCard, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .strokeBorder(equipped ? ArcadePalette.goldBright : rarityColor.opacity(0.65), lineWidth: equipped ? 2.4 : 1.3)
            }
            .arcadeShineSweep(enabled: rarity == .legendary || rarity == .mythic, intensity: 0.30)
        }
        .buttonStyle(ArcadePressStyle())
    }

    private func color(for rarity: CosmeticRarity) -> Color {
        switch rarity {
        case .common:    return Color(red: 0.60, green: 0.68, blue: 0.78)
        case .rare:      return ArcadePalette.skyButton.top
        case .epic:      return ArcadePalette.amethystButton.top
        case .legendary: return ArcadePalette.goldBright
        case .mythic:    return ArcadePalette.rubyButton.top
        }
    }
}
