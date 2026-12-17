import SwiftUI
import LudoCore

/// Cohesive Ludo Star Collection Vault — all 6 Boards, 6 Dices, and 6 Sculpted Soldiers unlocked from launch,
/// pairing a live 3D RealityKit turntable preview with rounded jewel cards and `< ~80 MB` active-theme-only memory hygiene.
struct VaultView: View {
    @Environment(\.dismiss) private var dismiss

    enum Category: String, CaseIterable, Identifiable {
        case boards = "BOARDS"
        case dices = "DICES"
        case soldiers = "TOKENS"
        var id: String { rawValue }
    }

    let coordinator: AppCoordinator
    @State private var selectedCategory: Category = .boards

    var body: some View {
        ZStack {
            LudoStarDamaskBackground()

            VStack(spacing: 12) {
                headerBar
                    .padding(.horizontal, 16)
                    .padding(.top, 14)

                VaultPreview3DView(
                    category: selectedCategory,
                    cosmetics: coordinator.settings.cosmetics
                )
                .padding(.horizontal, 16)

                categoryTabPills
                    .padding(.horizontal, 16)

                ScrollView(showsIndicators: false) {
                    LazyVGrid(
                        columns: [
                            GridItem(.flexible(), spacing: 12),
                            GridItem(.flexible(), spacing: 12)
                        ],
                        spacing: 12
                    ) {
                        switch selectedCategory {
                        case .boards:
                            ForEach(BoardTheme.allCases) { theme in
                                boardCard(theme)
                            }
                        case .dices:
                            ForEach(DiceTheme.allCases) { theme in
                                diceCard(theme)
                            }
                        case .soldiers:
                            ForEach(SoldierTheme.allCases) { theme in
                                soldierCard(theme)
                            }
                        }
                    }
                    .padding(.horizontal, 16)
                    .padding(.bottom, 28)
                }
            }
        }
        .preferredColorScheme(.dark)
    }

    private var headerBar: some View {
        HStack {
            HStack(spacing: 8) {
                Image(systemName: "crown.fill")
                    .font(.system(size: 18, weight: .bold))
                    .foregroundStyle(RoyalTokens.burnishedGold)
                Text("COLLECTION VAULT")
                    .font(.system(size: 19, weight: .black, design: .rounded))
                    .foregroundStyle(RoyalTokens.softGold)
            }

            Spacer()

            Button {
                coordinator.audio.playUITap()
                dismiss()
            } label: {
                Text("DONE")
                    .font(.system(size: 13, weight: .black, design: .rounded))
                    .foregroundStyle(Color.black)
                    .padding(.horizontal, 16)
                    .frame(minHeight: 40)
                    .background(RoyalTokens.burnishedGold, in: Capsule())
            }
            .buttonStyle(.plain)
        }
    }

    private var categoryTabPills: some View {
        HStack(spacing: 8) {
            ForEach(Category.allCases) { category in
                let selected = (selectedCategory == category)
                Button {
                    coordinator.audio.playUITap()
                    selectedCategory = category
                } label: {
                    Text(category.rawValue)
                        .font(.system(size: 13, weight: .black, design: .rounded))
                        .foregroundStyle(selected ? Color.black : .white)
                        .frame(maxWidth: .infinity, minHeight: 40)
                        .background(
                            Capsule()
                                .fill(selected ? RoyalTokens.burnishedGold : RoyalTokens.navyCard)
                        )
                        .overlay(
                            Capsule()
                                .strokeBorder(selected ? Color.white.opacity(0.6) : RoyalTokens.subtleRim, lineWidth: 1.2)
                        )
                }
                .buttonStyle(.plain)
            }
        }
    }

