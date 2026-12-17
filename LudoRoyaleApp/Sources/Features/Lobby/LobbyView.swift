import SwiftUI
import LudoCore

/// Authentic Ludo Star Royal Lobby featuring:
/// - Top Player Profile Bar (Royal Avatar emblem, Display Name, Level/XP bar, Offline Coins & Gems, Stats, Logs, & Settings)
/// - One-tap Resume Saved Match card
/// - 2x2 Glossy Beveled Ludo Star Mode Cards (**VS COMPUTER**, **PASS N PLAY**, **TEAM UP 2v2**, **COLLECTION VAULT**).
struct LobbyView: View {
    let coordinator: AppCoordinator

    var body: some View {
        let profile = coordinator.profileStore.profile

        ZStack {
            LudoStarDamaskBackground()

            VStack(spacing: 0) {
                topProfileBar(profile: profile)
                    .padding(.horizontal, 14)
                    .padding(.top, 8)

                ScrollView(showsIndicators: false) {
                    VStack(spacing: 18) {
                        heroCrest

                        if AppLogger.shared.hasUnreadCrashOrError {
                            crashAlertBanner
                        }

                        if let saved = coordinator.settings.savedMatchSummary {
                            resumeMatchCard(saved)
                        }

                        // Authentic Ludo Star 2x2 Glossy Game Mode Cards
                        LazyVGrid(
                            columns: [
                                GridItem(.flexible(), spacing: 14),
                                GridItem(.flexible(), spacing: 14)
                            ],
                            spacing: 14
                        ) {
                            ludoGameTile(
                                title: "VS COMPUTER",
                                subtitle: "Solo vs Smart AI",
                                gradient: [Color(red: 0.16, green: 0.60, blue: 0.96), Color(red: 0.07, green: 0.34, blue: 0.75)],
                                systemIcon: "cpu.fill"
                            ) {
                                coordinator.audio.playUITap()
                                coordinator.presentedSheet = .matchSetup(.vsBots, .classic)
                            }

                            ludoGameTile(
                                title: "PASS N PLAY",
                                subtitle: "2P • 3P • 4P Friends",
                                gradient: [Color(red: 0.18, green: 0.78, blue: 0.24), Color(red: 0.07, green: 0.50, blue: 0.14)],
                                systemIcon: "person.2.fill"
                            ) {
                                coordinator.audio.playUITap()
                                coordinator.presentedSheet = .matchSetup(.passAndPlay, .classic)
                            }

                            ludoGameTile(
                                title: "TEAM UP 2v2",
                                subtitle: "Diagonal Partners",
                                gradient: [Color(red: 0.94, green: 0.28, blue: 0.20), Color(red: 0.68, green: 0.11, blue: 0.10)],
                                systemIcon: "person.3.fill"
                            ) {
                                coordinator.audio.playUITap()
                                coordinator.presentedSheet = .matchSetup(.teamUp2v2, .classic)
                            }

                            ludoGameTile(
                                title: "COLLECTION VAULT",
                                subtitle: "\(coordinator.settings.cosmetics.board.title)",
                                gradient: [Color(red: 0.95, green: 0.68, blue: 0.12), Color(red: 0.72, green: 0.42, blue: 0.05)],
                                systemIcon: "crown.fill"
                            ) {
                                coordinator.audio.playUITap()
                                coordinator.presentedSheet = .vault
                            }
                        }

                        equippedLoadoutStrip
                    }
                    .padding(.horizontal, 16)
                    .padding(.top, 12)
                    .padding(.bottom, 32)
                }
            }
        }
    }

    // MARK: - Top Player Profile Bar

