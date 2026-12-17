import SwiftUI
import LudoCore

/// Rich Ludo Star plum-damask & burnished-gold Royal Lobby featuring glossy game-card tiles,
/// one-tap Resume Match banner, Vault access, Settings, and 1-tap Diagnostic & Crash Log viewer.
struct LobbyView: View {
    let coordinator: AppCoordinator

    var body: some View {
        ZStack {
            LudoStarDamaskBackground()

            VStack(spacing: 0) {
                topBar
                    .padding(.horizontal, 16)
                    .padding(.top, 8)

                ScrollView(showsIndicators: false) {
                    VStack(spacing: 20) {
                        heroCrest

                        if AppLogger.shared.hasUnreadCrashOrError {
                            crashAlertBanner
                        }

                        if let saved = coordinator.settings.savedMatchSummary {
                            resumeMatchCard(saved)
                        }

                        // Authentic Ludo Star Big 2x2 Glossy Game Mode Tiles
                        LazyVGrid(
                            columns: [
                                GridItem(.flexible(), spacing: 14),
                                GridItem(.flexible(), spacing: 14)
                            ],
                            spacing: 14
                        ) {
                            ludoGameTile(
                                title: "PLAY OFFLINE",
                                subtitle: "2P • 3P • 4P Pass & Play",
                                gradient: [Color(red: 0.18, green: 0.78, blue: 0.24), Color(red: 0.08, green: 0.50, blue: 0.15)],
                                iconSeat: .green,
                                systemIcon: "person.2.fill"
                            ) {
                                coordinator.audio.playUITap()
                                coordinator.presentedSheet = .matchSetup(.passAndPlay, .classic)
                            }

                            ludoGameTile(
                                title: "VS SMART BOTS",
                                subtitle: "Play Solo vs AI",
                                gradient: [Color(red: 0.16, green: 0.58, blue: 0.96), Color(red: 0.08, green: 0.34, blue: 0.74)],
                                iconSeat: .blue,
                                systemIcon: "cpu.fill"
                            ) {
                                coordinator.audio.playUITap()
                                coordinator.presentedSheet = .matchSetup(.vsBots, .classic)
                            }

                            ludoGameTile(
                                title: "TEAM UP 2v2",
                                subtitle: "Diagonal Partners",
                                gradient: [Color(red: 0.94, green: 0.28, blue: 0.20), Color(red: 0.68, green: 0.12, blue: 0.10)],
                                iconSeat: .red,
                                systemIcon: "person.3.fill"
                            ) {
                                coordinator.audio.playUITap()
                                coordinator.presentedSheet = .matchSetup(.teamUp2v2, .classic)
                            }

                            ludoGameTile(
                                title: "MASTER MODE",
                                subtitle: "Blockades & Captures",
                                gradient: [Color(red: 0.95, green: 0.68, blue: 0.12), Color(red: 0.74, green: 0.44, blue: 0.06)],
                                iconSeat: .yellow,
                                systemIcon: "shield.lefthalf.filled"
                            ) {
                                coordinator.audio.playUITap()
                                coordinator.presentedSheet = .matchSetup(.passAndPlay, .master)
                            }
                        }

                        // Collection Vault Banner Tile
                        Button {
                            coordinator.audio.playUITap()
                            coordinator.presentedSheet = .vault
                        } label: {
                            HStack(spacing: 14) {
                                Image(coordinator.settings.cosmetics.board.thumbnailAssetName)
                                    .resizable()
                                    .scaledToFill()
                                    .frame(width: 58, height: 58)
                                    .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                                    .overlay(
                                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                                            .strokeBorder(RoyalTokens.burnishedGold, lineWidth: 1.5)
                                    )

                                VStack(alignment: .leading, spacing: 3) {
                                    Text("COLLECTION VAULT")
                                        .font(.system(size: 15, weight: .black, design: .rounded))
                                        .foregroundStyle(RoyalTokens.softGold)
                                    Text("\(coordinator.settings.cosmetics.board.title) • \(coordinator.settings.cosmetics.dice.title)")
                                        .font(.caption)
                                        .foregroundStyle(.white.opacity(0.85))
                                        .lineLimit(1)
                                }

                                Spacer()

                                Image(systemName: "chevron.right")
                                    .font(.subheadline.weight(.bold))
                                    .foregroundStyle(RoyalTokens.softGold)
                            }
                            .padding(14)
                            .background(
                                RoundedRectangle(cornerRadius: 18, style: .continuous)
                                    .fill(RoyalTokens.navyCard)
                            )
                            .overlay(
                                RoundedRectangle(cornerRadius: 18, style: .continuous)
                                    .strokeBorder(RoyalTokens.burnishedGold.opacity(0.65), lineWidth: 2)
                            )
                            .shadow(color: .black.opacity(0.38), radius: 4, x: 0, y: 3)
                        }
                        .buttonStyle(.plain)
                    }
                    .padding(.horizontal, 16)
                    .padding(.top, 12)
                    .padding(.bottom, 32)
                }
            }
        }
    }

    private var topBar: some View {
        HStack(spacing: 10) {
            HStack(spacing: 6) {
                LudoStarCrownTokenBadge(seat: .red, size: 28)
                Text("LUDO ROYALE")
                    .font(.system(size: 14, weight: .black, design: .rounded))
                    .foregroundStyle(RoyalTokens.softGold)
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
            .background(Color.black.opacity(0.32), in: Capsule())
            .overlay(Capsule().strokeBorder(RoyalTokens.subtleRim, lineWidth: 1))

            Spacer()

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
    }

    private var heroCrest: some View {
        VStack(spacing: 8) {
            ZStack {
                HStack(spacing: -10) {
                    LudoStarCrownTokenBadge(seat: .green, size: 38)
                        .offset(y: 8)
                    Image("crown_emblem")
                        .resizable()
                        .scaledToFit()
                        .frame(width: 82, height: 82)
                        .zIndex(1)
                    LudoStarCrownTokenBadge(seat: .yellow, size: 38)
                        .offset(y: 8)
                }
            }

            Text("LUDO STAR EDITION")
                .font(.system(size: 26, weight: .black, design: .rounded))
                .foregroundStyle(
                    LinearGradient(
                        colors: [Color.white, RoyalTokens.softGold, RoyalTokens.burnishedGold],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                )
                .shadow(color: .black.opacity(0.55), radius: 2, x: 0, y: 2)
        }
        .padding(.top, 4)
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
                        .font(.subheadline.weight(.bold))
                        .foregroundStyle(.white)
                    Text("Tap to view & copy full log for Antigravity")
                        .font(.caption)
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
                    .font(.system(size: 11, weight: .heavy))
                    .foregroundStyle(.white.opacity(0.75))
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
        iconSeat: Seat,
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
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(.white.opacity(0.90))
                        .multilineTextAlignment(.center)
                        .lineLimit(1)
                }
            }
            .padding(.vertical, 18)
            .padding(.horizontal, 10)
            .frame(maxWidth: .infinity, minHeight: 142)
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
                    // Subtle glossy top highlight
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
}
