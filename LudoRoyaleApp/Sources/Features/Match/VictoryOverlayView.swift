import SwiftUI
import LudoCore

/// Brand-new Victory & Defeat Celebration Theatre:
/// - Directional `45 deg / 135 deg` Side Confetti Cannons (`4.833 s`) & Multi-Color Fireworks (`5.067 s`) on Victory
/// - Distinct Victory (Molten Gold Royal Podium) vs. Defeat (Amethyst-Silver Rematch) visual identity
/// - Animated `0.800 s` `quadOut` XP / Coin / Gem / Trophy count-ups + Awarded Chest badge
/// - Tactile 3D-extruded PLAY AGAIN & LOBBY arcade CTA buttons.
struct VictoryOverlayView: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    let winner: MatchWinner
    let matchState: MatchState
    let reward: MatchRewardBreakdown?
    let onPlayAgain: () -> Void
    let onReturnLobby: () -> Void

    @State private var appeared: Bool = false
    @State private var countUpFraction: Double = 0.0
    @State private var celebrationStartDate: Date = Date()

    private var didLocalPlayerWin: Bool {
        reward?.didWin ?? true
    }

    private var winnerHeadline: String {
        switch winner {
        case .seat(let seat):
            let name = matchState.config.seatConfig(for: seat)?.name ?? seat.defaultName
            return didLocalPlayerWin ? "ROYAL VICTORY!" : "\(name.uppercased()) WINS!"
        case .team(let teamIndex):
            return teamIndex == 0 ? "RED & YELLOW WIN!" : "GREEN & BLUE WIN!"
        }
    }

    var body: some View {
        let ranking = matchState.podiumRanking

        ZStack {
            Color.black.opacity(0.78)
                .ignoresSafeArea()

            // Directional Side Confetti Cannons (45/135 deg) + Multi-Color Fireworks on Victory
            if didLocalPlayerWin && !reduceMotion {
                VictoryFireworksAndConfettiCanvas(startDate: celebrationStartDate)
                    .ignoresSafeArea()
                    .allowsHitTesting(false)
            }

            VStack(spacing: 14) {
                // Hero Trophy / Defeat Crest
                VStack(spacing: 4) {
                    ZStack {
                        Circle()
                            .fill(
                                RadialGradient(
                                    colors: [
                                        (didLocalPlayerWin ? ArcadePalette.goldBright : ArcadePalette.amethystButton.top).opacity(0.45),
                                        .clear
                                    ],
                                    center: .center,
                                    startRadius: 8,
                                    endRadius: 56
                                )
                            )
                            .frame(width: 108, height: 108)

                        Image(didLocalPlayerWin ? "arcade_trophy_cup" : "arcade_royal_crown")
                            .resizable()
                            .scaledToFit()
                            .frame(width: 86, height: 86)
                            .shadow(color: .black.opacity(0.55), radius: 8, x: 0, y: 4)
                    }
                    .scaleEffect(appeared ? 1.0 : 0.45)

                    Text(didLocalPlayerWin ? "CHAMPION PODIUM" : "MATCH FINISHED")
                        .font(ArcadeFont.extraBold(11))
                        .foregroundStyle(ArcadePalette.goldLight)
                        .tracking(1.4)

                    Text(winnerHeadline)
                        .font(ArcadeFont.display(28))
                        .foregroundStyle(.white)
                        .multilineTextAlignment(.center)
                        .shadow(color: .black.opacity(0.75), radius: 2, x: 0, y: 3)

                    Text("\(matchState.config.variant.title.uppercased()) • \(matchState.turnNumber) TURNS")
                        .font(ArcadeFont.bold(11))
                        .foregroundStyle(.white.opacity(0.76))
                        .monospacedDigit()
                }

                // Animated 0.80s quadOut Rewards Summary + Chest Drop
                if let reward {
                    rewardVaultCard(reward)
                }

                // Full Podium Breakdown
                VStack(spacing: 6) {
                    ForEach(Array(ranking.enumerated()), id: \.element) { idx, seat in
                        let name = matchState.config.seatConfig(for: seat)?.name ?? seat.defaultName
                        HStack(spacing: 8) {
                            Text("#\(idx + 1)")
                                .font(ArcadeFont.display(16))
                                .foregroundStyle(idx == 0 ? ArcadePalette.goldBright : .white.opacity(0.75))
                                .frame(width: 28, alignment: .leading)

                            LudoStarCrownTokenBadge(seat: seat, size: 24, showKingCrown: idx == 0)

                            Text(name)
                                .font(ArcadeFont.extraBold(13))
                                .foregroundStyle(.white)
                                .lineLimit(1)

                            Spacer()

                            Text("\(matchState.finishedCount(for: seat))/\(matchState.config.variant.pawnsRequiredToWin) 👑")
                                .font(ArcadeFont.bold(11))
                                .foregroundStyle(ArcadePalette.goldLight)
                                .monospacedDigit()

                            Text("• \(matchState.capturesBySeat[seat] ?? 0) KO")
                                .font(ArcadeFont.bold(11))
                                .foregroundStyle(.white.opacity(0.78))
                                .monospacedDigit()
                        }
                        .padding(.horizontal, 12)
                        .padding(.vertical, 7)
                        .background(
                            RoundedRectangle(cornerRadius: 12, style: .continuous)
                                .fill(idx == 0 ? ArcadePalette.plumMagenta.opacity(0.72) : ArcadePalette.plumDeepest.opacity(0.65))
                        )
                        .overlay {
                            RoundedRectangle(cornerRadius: 12, style: .continuous)
                                .strokeBorder(idx == 0 ? ArcadePalette.goldBright : ArcadePalette.subtleRim, lineWidth: idx == 0 ? 1.6 : 1)
                        }
                    }
                }

                // Glossy 3D Arcade CTAs
                HStack(spacing: 12) {
                    ArcadeButton3D(
                        title: "LOBBY",
                        ramp: ArcadePalette.amethystButton,
                        height: 48,
                        shineEnabled: false,
                        fontSize: 16,
                        action: onReturnLobby
                    )

                    ArcadeButton3D(
                        title: "PLAY AGAIN",
                        ramp: ArcadePalette.emeraldButton,
                        height: 48,
                        shineEnabled: true,
                        fontSize: 16,
                        action: onPlayAgain
                    )
                }
                .padding(.top, 4)
            }
            .padding(20)
            .background(
                ArcadeVelvetCard(
                    topColor: didLocalPlayerWin ? ArcadePalette.plumMagenta : ArcadePalette.plumMid,
                    bottomColor: ArcadePalette.plumDeepest,
                    borderWidth: 2.8,
                    cornerRadius: 26,
                    shineEnabled: didLocalPlayerWin
                ) {
                    Color.clear
                }
            )
            .padding(.horizontal, 16)
            .scaleEffect(appeared ? 1.0 : 0.86)
            .opacity(appeared ? 1.0 : 0.0)
        }
        .onAppear {
            celebrationStartDate = Date()
            if reduceMotion {
                appeared = true
                countUpFraction = 1.0
            } else {
                withAnimation(AnimationTimingSpec.elasticReveal(duration: 0.52)) {
                    appeared = true
                }
                withAnimation(AnimationTimingSpec.quadOut(duration: AnimationTimingSpec.victoryCountUp).delay(0.18)) {
                    countUpFraction = 1.0
                }
            }
        }
    }

    private func rewardVaultCard(_ reward: MatchRewardBreakdown) -> some View {
        let coinsShown = Int(round(Double(reward.coinsEarned) * countUpFraction))
        let gemsShown = Int(round(Double(reward.gemsEarned) * countUpFraction))
        let xpShown = Int(round(Double(reward.xpEarned) * countUpFraction))

        return VStack(spacing: 8) {
            HStack(spacing: 10) {
                rewardMetricPill(asset: "arcade_coin_pile", value: "+\(coinsShown)", color: ArcadePalette.goldBright)
                rewardMetricPill(asset: "arcade_gem_cluster", value: "+\(gemsShown)", color: ArcadePalette.skyButton.top)
                rewardMetricPill(asset: nil, symbol: "bolt.fill", value: "+\(xpShown) XP", color: ArcadePalette.emeraldButton.top)
            }

            if let chest = reward.awardedChestTier {
                HStack(spacing: 8) {
                    Image(chest.assetName)
                        .resizable()
                        .scaledToFit()
                        .frame(width: 28, height: 28)
                    Text("WON \(chest.title.uppercased())!")
                        .font(ArcadeFont.extraBold(11))
                        .foregroundStyle(ArcadePalette.goldLight)
                    Spacer()
                    Text("+\(reward.trophiesDelta) 🏆")
                        .font(ArcadeFont.extraBold(11))
                        .foregroundStyle(.white)
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 6)
                .background(ArcadePalette.plumDeepest.opacity(0.7), in: Capsule())
                .overlay(Capsule().strokeBorder(ArcadePalette.goldBright.opacity(0.65), lineWidth: 1.2))
            }

            if reward.didLevelUp {
                Text("LEVEL UP! REACHED LV.\(reward.newLevel)")
                    .font(ArcadeFont.display(14))
                    .foregroundStyle(Color.black)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 4)
                    .background(ArcadePalette.goldBright, in: Capsule())
                    .arcadeShineSweep(intensity: 0.45)
            }
        }
        .padding(10)
        .background(ArcadePalette.plumDeepest.opacity(0.45), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
    }

    private func rewardMetricPill(asset: String?, symbol: String? = nil, value: String, color: Color) -> some View {
        HStack(spacing: 4) {
            if let asset {
                Image(asset)
                    .resizable()
                    .scaledToFit()
                    .frame(width: 20, height: 20)
            } else if let symbol {
                Image(systemName: symbol)
                    .font(.system(size: 13, weight: .black))
                    .foregroundStyle(color)
            }
            Text(value)
                .font(ArcadeFont.extraBold(12))
                .foregroundStyle(.white)
                .monospacedDigit()
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 6)
        .background(ArcadePalette.plumCard, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).strokeBorder(color.opacity(0.6), lineWidth: 1.2))
    }
}