    private func topProfileBar(profile: OfflinePlayerProfile) -> some View {
        VStack(spacing: 8) {
            HStack(spacing: 10) {
                Button {
                    coordinator.audio.playUITap()
                    coordinator.presentedSheet = .profile
                } label: {
                    HStack(spacing: 9) {
                        ZStack {
                            Circle()
                                .fill(
                                    LinearGradient(
                                        colors: [RoyalTokens.softGold, Color(red: 0.74, green: 0.50, blue: 0.10)],
                                        startPoint: .topLeading,
                                        endPoint: .bottomTrailing
                                    )
                                )
                            Circle()
                                .fill(RoyalTokens.navyCard)
                                .padding(2.5)
                            Image(systemName: profile.avatar.systemSymbolName)
                                .font(.system(size: 18, weight: .bold))
                                .foregroundStyle(RoyalTokens.softGold)
                        }
                        .frame(width: 44, height: 44)

                        VStack(alignment: .leading, spacing: 3) {
                            HStack(spacing: 5) {
                                Text(profile.displayName)
                                    .font(.system(size: 14, weight: .black, design: .rounded))
                                    .foregroundStyle(.white)
                                    .lineLimit(1)

                                Text("LV.\(profile.level)")
                                    .font(.system(size: 10, weight: .black, design: .rounded))
                                    .foregroundStyle(Color.black)
                                    .padding(.horizontal, 6)
                                    .padding(.vertical, 1.5)
                                    .background(RoyalTokens.burnishedGold, in: Capsule())
                                    .monospacedDigit()
                            }

                            ZStack(alignment: .leading) {
                                Capsule()
                                    .fill(Color.black.opacity(0.45))
                                    .frame(width: 96, height: 6)
                                Capsule()
                                    .fill(RoyalTokens.startButtonTop)
                                    .frame(width: max(8, 96 * profile.levelProgressFraction), height: 6)
                            }
                        }
                    }
                    .padding(.trailing, 10)
                    .padding(.vertical, 3)
                    .padding(.leading, 3)
                    .background(Color.black.opacity(0.34), in: Capsule())
                    .overlay(Capsule().strokeBorder(RoyalTokens.burnishedGold.opacity(0.48), lineWidth: 1.2))
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Player Profile: \(profile.displayName), Level \(profile.level)")

                Spacer(minLength: 4)

                LudoStarTopSquareButton(
                    systemName: "chart.bar.fill",
                    accessibilityTitle: "Player Stats"
                ) {
                    coordinator.audio.playUITap()
                    coordinator.presentedSheet = .profile
                }

                LudoStarTopSquareButton(
                    systemName: "doc.text.magnifyingglass",
                    badgeAlert: AppLogger.shared.hasUnreadCrashOrError,
                    accessibilityTitle: "Diagnostic and Crash Logs"
                ) {
                    coordinator.audio.playUITap()
                    coordinator.presentedSheet = .logs
                }

                LudoStarTopSquareButton(
                    systemName: "gearshape.fill",
                    accessibilityTitle: "Settings"
                ) {
                    coordinator.audio.playUITap()
                    coordinator.presentedSheet = .settings(inMatch: false)
                }
            }

            // Offline Coins & Gems Strip
            HStack(spacing: 10) {
                miniBalanceCapsule(
                    icon: "circle.hexagongrid.fill",
                    tint: RoyalTokens.burnishedGold,
                    value: profile.coins,
                    label: "Coins"
                )
                miniBalanceCapsule(
                    icon: "diamond.fill",
                    tint: Color(red: 0.34, green: 0.86, blue: 1.0),
                    value: profile.gems,
                    label: "Gems"
                )
                Spacer()
            }
        }
    }

    private func miniBalanceCapsule(icon: String, tint: Color, value: Int, label: String) -> some View {
        Button {
            coordinator.audio.playUITap()
            coordinator.presentedSheet = .profile
        } label: {
            HStack(spacing: 6) {
                Image(systemName: icon)
                    .font(.system(size: 13, weight: .bold))
                    .foregroundStyle(tint)
                Text("\(value)")
                    .font(.system(size: 13, weight: .black, design: .rounded))
                    .foregroundStyle(.white)
                    .monospacedDigit()
            }
            .padding(.horizontal, 11)
            .padding(.vertical, 5)
            .background(Color.black.opacity(0.32), in: Capsule())
            .overlay(Capsule().strokeBorder(RoyalTokens.subtleRim, lineWidth: 1))
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(value) \(label)")
    }

    private var heroCrest: some View {
        VStack(spacing: 6) {
            ZStack {
                HStack(spacing: -10) {
                    LudoStarCrownTokenBadge(seat: .green, size: 38)
                        .offset(y: 8)
                    Image("crown_emblem")
                        .resizable()
                        .scaledToFit()
                        .frame(width: 80, height: 80)
                        .zIndex(1)
                    LudoStarCrownTokenBadge(seat: .yellow, size: 38)
                        .offset(y: 8)
                }
            }

            Text("LUDO ROYALE")
                .font(.system(size: 27, weight: .black, design: .rounded))
                .foregroundStyle(
                    LinearGradient(
                        colors: [Color.white, RoyalTokens.softGold, RoyalTokens.burnishedGold],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                )
                .shadow(color: .black.opacity(0.55), radius: 2, x: 0, y: 2)

            Text("CLASSIC • QUICK • ARROW • MASTER")
                .font(.system(size: 11, weight: .heavy, design: .rounded))
                .foregroundStyle(RoyalTokens.softGold.opacity(0.86))
                .tracking(0.8)
        }
        .padding(.top, 2)
    }

    private var crashAlertBanner: some View {
        Button {
            coordinator.audio.playUITap()
            coordinator.presentedSheet = .logs
        } label: {
            HStack(spacing: 10) {
                Image(systemName: "exclamationmark.triangle.fill")
                    .font(.title3)
                    .foregroundStyle(RoyalTokens.warningAmber)
                VStack(alignment: .leading, spacing: 2) {
                    Text("Diagnostic / Crash Report Captured")
                        .font(.system(size: 14, weight: .bold, design: .rounded))
                        .foregroundStyle(.white)
                    Text("Tap to view & copy full log for Antigravity")
                        .font(.system(size: 12, weight: .medium, design: .rounded))
                        .foregroundStyle(.white.opacity(0.8))
                }
                Spacer()
                Image(systemName: "chevron.right")
                    .foregroundStyle(.white.opacity(0.7))
            }
            .padding(14)
            .background(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .fill(Color(red: 0.44, green: 0.14, blue: 0.16))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .strokeBorder(RoyalTokens.warningAmber, lineWidth: 1.5)
            )
        }
        .buttonStyle(.plain)
    }

    private func resumeMatchCard(_ saved: MatchState) -> some View {
        let activeName = saved.config.seatConfig(for: saved.activeSeat)?.name ?? saved.activeSeat.defaultName
        return VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("SAVED MATCH IN PROGRESS")
                    .font(.system(size: 11, weight: .black, design: .rounded))
                    .foregroundStyle(RoyalTokens.softGold)
                Spacer()
                Text("TURN \(saved.turnNumber)")
                    .font(.system(size: 11, weight: .heavy, design: .rounded))
                    .foregroundStyle(.white.opacity(0.78))
                    .monospacedDigit()
            }

            Text("\(saved.config.variant.title) • \(activeName)'s Turn (\(saved.config.activeSeats.count)P)")
                .font(.system(size: 16, weight: .bold, design: .rounded))
                .foregroundStyle(.white)

            HStack(spacing: 10) {
                Button {
                    coordinator.audio.playUITap()
                    coordinator.resumeSavedMatch()
                } label: {
                    Text("RESUME MATCH")
                        .font(.system(size: 15, weight: .black, design: .rounded))
                        .foregroundStyle(.white)
                        .shadow(color: .black.opacity(0.45), radius: 1, x: 0, y: 1.5)
                        .frame(maxWidth: .infinity, minHeight: 46)
                        .background(
                            Capsule()
                                .fill(
                                    LinearGradient(
                                        colors: [RoyalTokens.startButtonTop, RoyalTokens.startButtonBottom],
                                        startPoint: .top,
                                        endPoint: .bottom
                                    )
                                )
                        )
                        .overlay(
                            Capsule()
                                .strokeBorder(RoyalTokens.burnishedGold, lineWidth: 2.5)
                        )
                }
                .buttonStyle(.plain)

                Button {
                    coordinator.audio.playUITap()
                    coordinator.settings.clearSavedMatch()
                } label: {
                    Image(systemName: "trash.fill")
                        .font(.body.weight(.bold))
                        .foregroundStyle(.white)
                        .frame(width: 46, height: 46)
                        .background(Color.white.opacity(0.14), in: Circle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Discard Saved Match")
            }
        }
        .padding(16)
        .background(
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .fill(RoyalTokens.navyCard)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .strokeBorder(RoyalTokens.burnishedGold, lineWidth: 2)
        )
        .shadow(color: .black.opacity(0.4), radius: 4, x: 0, y: 3)
    }

    private func ludoGameTile(
        title: String,
        subtitle: String,
        gradient: [Color],
        systemIcon: String,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            VStack(spacing: 10) {
                ZStack {
                    Circle()
                        .fill(Color.black.opacity(0.22))
                        .frame(width: 54, height: 54)
                    Image(systemName: systemIcon)
                        .font(.system(size: 24, weight: .bold))
                        .foregroundStyle(.white)
                        .shadow(color: .black.opacity(0.35), radius: 1, x: 0, y: 1.5)
                }

                VStack(spacing: 3) {
                    Text(title)
                        .font(.system(size: 15, weight: .black, design: .rounded))
                        .foregroundStyle(.white)
                        .shadow(color: .black.opacity(0.45), radius: 1, x: 0, y: 1.5)
                        .multilineTextAlignment(.center)

                    Text(subtitle)
                        .font(.system(size: 11, weight: .bold, design: .rounded))
                        .foregroundStyle(.white.opacity(0.90))
                        .multilineTextAlignment(.center)
                        .lineLimit(1)
                }
            }
            .padding(.vertical, 18)
            .padding(.horizontal, 10)
            .frame(maxWidth: .infinity, minHeight: 140)
            .background(
                ZStack(alignment: .top) {
                    RoundedRectangle(cornerRadius: 20, style: .continuous)
                        .fill(
                            LinearGradient(
                                colors: gradient,
                                startPoint: .top,
                                endPoint: .bottom
                            )
                        )
                    RoundedRectangle(cornerRadius: 18, style: .continuous)
                        .fill(Color.white.opacity(0.16))
                        .frame(height: 44)
                        .padding(3)
                }
            )
            .overlay(
                RoundedRectangle(cornerRadius: 20, style: .continuous)
                    .strokeBorder(
                        LinearGradient(
                            colors: [RoyalTokens.softGold, Color(red: 0.76, green: 0.52, blue: 0.12)],
                            startPoint: .top,
                            endPoint: .bottom
                        ),
                        lineWidth: 2.5
                    )
            )
            .shadow(color: .black.opacity(0.45), radius: 4, x: 0, y: 4)
        }
        .buttonStyle(.plain)
    }

    private var equippedLoadoutStrip: some View {
        Button {
            coordinator.audio.playUITap()
            coordinator.presentedSheet = .vault
        } label: {
            HStack(spacing: 12) {
                Image(coordinator.settings.cosmetics.board.thumbnailAssetName)
                    .resizable()
                    .scaledToFill()
                    .frame(width: 50, height: 50)
                    .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .strokeBorder(RoyalTokens.burnishedGold, lineWidth: 1.5)
                    )

                VStack(alignment: .leading, spacing: 3) {
                    Text("EQUIPPED TABLETOP LOADOUT")
                        .font(.system(size: 11, weight: .black, design: .rounded))
                        .foregroundStyle(RoyalTokens.softGold)
                    Text("\(coordinator.settings.cosmetics.board.title) • \(coordinator.settings.cosmetics.dice.title) • \(coordinator.settings.cosmetics.soldier.title)")
                        .font(.system(size: 12, weight: .semibold, design: .rounded))
                        .foregroundStyle(.white.opacity(0.88))
                        .lineLimit(1)
                }

                Spacer()

                Image(systemName: "chevron.right")
                    .font(.subheadline.weight(.bold))
                    .foregroundStyle(RoyalTokens.softGold)
            }
            .padding(12)
            .background(
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .fill(RoyalTokens.navyCard)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .strokeBorder(RoyalTokens.burnishedGold.opacity(0.45), lineWidth: 1.5)
            )
        }
        .buttonStyle(.plain)
    }
}
