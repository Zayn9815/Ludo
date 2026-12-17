import SwiftUI
import LudoCore

/// Authentic Ludo Star Victory Podium Overlay:
/// - 1st / 2nd / 3rd Place Podium pedestals with Crown token badges
/// - Royal Crown Trophy banner
/// - Captures & Home Crown breakdown per seat
/// - Animated `+XP / +Coins / +Gems` reward summary (with `"LEVEL UP!"` celebration pill)
/// - Glossy **PLAY AGAIN** and **LOBBY** buttons.
struct VictoryOverlayView: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    let winner: MatchWinner
    let matchState: MatchState
    let reward: MatchRewardBreakdown?
    let onPlayAgain: () -> Void
    let onReturnLobby: () -> Void

    @State private var appeared: Bool = false

    var body: some View {
        let ranking = matchState.podiumRanking

        ZStack {
            Color.black.opacity(0.76)
                .ignoresSafeArea()

            VStack(spacing: 16) {
                // Crown Trophy Header Banner
                VStack(spacing: 4) {
                    ZStack {
                        Circle()
                            .fill(RoyalTokens.burnishedGold.opacity(0.18))
                            .frame(width: 72, height: 72)
                        Image("crown_emblem")
                            .resizable()
                            .scaledToFit()
                            .frame(width: 64, height: 64)
                    }
                    .scaleEffect(appeared ? 1.0 : 0.72)

                    Text("VICTORY PODIUM")
                        .font(.system(size: 12, weight: .black, design: .rounded))
                        .foregroundStyle(RoyalTokens.softGold)
                        .tracking(1.0)

                    Text(winnerTitle)
                        .font(.system(size: 24, weight: .black, design: .rounded))
                        .foregroundStyle(.white)
                        .multilineTextAlignment(.center)
                        .shadow(color: .black.opacity(0.55), radius: 2, x: 0, y: 2)

                    Text("\(matchState.config.variant.title.uppercased()) • \(matchState.turnNumber) TURNS")
                        .font(.system(size: 11, weight: .heavy, design: .rounded))
                        .foregroundStyle(.white.opacity(0.72))
                        .monospacedDigit()
                }

                // 1st / 2nd / 3rd Place Podium Pedestals
                podiumSection(ranking: ranking)

                // Animated +XP / +Coins / +Gems Offline Reward Summary
                if let reward {
                    rewardSummaryCard(reward)
                }

                // Full Score Breakdown
                VStack(spacing: 6) {
                    ForEach(Array(ranking.enumerated()), id: \.element) { idx, seat in
                        let name = matchState.config.seatConfig(for: seat)?.name ?? seat.defaultName
                        HStack(spacing: 8) {
                            Text("#\(idx + 1)")
                                .font(.system(size: 12, weight: .black, design: .rounded))
                                .foregroundStyle(idx == 0 ? RoyalTokens.burnishedGold : .white.opacity(0.7))
                                .frame(width: 24, alignment: .leading)
                                .monospacedDigit()

                            LudoStarCrownTokenBadge(seat: seat, size: 22)

                            Text(name)
                                .font(.system(size: 13, weight: .bold, design: .rounded))
                                .foregroundStyle(.white)
                                .lineLimit(1)

                            Spacer()

                            Text("\(matchState.finishedCount(for: seat))/\(matchState.config.variant.pawnsRequiredToWin) Home")
                                .font(.system(size: 11, weight: .heavy, design: .rounded))
                                .foregroundStyle(RoyalTokens.softGold)
                                .monospacedDigit()

                            Text("• \(matchState.capturesBySeat[seat] ?? 0) Cap")
                                .font(.system(size: 11, weight: .bold, design: .rounded))
                                .foregroundStyle(.white.opacity(0.76))
                                .monospacedDigit()
                        }
                        .padding(.horizontal, 10)
                        .padding(.vertical, 6)
                        .background(Color.black.opacity(0.24), in: RoundedRectangle(cornerRadius: 9, style: .continuous))
                    }
                }

                // Action CTAs: PLAY AGAIN & LOBBY
                HStack(spacing: 12) {
                    Button(action: onReturnLobby) {
                        Text("LOBBY")
                            .font(.system(size: 15, weight: .black, design: .rounded))
                            .foregroundStyle(.white)
                            .frame(maxWidth: .infinity, minHeight: 50)
                            .background(
                                Capsule()
                                    .fill(RoyalTokens.navyElevated)
                            )
                            .overlay(
                                Capsule()
                                    .strokeBorder(RoyalTokens.burnishedGold.opacity(0.55), lineWidth: 1.8)
                            )
                    }
                    .buttonStyle(.plain)

                    Button(action: onPlayAgain) {
                        Text("PLAY AGAIN")
                            .font(.system(size: 16, weight: .black, design: .rounded))
                            .foregroundStyle(.white)
                            .shadow(color: .black.opacity(0.45), radius: 1, x: 0, y: 1.5)
                            .frame(maxWidth: .infinity, minHeight: 50)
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
                }
            }
            .padding(20)
            .background(
                RoundedRectangle(cornerRadius: 24, style: .continuous)
                    .fill(RoyalTokens.navyCard)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 24, style: .continuous)
                    .strokeBorder(RoyalTokens.burnishedGold, lineWidth: 2.2)
            )
            .shadow(color: .black.opacity(0.6), radius: 14, x: 0, y: 8)
            .padding(.horizontal, 18)
            .scaleEffect(appeared ? 1.0 : 0.92)
            .opacity(appeared ? 1.0 : 0.0)
        }
        .onAppear {
            if reduceMotion {
                appeared = true
            } else {
                withAnimation(.spring(response: 0.36, dampingFraction: 0.78)) {
                    appeared = true
                }
            }
        }
    }

    @ViewBuilder
    private func podiumSection(ranking: [Seat]) -> some View {
        HStack(alignment: .bottom, spacing: 10) {
            if ranking.count >= 2 {
                podiumPedestal(
                    rank: 2,
                    seat: ranking[1],
                    pedestalHeight: 52,
                    pedestalColors: [Color(red: 0.78, green: 0.82, blue: 0.90), Color(red: 0.48, green: 0.52, blue: 0.62)]
                )
            }

            if let champion = ranking.first {
                podiumPedestal(
                    rank: 1,
                    seat: champion,
                    pedestalHeight: 72,
                    pedestalColors: [Color(red: 1.0, green: 0.88, blue: 0.34), Color(red: 0.78, green: 0.52, blue: 0.10)]
                )
            }

            if ranking.count >= 3 {
                podiumPedestal(
                    rank: 3,
                    seat: ranking[2],
                    pedestalHeight: 40,
                    pedestalColors: [Color(red: 0.84, green: 0.56, blue: 0.32), Color(red: 0.56, green: 0.34, blue: 0.18)]
                )
            }
        }
        .padding(.top, 4)
    }

    private func podiumPedestal(rank: Int, seat: Seat, pedestalHeight: CGFloat, pedestalColors: [Color]) -> some View {
        let name = matchState.config.seatConfig(for: seat)?.name ?? seat.defaultName
        return VStack(spacing: 4) {
            LudoStarCrownTokenBadge(seat: seat, size: rank == 1 ? 42 : 34)
            Text(name)
                .font(.system(size: 11, weight: .bold, design: .rounded))
                .foregroundStyle(.white)
                .lineLimit(1)
                .frame(maxWidth: 84)

            ZStack {
                UnevenRoundedRectangle(
                    topLeadingRadius: 10,
                    bottomLeadingRadius: 4,
                    bottomTrailingRadius: 4,
                    topTrailingRadius: 10,
                    style: .continuous
                )
                .fill(
                    LinearGradient(
                        colors: pedestalColors,
                        startPoint: .top,
                        endPoint: .bottom
                    )
                )
                .overlay(
                    UnevenRoundedRectangle(
                        topLeadingRadius: 10,
                        bottomLeadingRadius: 4,
                        bottomTrailingRadius: 4,
                        topTrailingRadius: 10,
                        style: .continuous
                    )
                    .strokeBorder(Color.white.opacity(0.45), lineWidth: 1.2)
                )

                Text(rank == 1 ? "1ST" : (rank == 2 ? "2ND" : "3RD"))
                    .font(.system(size: rank == 1 ? 17 : 14, weight: .black, design: .rounded))
                    .foregroundStyle(Color.black.opacity(0.82))
            }
            .frame(width: rank == 1 ? 88 : 74, height: appeared ? pedestalHeight : 14)
        }
    }

    private func rewardSummaryCard(_ reward: MatchRewardBreakdown) -> some View {
        HStack(spacing: 12) {
            rewardBadge(icon: "star.circle.fill", tint: RoyalTokens.startButtonTop, text: "+\(reward.xpEarned) XP")
            rewardBadge(icon: "circle.hexagongrid.fill", tint: RoyalTokens.burnishedGold, text: "+\(reward.coinsEarned)")
            rewardBadge(icon: "diamond.fill", tint: Color(red: 0.34, green: 0.86, blue: 1.0), text: "+\(reward.gemsEarned)")

            if reward.didLevelUp {
                Text("LVL \(reward.newLevel)!")
                    .font(.system(size: 11, weight: .black, design: .rounded))
                    .foregroundStyle(Color.black)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 4)
                    .background(RoyalTokens.burnishedGold, in: Capsule())
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 9)
        .frame(maxWidth: .infinity)
        .background(Color.black.opacity(0.32), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .strokeBorder(RoyalTokens.burnishedGold.opacity(0.45), lineWidth: 1)
        )
    }

    private func rewardBadge(icon: String, tint: Color, text: String) -> some View {
        HStack(spacing: 4) {
            Image(systemName: icon)
                .font(.system(size: 13, weight: .bold))
                .foregroundStyle(tint)
            Text(text)
                .font(.system(size: 12, weight: .black, design: .rounded))
                .foregroundStyle(.white)
                .monospacedDigit()
        }
    }

    private var winnerTitle: String {
        switch winner {
        case .seat(let seat):
            let name = matchState.config.seatConfig(for: seat)?.name ?? seat.defaultName
            return "\(name) Wins!"
        case .team(let teamIndex):
            return teamIndex == 0 ? "Red & Yellow Win!" : "Green & Blue Win!"
        }
    }
}