/// 60 fps Canvas particle celebration: 45°/135° directional side confetti cannons + multi-color fireworks.
private struct VictoryFireworksAndConfettiCanvas: View {
    let startDate: Date

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 60.0)) { context in
            let elapsed = context.date.timeIntervalSince(startDate)
            Canvas { ctx, size in
                guard elapsed < AnimationTimingSpec.fireworksDuration else { return }
                let palette: [Color] = [
                    ArcadePalette.goldBright,
                    ArcadePalette.rubyButton.top,
                    ArcadePalette.skyButton.top,
                    ArcadePalette.emeraldButton.top,
                    ArcadePalette.amethystButton.top,
                    .white
                ]

                // 1. Directional Side Confetti Cannons (Left 45 deg & Right 135 deg)
                if elapsed < AnimationTimingSpec.confettiDuration {
                    for i in 0..<56 {
                        let seed = Double(i) * 1.6180339
                        let fromLeft = (i % 2 == 0)
                        let launchDelay = Double(i % 10) * 0.045
                        let t = elapsed - launchDelay
                        guard t > 0 else { continue }

                        let startX = fromLeft ? 0.0 : size.width
                        let startY = size.height * (0.62 + 0.14 * sin(seed))
                        let speedX = (fromLeft ? 1.0 : -1.0) * (160.0 + 230.0 * abs(sin(seed * 2.3)))
                        let speedY = -(360.0 + 260.0 * abs(cos(seed * 1.7)))
                        let gravity = 520.0

                        let x = startX + speedX * t
                        let y = startY + speedY * t + 0.5 * gravity * t * t
                        let alpha = max(0, 1.0 - (t / AnimationTimingSpec.confettiDuration))
                        guard y < size.height + 30, alpha > 0.02 else { continue }

                        let rect = CGRect(x: x - 4, y: y - 7, width: 8, height: 13)
                        ctx.opacity = alpha
                        ctx.fill(Path(roundedRect: rect, cornerRadius: 2), with: .color(palette[i % palette.count]))
                    }
                }

                // 2. Multi-color Radial Fireworks Bursts
                let bursts: [(cx: Double, cy: Double, delay: Double, colorIdx: Int)] = [
                    (0.22, 0.22, 0.20, 0),
                    (0.78, 0.20, 0.55, 1),
                    (0.50, 0.14, 0.95, 2),
                    (0.28, 0.34, 1.55, 3),
                    (0.74, 0.32, 2.05, 4)
                ]
                for burst in bursts {
                    let bt = elapsed - burst.delay
                    guard bt > 0, bt < 1.35 else { continue }
                    let progress = bt / 1.35
                    let radius = 14.0 + 88.0 * (1.0 - pow(1.0 - progress, 2.5))
                    let alpha = max(0, 1.0 - progress)
                    let center = CGPoint(x: size.width * burst.cx, y: size.height * burst.cy)

                    for ray in 0..<14 {
                        let angle = Double(ray) * (.pi * 2.0 / 14.0)
                        let px = center.x + cos(angle) * radius
                        let py = center.y + sin(angle) * radius + 18.0 * progress * progress
                        ctx.opacity = alpha
                        ctx.fill(
                            Path(ellipseIn: CGRect(x: px - 3, y: py - 3, width: 6, height: 6)),
                            with: .color(palette[(burst.colorIdx + ray) % palette.count])
                        )
                    }
                }
            }
        }
    }
}
