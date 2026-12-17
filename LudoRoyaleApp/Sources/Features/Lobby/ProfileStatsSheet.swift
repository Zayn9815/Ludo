import SwiftUI
import LudoCore

/// Offline Ludo Star Player Profile, 8 Vector Royal Avatar Emblems, Level/XP Bar, & Lifetime Variant Statistics modal.
struct ProfileStatsSheet: View {
    @Environment(\.dismiss) private var dismiss

    let coordinator: AppCoordinator
    @State private var editableName: String

    init(coordinator: AppCoordinator) {
        self.coordinator = coordinator
        _editableName = State(initialValue: coordinator.profileStore.profile.displayName)
    }

    var body: some View {
        let profile = coordinator.profileStore.profile

        ZStack {
            LudoStarDamaskBackground()

            VStack(spacing: 0) {
                headerBar
                    .padding(.horizontal, 16)
                    .padding(.top, 14)
                    .padding(.bottom, 10)

                ScrollView(showsIndicators: false) {
                    VStack(spacing: 18) {
                        identityAndEconomyCard(profile: profile)
                        avatarSelectorCard(selected: profile.avatar)
                        lifetimeStatsGrid(stats: profile.stats)
                        variantWinsCard(stats: profile.stats)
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
            Text("ROYAL PROFILE & STATS")
                .font(.system(size: 18, weight: .black, design: .rounded))
                .foregroundStyle(RoyalTokens.softGold)

            Spacer()

            Button {
                coordinator.profileStore.updateDisplayName(editableName)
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

    private func identityAndEconomyCard(profile: OfflinePlayerProfile) -> some View {
        VStack(spacing: 14) {
            HStack(spacing: 14) {
                ZStack {
                    Circle()
                        .fill(
                            LinearGradient(
                                colors: [RoyalTokens.softGold, Color(red: 0.72, green: 0.48, blue: 0.08)],
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            )
                        )
                    Circle()
                        .fill(RoyalTokens.navyElevated)
                        .padding(3.5)
                    Image(systemName: profile.avatar.systemSymbolName)
                        .font(.system(size: 28, weight: .bold))
                        .foregroundStyle(RoyalTokens.softGold)
                }
                .frame(width: 66, height: 66)

                VStack(alignment: .leading, spacing: 6) {
                    HStack {
                        TextField("Player Name", text: $editableName)
                            .font(.system(size: 18, weight: .heavy, design: .rounded))
                            .foregroundStyle(.white)
                            .textInputAutocapitalization(.words)
                            .submitLabel(.done)
                            .onSubmit {
                                coordinator.profileStore.updateDisplayName(editableName)
                            }

                        Image(systemName: "pencil")
                            .font(.caption.weight(.bold))
                            .foregroundStyle(RoyalTokens.softGold.opacity(0.8))
                    }
                    .padding(.horizontal, 10)
                    .padding(.vertical, 6)
                    .background(Color.black.opacity(0.28), in: RoundedRectangle(cornerRadius: 10, style: .continuous))

                    HStack(spacing: 8) {
                        Text("LVL \(profile.level)")
                            .font(.system(size: 11, weight: .black, design: .rounded))
                            .foregroundStyle(Color.black)
                            .padding(.horizontal, 8)
                            .padding(.vertical, 3)
                            .background(RoyalTokens.burnishedGold, in: Capsule())
                            .monospacedDigit()

                        GeometryReader { barGeo in
                            ZStack(alignment: .leading) {
                                Capsule()
                                    .fill(Color.black.opacity(0.38))
                                Capsule()
                                    .fill(
                                        LinearGradient(
                                            colors: [RoyalTokens.startButtonTop, RoyalTokens.burnishedGold],
                                            startPoint: .leading,
                                            endPoint: .trailing
                                        )
                                    )
                                    .frame(width: max(8, barGeo.size.width * profile.levelProgressFraction))
                            }
                        }
                        .frame(height: 9)

                        Text("\(profile.xpIntoCurrentLevel)/\(profile.xpSpanForCurrentLevel) XP")
                            .font(.system(size: 10, weight: .bold, design: .rounded))
                            .foregroundStyle(.white.opacity(0.8))
                            .monospacedDigit()
                    }
                }
            }

            HStack(spacing: 12) {
                currencyPill(
                    symbol: "circle.hexagongrid.fill",
                    tint: RoyalTokens.burnishedGold,
                    label: "COINS",
                    amount: profile.coins
                )
                currencyPill(
                    symbol: "diamond.fill",
                    tint: Color(red: 0.34, green: 0.86, blue: 1.0),
                    label: "GEMS",
                    amount: profile.gems
                )
            }
        }
        .padding(16)
        .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(RoyalTokens.navyCard))
        .overlay(
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .strokeBorder(RoyalTokens.burnishedGold.opacity(0.55), lineWidth: 1.5)
        )
    }

    private func currencyPill(symbol: String, tint: Color, label: String, amount: Int) -> some View {
        HStack(spacing: 8) {
            Image(systemName: symbol)
                .font(.system(size: 16, weight: .bold))
                .foregroundStyle(tint)
            VStack(alignment: .leading, spacing: 1) {
                Text(label)
                    .font(.system(size: 10, weight: .bold, design: .rounded))
                    .foregroundStyle(.white.opacity(0.68))
                Text("\(amount)")
                    .font(.system(size: 15, weight: .black, design: .rounded))
                    .foregroundStyle(.white)
                    .monospacedDigit()
            }
            Spacer()
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 9)
        .background(Color.black.opacity(0.28), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
    }

    private func avatarSelectorCard(selected: RoyalAvatarEmblem) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("CHOOSE ROYAL EMBLEM")
                .font(.system(size: 12, weight: .black, design: .rounded))
                .foregroundStyle(RoyalTokens.softGold)

            LazyVGrid(
                columns: Array(repeating: GridItem(.flexible(), spacing: 10), count: 4),
                spacing: 10
            ) {
                ForEach(RoyalAvatarEmblem.allCases) { emblem in
                    let isSelected = (emblem == selected)
                    Button {
                        coordinator.audio.playUITap()
                        coordinator.profileStore.selectAvatar(emblem)
                    } label: {
                        VStack(spacing: 5) {
                            Image(systemName: emblem.systemSymbolName)
                                .font(.system(size: 22, weight: .bold))
                                .foregroundStyle(isSelected ? Color.black : RoyalTokens.softGold)
                                .frame(width: 48, height: 48)
                                .background(
                                    Circle()
                                        .fill(isSelected ? RoyalTokens.burnishedGold : RoyalTokens.navyElevated)
                                )
                                .overlay(
                                    Circle()
                                        .strokeBorder(
                                            isSelected ? Color.white : RoyalTokens.subtleRim,
                                            lineWidth: isSelected ? 2 : 1
                                        )
                                )

                            Text(emblem.title)
                                .font(.system(size: 10, weight: .bold, design: .rounded))
                                .foregroundStyle(isSelected ? RoyalTokens.softGold : .white.opacity(0.75))
                                .lineLimit(1)
                        }
                        .frame(maxWidth: .infinity, minHeight: 72)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("\(emblem.title)\(isSelected ? ", selected" : "")")
                }
            }
        }
        .padding(16)
        .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(RoyalTokens.navyCard))
        .overlay(
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .strokeBorder(RoyalTokens.subtleRim, lineWidth: 1.2)
        )
    }

    private func lifetimeStatsGrid(stats: OfflineLifetimeStats) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("LIFETIME CAREER STATS")
                .font(.system(size: 12, weight: .black, design: .rounded))
                .foregroundStyle(RoyalTokens.softGold)

            LazyVGrid(
                columns: [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10)],
                spacing: 10
            ) {
                statTile(title: "MATCHES", value: "\(stats.matchesPlayed)", icon: "flag.2.crossed.fill")
                statTile(title: "WINS", value: "\(stats.totalWins)", icon: "trophy.fill")
                statTile(title: "WIN RATE", value: "\(stats.winRatePercent)%", icon: "chart.line.uptrend.xyaxis")
                statTile(title: "STREAK", value: "\(stats.currentWinStreak)", icon: "flame.fill")
                statTile(title: "CAPTURES", value: "\(stats.totalCaptures)", icon: "scope")
                statTile(title: "CROWNS", value: "\(stats.totalCrowns)", icon: "crown.fill")
            }
        }
        .padding(16)
        .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(RoyalTokens.navyCard))
        .overlay(
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .strokeBorder(RoyalTokens.subtleRim, lineWidth: 1.2)
        )
    }