    private func boardCard(_ theme: BoardTheme) -> some View {
        let equipped = coordinator.settings.cosmetics.board == theme
        return Button {
            coordinator.audio.playUITap()
            coordinator.settings.cosmetics.board = theme
        } label: {
            VStack(alignment: .leading, spacing: 8) {
                Image(theme.thumbnailAssetName)
                    .resizable()
                    .scaledToFill()
                    .frame(height: 112)
                    .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))

                Text(theme.title)
                    .font(.system(size: 14, weight: .heavy, design: .rounded))
                    .foregroundStyle(RoyalTokens.champagneText)
                    .lineLimit(1)

                HStack {
                    Text(equipped ? "EQUIPPED" : theme.subtitle)
                        .font(.system(size: 11, weight: equipped ? .black : .semibold, design: .rounded))
                        .foregroundStyle(equipped ? RoyalTokens.burnishedGold : RoyalTokens.champagneText.opacity(0.70))
                        .lineLimit(1)
                    Spacer(minLength: 4)
                    if equipped {
                        Image(systemName: "checkmark.circle.fill")
                            .foregroundStyle(RoyalTokens.burnishedGold)
                    }
                }
            }
            .padding(12)
            .background(
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .fill(RoyalTokens.navyCard)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .strokeBorder(equipped ? RoyalTokens.burnishedGold : RoyalTokens.subtleRim, lineWidth: equipped ? 2.2 : 1)
            )
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(theme.title), \(equipped ? "Equipped" : "Unlocked")")
    }

    private func diceCard(_ theme: DiceTheme) -> some View {
        let equipped = coordinator.settings.cosmetics.dice == theme
        let swatch = diceSwatchColor(for: theme)
        return Button {
            coordinator.audio.playUITap()
            coordinator.settings.cosmetics.dice = theme
        } label: {
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Image(systemName: "die.face.6.fill")
                        .font(.title2)
                        .foregroundStyle(swatch)
                        .frame(width: 42, height: 42)
                        .background(swatch.opacity(0.18), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                    Spacer()
                    if equipped {
                        Image(systemName: "checkmark.circle.fill")
                            .foregroundStyle(RoyalTokens.burnishedGold)
                    }
                }
                Text(theme.title)
                    .font(.system(size: 14, weight: .heavy, design: .rounded))
                    .foregroundStyle(RoyalTokens.champagneText)
                    .lineLimit(2)
                    .multilineTextAlignment(.leading)
                Text(equipped ? "EQUIPPED" : theme.subtitle)
                    .font(.system(size: 11, weight: equipped ? .black : .semibold, design: .rounded))
                    .foregroundStyle(equipped ? RoyalTokens.burnishedGold : RoyalTokens.champagneText.opacity(0.70))
                    .lineLimit(2)
                    .multilineTextAlignment(.leading)
            }
            .padding(14)
            .frame(maxWidth: .infinity, minHeight: 126, alignment: .topLeading)
            .background(
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .fill(RoyalTokens.navyCard)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .strokeBorder(equipped ? RoyalTokens.burnishedGold : RoyalTokens.subtleRim, lineWidth: equipped ? 2.2 : 1)
            )
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(theme.title), \(equipped ? "Equipped" : "Unlocked")")
    }

    private func soldierCard(_ theme: SoldierTheme) -> some View {
        let equipped = coordinator.settings.cosmetics.soldier == theme
        return Button {
            coordinator.audio.playUITap()
            coordinator.settings.cosmetics.soldier = theme
        } label: {
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Image(systemName: soldierSymbol(for: theme))
                        .font(.title3.weight(.bold))
                        .foregroundStyle(RoyalTokens.burnishedGold)
                        .frame(width: 42, height: 42)
                        .background(RoyalTokens.burnishedGold.opacity(0.18), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                    Spacer()
                    if equipped {
                        Image(systemName: "checkmark.circle.fill")
                            .foregroundStyle(RoyalTokens.burnishedGold)
                    }
                }
                Text(theme.title)
                    .font(.system(size: 14, weight: .heavy, design: .rounded))
                    .foregroundStyle(RoyalTokens.champagneText)
                    .lineLimit(2)
                    .multilineTextAlignment(.leading)
                Text(equipped ? "EQUIPPED" : theme.subtitle)
                    .font(.system(size: 11, weight: equipped ? .black : .semibold, design: .rounded))
                    .foregroundStyle(equipped ? RoyalTokens.burnishedGold : RoyalTokens.champagneText.opacity(0.70))
                    .lineLimit(2)
                    .multilineTextAlignment(.leading)
            }
            .padding(14)
            .frame(maxWidth: .infinity, minHeight: 126, alignment: .topLeading)
            .background(
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .fill(RoyalTokens.navyCard)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .strokeBorder(equipped ? RoyalTokens.burnishedGold : RoyalTokens.subtleRim, lineWidth: equipped ? 2.2 : 1)
            )
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(theme.title), \(equipped ? "Equipped" : "Unlocked")")
    }

    private func diceSwatchColor(for theme: DiceTheme) -> Color {
        switch theme {
        case .ivoryPearl: return Color(red: 0.96, green: 0.93, blue: 0.86)
        case .royalGold24K: return RoyalTokens.burnishedGold
        case .moltenObsidian: return Color(red: 0.98, green: 0.48, blue: 0.16)
        case .sapphireCrystal: return Color(red: 0.30, green: 0.62, blue: 1.0)
        case .damascusSteel: return Color(red: 0.78, green: 0.82, blue: 0.88)
        case .emeraldCasino: return Color(red: 0.22, green: 0.82, blue: 0.50)
        }
    }

    private func soldierSymbol(for theme: SoldierTheme) -> String {
        switch theme {
        case .classicPin: return "crown.fill"
        case .armoredKnight: return "shield.lefthalf.filled"
        case .royalCrownJewel: return "seal.fill"
        case .goldenLion: return "shield.checkered"
        case .crystalPrism: return "diamond.fill"
        case .chessKing: return "checkerboard.shield"
        }
    }
}
