import SwiftUI
import LudoCore

/// Opulent Royal Navy & Burnished Gold offline Lobby with one-tap Resume Match card,
/// quick mode launch cards, and Liquid Glass toolbar pills to Vault & Settings.
struct LobbyView: View {
    let coordinator: AppCoordinator

    var body: some View {
        ZStack {
            // Nano Banana 3 Royal Salon backdrop + high-contrast navy scrim
            Image("lobby_bg_royal")
                .resizable()
                .scaledToFill()
                .ignoresSafeArea()
                .overlay(
                    LinearGradient(
                        colors: [
                            RoyalTokens.midnightBackdrop.opacity(0.68),
                            RoyalTokens.midnightBackdrop.opacity(0.84),
                            RoyalTokens.midnightBackdrop.opacity(0.95)
                        ],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                    .ignoresSafeArea()
                )
                .accessibilityHidden(true)

            VStack(spacing: 0) {
                topBar
                    .padding(.horizontal, RoyalTokens.Spacing.lg)
                    .padding(.top, RoyalTokens.Spacing.sm)

                ScrollView(showsIndicators: false) {
                    VStack(spacing: RoyalTokens.Spacing.xl) {
                        heroCrest

                        if let saved = coordinator.settings.savedMatchSummary {
                            resumeMatchCard(saved)
                        }

                        modeSelectionSection
                    }
                    .padding(.horizontal, RoyalTokens.Spacing.lg)
                    .padding(.top, RoyalTokens.Spacing.md)
                    .padding(.bottom, RoyalTokens.Spacing.section)
                }
            }
        }
    }

    private var topBar: some View {
        RoyalGlassContainer(spacing: RoyalTokens.Spacing.sm) {
            HStack {
                Label("Offline Tabletop", systemImage: "checkmark.shield.fill")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(RoyalTokens.softGold)
                    .padding(.horizontal, RoyalTokens.Spacing.md)
                    .frame(minHeight: 40)
                    .royalGlassCapsule(interactive: false)

                Spacer()

                Button {
                    coordinator.audio.playUITap()
                    coordinator.presentedSheet = .vault
                } label: {
                    Label("Vault", systemImage: "square.grid.2x2.fill")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(RoyalTokens.champagneText)
                        .padding(.horizontal, RoyalTokens.Spacing.md)
                        .frame(minHeight: 44)
                        .contentShape(Rectangle())
                }
                .royalGlassCapsule(tint: RoyalTokens.burnishedGold, interactive: true)
                .accessibilityLabel("Open Collection Vault")

                Button {
                    coordinator.audio.playUITap()
                    coordinator.presentedSheet = .settings(inMatch: false)
                } label: {
                    Image(systemName: "gearshape.fill")
                        .font(.body.weight(.semibold))
                        .foregroundStyle(RoyalTokens.champagneText)
                        .frame(width: 44, height: 44)
                        .contentShape(Rectangle())
                }
                .royalGlassCapsule(interactive: true)
                .accessibilityLabel("Open Settings")
            }
        }
    }

    private var heroCrest: some View {
        VStack(spacing: RoyalTokens.Spacing.sm) {
            Image("crown_emblem")
                .resizable()
                .scaledToFit()
                .frame(width: 88, height: 88)
                .accessibilityHidden(true)

            Text("Ludo Royale")
                .font(.largeTitle.weight(.bold))
                .foregroundStyle(RoyalTokens.champagneText)

            Text(coordinator.settings.cosmetics.board.title)
                .font(.footnote.weight(.medium))
                .foregroundStyle(RoyalTokens.softGold.opacity(0.85))
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, RoyalTokens.Spacing.sm)
    }

    private func resumeMatchCard(_ saved: MatchState) -> some View {
        let activeName = saved.config.seatConfig(for: saved.activeSeat)?.name ?? saved.activeSeat.defaultName
        return VStack(alignment: .leading, spacing: RoyalTokens.Spacing.md) {
            HStack {
                Label("Interrupted Match", systemImage: "clock.arrow.circlepath")
                    .font(.caption.weight(.bold))
                    .foregroundStyle(RoyalTokens.softGold)
                    .textCase(.uppercase)
                Spacer()
                Text("Turn \(saved.turnNumber)")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(RoyalTokens.champagneText.opacity(0.75))
                    .monospacedDigit()
            }

            HStack(spacing: RoyalTokens.Spacing.md) {
                VStack(alignment: .leading, spacing: 4) {
                    Text("\(saved.config.variant.title) • \(saved.config.playMode.title)")
                        .font(.headline)
                        .foregroundStyle(RoyalTokens.champagneText)
                    Text("\(activeName)'s turn • \(saved.config.activeSeats.count) Players")
                        .font(.subheadline)
                        .foregroundStyle(RoyalTokens.champagneText.opacity(0.78))
                }
                Spacer()
            }

            HStack(spacing: RoyalTokens.Spacing.md) {
                Button {
                    coordinator.audio.playUITap()
                    coordinator.resumeSavedMatch()
                } label: {
                    Label("Resume Match", systemImage: "play.fill")
                        .font(.subheadline.weight(.bold))
                        .frame(maxWidth: .infinity, minHeight: 46)
                }
                .royalPrimaryButtonStyle(tint: RoyalTokens.burnishedGold)
                .foregroundStyle(RoyalTokens.midnightBackdrop)

                Button(role: .destructive) {
                    coordinator.audio.playUITap()
                    coordinator.settings.clearSavedMatch()
                } label: {
                    Image(systemName: "trash")
                        .font(.body.weight(.semibold))
                        .frame(width: 46, height: 46)
                }
                .royalSecondaryButtonStyle()
                .accessibilityLabel("Discard Saved Match")
            }
        }
        .padding(RoyalTokens.Spacing.lg)
        .background(
            RoundedRectangle(cornerRadius: RoyalTokens.Radius.card, style: .continuous)
                .fill(RoyalTokens.navyCard)
        )
        .overlay(
            RoundedRectangle(cornerRadius: RoyalTokens.Radius.card, style: .continuous)
                .strokeBorder(RoyalTokens.burnishedGold.opacity(0.65), lineWidth: 1.5)
        )
    }

    private var modeSelectionSection: some View {
        VStack(alignment: .leading, spacing: RoyalTokens.Spacing.md) {
            Text("Start a New Match")
                .font(.headline)
                .foregroundStyle(RoyalTokens.champagneText)

            LazyVGrid(
                columns: [
                    GridItem(.flexible(), spacing: RoyalTokens.Spacing.md),
                    GridItem(.flexible(), spacing: RoyalTokens.Spacing.md)
                ],
                spacing: RoyalTokens.Spacing.md
            ) {
                modeCard(
                    title: "Pass & Play",
                    subtitle: "2 to 4 players on one iPhone",
                    symbol: "person.2.fill",
                    accent: RoyalTokens.color(for: .red),
                    mode: .passAndPlay,
                    variant: .classic
                )
                modeCard(
                    title: "Offline vs Bots",
                    subtitle: "Smart AI opponents at your pace",
                    symbol: "cpu.fill",
                    accent: RoyalTokens.color(for: .blue),
                    mode: .vsBots,
                    variant: .classic
                )
                modeCard(
                    title: "2v2 Team Up",
                    subtitle: "Diagonal allies & partner rollover",
                    symbol: "person.3.sequence.fill",
                    accent: RoyalTokens.color(for: .green),
                    mode: .teamUp2v2,
                    variant: .classic
                )
                modeCard(
                    title: "Master Mode",
                    subtitle: "Twin Blockades & forced captures",
                    symbol: "shield.lefthalf.filled",
                    accent: RoyalTokens.burnishedGold,
                    mode: .passAndPlay,
                    variant: .master
                )
            }
        }
    }

    private func modeCard(
        title: String,
        subtitle: String,
        symbol: String,
        accent: Color,
        mode: PlayMode,
        variant: RuleVariant
    ) -> some View {
        Button {
            coordinator.audio.playUITap()
            coordinator.presentedSheet = .matchSetup(mode, variant)
        } label: {
            VStack(alignment: .leading, spacing: RoyalTokens.Spacing.md) {
                HStack {
                    Image(systemName: symbol)
                        .font(.title3.weight(.semibold))
                        .foregroundStyle(accent)
                        .frame(width: 40, height: 40)
                        .background(accent.opacity(0.16), in: RoundedRectangle(cornerRadius: RoyalTokens.Radius.chip, style: .continuous))
                    Spacer()
                    Image(systemName: "chevron.right")
                        .font(.caption.weight(.bold))
                        .foregroundStyle(RoyalTokens.champagneText.opacity(0.45))
                }

                VStack(alignment: .leading, spacing: RoyalTokens.Spacing.xs) {
                    Text(title)
                        .font(.headline)
                        .foregroundStyle(RoyalTokens.champagneText)
                        .multilineTextAlignment(.leading)

                    Text(subtitle)
                        .font(.caption)
                        .foregroundStyle(RoyalTokens.champagneText.opacity(0.72))
                        .multilineTextAlignment(.leading)
                        .lineLimit(2)
                }
            }
            .padding(RoyalTokens.Spacing.lg)
            .frame(maxWidth: .infinity, minHeight: 132, alignment: .topLeading)
            .background(
                RoundedRectangle(cornerRadius: RoyalTokens.Radius.card, style: .continuous)
                    .fill(RoyalTokens.navyCard)
            )
            .overlay(
                RoundedRectangle(cornerRadius: RoyalTokens.Radius.card, style: .continuous)
                    .strokeBorder(RoyalTokens.subtleRim, lineWidth: 1)
            )
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(title). \(subtitle)")
    }
}

#Preview {
    LobbyView(coordinator: AppCoordinator())
        .preferredColorScheme(.dark)
}