    private func statTile(title: String, value: String, icon: String) -> some View {
        VStack(spacing: 4) {
            Image(systemName: icon)
                .font(.system(size: 14, weight: .bold))
                .foregroundStyle(RoyalTokens.burnishedGold)
            Text(value)
                .font(.system(size: 18, weight: .black, design: .rounded))
                .foregroundStyle(.white)
                .monospacedDigit()
            Text(title)
                .font(.system(size: 9, weight: .heavy, design: .rounded))
                .foregroundStyle(.white.opacity(0.68))
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 10)
        .background(Color.black.opacity(0.24), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
    }

    private func variantWinsCard(stats: OfflineLifetimeStats) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("WINS BY VARIATION")
                .font(.system(size: 12, weight: .black, design: .rounded))
                .foregroundStyle(RoyalTokens.softGold)

            ForEach(RuleVariant.allCases) { variant in
                HStack {
                    Text(variant.badgeLabel)
                        .font(.system(size: 13, weight: .heavy, design: .rounded))
                        .foregroundStyle(.white)
                    Spacer()
                    Text("\(stats.wins(for: variant)) Wins")
                        .font(.system(size: 13, weight: .black, design: .rounded))
                        .foregroundStyle(RoyalTokens.softGold)
                        .monospacedDigit()
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 9)
                .background(Color.black.opacity(0.24), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
            }
        }
        .padding(16)
        .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(RoyalTokens.navyCard))
        .overlay(
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .strokeBorder(RoyalTokens.subtleRim, lineWidth: 1.2)
        )
    }
}
