import SwiftUI
import LudoCore

/// Offline Collection Vault — all 6 Boards, 6 Dices, and 6 Sculpted Soldiers unlocked from launch.
/// Uses solid CPU-generated 512x512 thumbnails with zero blur/shadows in scrolling rows (120fps safe).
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
                    .frame(height: 120)
                    .clipShape(RoundedRectangle(cornerRadius: RoyalTokens.Radius.inner, style: .continuous))

                Text(theme.title)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(RoyalTokens.champagneText)
                    .lineLimit(1)

                HStack {
                    Text(theme.subtitle)
                        .font(.caption2)
                        .foregroundStyle(RoyalTokens.champagneText.opacity(0.68))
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
    }

    private func diceCard(_ theme: DiceTheme) -> some View {
        let equipped = coordinator.settings.cosmetics.dice == theme
        return Button {
            coordinator.audio.playUITap()
            coordinator.settings.cosmetics.dice = theme
        } label: {
            VStack(alignment: .leading, spacing: RoyalTokens.Spacing.sm) {
                HStack {
                    Image(systemName: "die.face.6.fill")
                        .font(.title)
                        .foregroundStyle(RoyalTokens.softGold)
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
                Text(theme.subtitle)
                    .font(.caption2)
                    .foregroundStyle(RoyalTokens.champagneText.opacity(0.68))
                    .lineLimit(2)
            }
            .padding(RoyalTokens.Spacing.lg)
            .frame(maxWidth: .infinity, minHeight: 118, alignment: .topLeading)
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
    }

    private func soldierCard(_ theme: SoldierTheme) -> some View {
        let equipped = coordinator.settings.cosmetics.soldier == theme
        return Button {
            coordinator.audio.playUITap()
            coordinator.settings.cosmetics.soldier = theme
        } label: {
            VStack(alignment: .leading, spacing: RoyalTokens.Spacing.sm) {
                HStack {
                    Image(systemName: "crown.fill")
                        .font(.title2)
                        .foregroundStyle(RoyalTokens.burnishedGold)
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
                Text(theme.subtitle)
                    .font(.caption2)
                    .foregroundStyle(RoyalTokens.champagneText.opacity(0.68))
                    .lineLimit(2)
            }
            .padding(RoyalTokens.Spacing.lg)
            .frame(maxWidth: .infinity, minHeight: 118, alignment: .topLeading)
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
    }
}
