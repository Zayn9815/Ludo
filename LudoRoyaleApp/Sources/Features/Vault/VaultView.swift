import SwiftUI
import LudoCore

/// Offline Collection Vault — all 6 Boards, 6 Dices, and 6 Sculpted Soldiers unlocked from launch,
/// pairing a live 3D RealityKit turntable preview with crisp, blur-free 120fps scrolling cards.
struct VaultView: View {
    @Environment(\.dismiss) private var dismiss

    enum Category: String, CaseIterable, Identifiable {
        case boards = "Boards"
        case dices = "Dices"
        case soldiers = "Soldiers"
        var id: String { rawValue }
    }

    let coordinator: AppCoordinator
    @State private var selectedCategory: Category = .boards

    var body: some View {
        NavigationStack {
            VStack(spacing: RoyalTokens.Spacing.md) {
                VaultPreview3DView(
                    category: selectedCategory,
                    cosmetics: coordinator.settings.cosmetics
                )
                .padding(.horizontal, RoyalTokens.Spacing.lg)
                .padding(.top, RoyalTokens.Spacing.xs)

                Picker("Category", selection: $selectedCategory) {
                    ForEach(Category.allCases) { category in
                        Text(category.rawValue).tag(category)
                    }
                }
                .pickerStyle(.segmented)
                .padding(.horizontal, RoyalTokens.Spacing.lg)

                ScrollView {
                    LazyVGrid(
                        columns: [
                            GridItem(.flexible(), spacing: RoyalTokens.Spacing.md),
                            GridItem(.flexible(), spacing: RoyalTokens.Spacing.md)
                        ],
                        spacing: RoyalTokens.Spacing.md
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
                    .padding(.horizontal, RoyalTokens.Spacing.lg)
                    .padding(.bottom, RoyalTokens.Spacing.xxl)
                }
            }
            .background(RoyalTokens.midnightBackdrop.ignoresSafeArea())
            .navigationTitle("Collection Vault")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
        }
        .preferredColorScheme(.dark)
    }

    private func boardCard(_ theme: BoardTheme) -> some View {
        let equipped = coordinator.settings.cosmetics.board == theme
        return Button {
            coordinator.audio.playUITap()
            coordinator.settings.cosmetics.board = theme
        } label: {
            VStack(alignment: .leading, spacing: RoyalTokens.Spacing.sm) {
                Image(theme.thumbnailAssetName)
                    .resizable()
                    .scaledToFill()
                    .frame(height: 112)
                    .clipShape(RoundedRectangle(cornerRadius: RoyalTokens.Radius.inner, style: .continuous))

                Text(theme.title)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(RoyalTokens.champagneText)
                    .lineLimit(1)

                HStack {
                    Text(equipped ? "Equipped" : theme.subtitle)
                        .font(.caption2.weight(equipped ? .semibold : .regular))
                        .foregroundStyle(equipped ? RoyalTokens.burnishedGold : RoyalTokens.champagneText.opacity(0.68))
                        .lineLimit(1)
                    Spacer(minLength: 4)
                    if equipped {
                        Image(systemName: "checkmark.circle.fill")
                            .foregroundStyle(RoyalTokens.burnishedGold)
                    }
                }
            }
            .padding(RoyalTokens.Spacing.md)
            .background(
                RoundedRectangle(cornerRadius: RoyalTokens.Radius.card, style: .continuous)
                    .fill(RoyalTokens.navyCard)
            )
            .overlay(
                RoundedRectangle(cornerRadius: RoyalTokens.Radius.card, style: .continuous)
                    .strokeBorder(equipped ? RoyalTokens.burnishedGold : RoyalTokens.subtleRim, lineWidth: equipped ? 2 : 1)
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
            VStack(alignment: .leading, spacing: RoyalTokens.Spacing.sm) {
                HStack {
                    Image(systemName: "die.face.6.fill")
                        .font(.title2)
                        .foregroundStyle(swatch)
                        .frame(width: 40, height: 40)
                        .background(swatch.opacity(0.16), in: RoundedRectangle(cornerRadius: RoyalTokens.Radius.chip, style: .continuous))
                    Spacer()
                    if equipped {
                        Image(systemName: "checkmark.circle.fill")
                            .foregroundStyle(RoyalTokens.burnishedGold)
                    }
                }
                Text(theme.title)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(RoyalTokens.champagneText)
                    .lineLimit(2)
                    .multilineTextAlignment(.leading)
                Text(equipped ? "Equipped" : theme.subtitle)
                    .font(.caption2.weight(equipped ? .semibold : .regular))
                    .foregroundStyle(equipped ? RoyalTokens.burnishedGold : RoyalTokens.champagneText.opacity(0.68))
                    .lineLimit(2)
                    .multilineTextAlignment(.leading)
            }
            .padding(RoyalTokens.Spacing.lg)
            .frame(maxWidth: .infinity, minHeight: 124, alignment: .topLeading)
            .background(
                RoundedRectangle(cornerRadius: RoyalTokens.Radius.card, style: .continuous)
                    .fill(RoyalTokens.navyCard)
            )
            .overlay(
                RoundedRectangle(cornerRadius: RoyalTokens.Radius.card, style: .continuous)
                    .strokeBorder(equipped ? RoyalTokens.burnishedGold : RoyalTokens.subtleRim, lineWidth: equipped ? 2 : 1)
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
            VStack(alignment: .leading, spacing: RoyalTokens.Spacing.sm) {
                HStack {
                    Image(systemName: soldierSymbol(for: theme))
                        .font(.title3.weight(.semibold))
                        .foregroundStyle(RoyalTokens.burnishedGold)
                        .frame(width: 40, height: 40)
                        .background(RoyalTokens.burnishedGold.opacity(0.16), in: RoundedRectangle(cornerRadius: RoyalTokens.Radius.chip, style: .continuous))
                    Spacer()
                    if equipped {
                        Image(systemName: "checkmark.circle.fill")
                            .foregroundStyle(RoyalTokens.burnishedGold)
                    }
                }
                Text(theme.title)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(RoyalTokens.champagneText)
                    .lineLimit(2)
                    .multilineTextAlignment(.leading)
                Text(equipped ? "Equipped" : theme.subtitle)
                    .font(.caption2.weight(equipped ? .semibold : .regular))
                    .foregroundStyle(equipped ? RoyalTokens.burnishedGold : RoyalTokens.champagneText.opacity(0.68))
                    .lineLimit(2)
                    .multilineTextAlignment(.leading)
            }
            .padding(RoyalTokens.Spacing.lg)
            .frame(maxWidth: .infinity, minHeight: 124, alignment: .topLeading)
            .background(
                RoundedRectangle(cornerRadius: RoyalTokens.Radius.card, style: .continuous)
                    .fill(RoyalTokens.navyCard)
            )
            .overlay(
                RoundedRectangle(cornerRadius: RoyalTokens.Radius.card, style: .continuous)
                    .strokeBorder(equipped ? RoyalTokens.burnishedGold : RoyalTokens.subtleRim, lineWidth: equipped ? 2 : 1)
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
        case .classicPin: return "mappin.circle.fill"
        case .armoredKnight: return "shield.lefthalf.filled"
        case .royalCrownJewel: return "crown.fill"
        case .goldenLion: return "seal.fill"
        case .crystalPrism: return "diamond.fill"
        case .chessKing: return "checkerboard.shield"
        }
    }
}
