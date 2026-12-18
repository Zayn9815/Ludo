import SwiftUI
import LudoCore

/// Brand-new Ornate Royal Player Profile Modal (Painted Lion King portrait, League crest, VIP badges,
/// editable display name, Undo Card inventory, and lifetime career statistics).
struct ProfileStatsSheet: View {
    @Environment(\.dismiss) private var dismiss

    let coordinator: AppCoordinator
    @State private var draftName: String = ""

    var body: some View {
        let profile = coordinator.profileStore.profile

        ArcadeModalShell(
            title: "ROYAL PROFILE",
            subtitle: "\(profile.league.title.uppercased()) LEAGUE • \(profile.trophies) TROPHIES",
            onClose: {
                coordinator.audio.playUITap()
                dismiss()
            }
        ) {
            ScrollView(showsIndicators: false) {
                VStack(spacing: 14) {
                    // Hero Painted Portrait + Level + Name Editor
                    ArcadeVelvetCard(borderWidth: 2.2, cornerRadius: 22, shineEnabled: true) {
                        VStack(spacing: 12) {
                            ZStack(alignment: .bottom) {
                                ZStack {
                                    Circle()
                                        .fill(ArcadePalette.goldBorderGradient)
                                    Image(profile.avatar.paintedAssetName ?? "arcade_avatar_lion")
                                        .resizable()
                                        .scaledToFill()
                                        .padding(4)
                                        .clipShape(Circle())
                                }
                                .frame(width: 96, height: 96)

                                Text("LEVEL \(profile.level)")
                                    .font(ArcadeFont.extraBold(10))
                                    .foregroundStyle(Color.black)
                                    .padding(.horizontal, 10)
                                    .padding(.vertical, 3)
                                    .background(ArcadePalette.goldBright, in: Capsule())
                                    .offset(y: 6)
                            }

                            HStack(spacing: 8) {
                                TextField("Display Name", text: $draftName)
                                    .font(ArcadeFont.extraBold(15))
                                    .foregroundStyle(.white)
                                    .padding(.horizontal, 12)
                                    .padding(.vertical, 8)
                                    .background(ArcadePalette.plumDeepest, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                                    .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(ArcadePalette.goldBright.opacity(0.6), lineWidth: 1.2))

                                ArcadeButton3D(
                                    title: "SAVE",
                                    ramp: ArcadePalette.emeraldButton,
                                    height: 38,
                                    cornerRadius: 12,
                                    shineEnabled: false,
                                    fontSize: 13
                                ) {
                                    coordinator.audio.playUITap()
                                    coordinator.profileStore.updateDisplayName(draftName)
                                }
                                .frame(width: 82)
                            }

                            // Economy & Undo Inventory Strip
                            HStack(spacing: 8) {
                                miniStatBadge(title: "COINS", value: profile.coins.formatted(), color: ArcadePalette.goldBright)
                                miniStatBadge(title: "GEMS", value: profile.gems.formatted(), color: ArcadePalette.skyButton.top)
                                miniStatBadge(title: "SHARDS", value: "\(profile.fusionShards)", color: ArcadePalette.amethystButton.top)
                            }

                            HStack(spacing: 8) {
                                miniStatBadge(title: "UNDO", value: "\(profile.normalUndoCards)", color: ArcadePalette.skyButton.top)
                                miniStatBadge(title: "HIGH 4-6", value: "\(profile.highUndoCards)", color: ArcadePalette.goldBright)
                                miniStatBadge(title: "LOW 1-3", value: "\(profile.lowUndoCards)", color: ArcadePalette.amethystButton.top)
                            }
                        }
                        .padding(16)
                    }

                    // Career Stats Grid
                    ArcadeVelvetCard(borderWidth: 1.6, cornerRadius: 20) {
                        VStack(alignment: .leading, spacing: 10) {
                            Text("CAREER STATISTICS")
                                .font(ArcadeFont.extraBold(11))
                                .foregroundStyle(ArcadePalette.goldLight)
                                .tracking(1.0)

                            LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 10) {
                                statTile(label: "MATCHES", value: "\(profile.stats.matchesPlayed)")
                                statTile(label: "VICTORIES", value: "\(profile.stats.totalWins)")
                                statTile(label: "WIN RATE", value: "\(profile.stats.winRatePercent)%")
                                statTile(label: "BEST STREAK", value: "\(profile.stats.bestWinStreak)")
                                statTile(label: "CAPTURES", value: "\(profile.stats.totalCaptures)")
                                statTile(label: "HOME CROWNS", value: "\(profile.stats.totalCrowns)")
                            }
                        }
                        .padding(14)
                    }
                }
                .padding(.horizontal, 16)
                .padding(.bottom, 26)
            }
        }
        .onAppear {
            draftName = coordinator.profileStore.profile.displayName
        }
    }

    private func miniStatBadge(title: String, value: String, color: Color) -> some View {
        VStack(spacing: 2) {
            Text(title)
                .font(ArcadeFont.bold(8.5))
                .foregroundStyle(.white.opacity(0.68))
            Text(value)
                .font(ArcadeFont.extraBold(13))
                .foregroundStyle(color)
                .monospacedDigit()
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 6)
        .background(ArcadePalette.plumDeepest.opacity(0.75), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
    }

    private func statTile(label: String, value: String) -> some View {
        VStack(spacing: 3) {
            Text(value)
                .font(ArcadeFont.display(22))
                .foregroundStyle(ArcadePalette.goldBright)
            Text(label)
                .font(ArcadeFont.bold(10))
                .foregroundStyle(.white.opacity(0.8))
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 10)
        .background(ArcadePalette.plumDeepest.opacity(0.72), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(ArcadePalette.subtleRim, lineWidth: 1))
    }
}
