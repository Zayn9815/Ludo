import SwiftUI
import LudoCore

/// Celebratory match-end overlay honoring Royal Navy & Burnished Gold typography and 44pt+ actions.
struct VictoryOverlayView: View {
    let winner: MatchWinner
    let matchState: MatchState
    let onPlayAgain: () -> Void
    let onReturnLobby: () -> Void

    var body: some View {
        ZStack {
            Color.black.opacity(0.68)
                .ignoresSafeArea()

            VStack(spacing: RoyalTokens.Spacing.xl) {
                Image(systemName: "crown.fill")
                    .font(.system(size: 52, weight: .bold))
                    .foregroundStyle(RoyalTokens.burnishedGold)
                    .accessibilityHidden(true)

                VStack(spacing: RoyalTokens.Spacing.xs) {
                    Text("Match Victory")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(RoyalTokens.softGold)
                        .textCase(.uppercase)

                    Text(winnerTitle)
                        .font(.title.bold())
                        .foregroundStyle(RoyalTokens.champagneText)
                        .multilineTextAlignment(.center)

                    Text("\(matchState.config.variant.title) • \(matchState.turnNumber) Turns")
                        .font(.footnote)
                        .foregroundStyle(RoyalTokens.champagneText.opacity(0.75))
                        .monospacedDigit()
                }

                // Captures summary
                VStack(spacing: RoyalTokens.Spacing.sm) {
                    ForEach(matchState.config.seats) { seatCfg in
                        HStack {
                            Circle()
                                .fill(RoyalTokens.color(for: seatCfg.seat))
                                .frame(width: 10, height: 10)
                            Text(seatCfg.name)
                                .font(.subheadline.weight(.medium))
                                .foregroundStyle(RoyalTokens.champagneText)
                            Spacer()
                            Text("\(matchState.finishedCount(for: seatCfg.seat))/\(matchState.config.variant.pawnsRequiredToWin) Home")
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(RoyalTokens.softGold)
                                .monospacedDigit()
                            Text("• \(matchState.capturesBySeat[seatCfg.seat] ?? 0) Cap")
                                .font(.caption)
                                .foregroundStyle(RoyalTokens.champagneText.opacity(0.70))
                                .monospacedDigit()
                        }
                    }
                }
                .padding(RoyalTokens.Spacing.lg)
                .background(
                    RoundedRectangle(cornerRadius: RoyalTokens.Radius.inner, style: .continuous)
                        .fill(RoyalTokens.navyElevated)
                )

                VStack(spacing: RoyalTokens.Spacing.md) {
                    Button(action: onPlayAgain) {
                        Label("Play Rematch", systemImage: "arrow.counterclockwise")
                            .font(.headline)
                            .frame(maxWidth: .infinity, minHeight: 48)
                    }
                    .royalPrimaryButtonStyle(tint: RoyalTokens.burnishedGold)
                    .foregroundStyle(RoyalTokens.midnightBackdrop)

                    Button(action: onReturnLobby) {
                        Text("Return to Lobby")
                            .font(.subheadline.weight(.semibold))
                            .frame(maxWidth: .infinity, minHeight: 44)
                    }
                    .royalSecondaryButtonStyle()
                    .foregroundStyle(RoyalTokens.champagneText)
                }
            }
            .padding(RoyalTokens.Spacing.xxl)
            .background(
                RoundedRectangle(cornerRadius: RoyalTokens.Radius.hero, style: .continuous)
                    .fill(RoyalTokens.navyCard)
            )
            .overlay(
                RoundedRectangle(cornerRadius: RoyalTokens.Radius.hero, style: .continuous)
                    .strokeBorder(RoyalTokens.burnishedGold.opacity(0.65), lineWidth: 1.5)
            )
            .padding(.horizontal, RoyalTokens.Spacing.xl)
        }
    }

    private var winnerTitle: String {
        switch winner {
        case .seat(let seat):
            let name = matchState.config.seatConfig(for: seat)?.name ?? seat.defaultName
            return "\(name) Wins"
        case .team(let teamIndex):
            return teamIndex == 0 ? "Red & Yellow Win" : "Green & Blue Win"
        }
    }
}
