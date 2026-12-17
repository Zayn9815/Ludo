import SwiftUI
import LudoCore

/// Radial pie-wedge shape sweeping clockwise from 12 o'clock for Ludo Star's green avatar countdown wipe (`IMG_1406.png`).
private struct RadialPieWedgeShape: Shape {
    var progress: Double

    var animatableData: Double {
        get { progress }
        set { progress = newValue }
    }

    func path(in rect: CGRect) -> Path {
        let clamped = max(0.0, min(1.0, progress))
        guard clamped > 0.001 else { return Path() }
        let center = CGPoint(x: rect.midX, y: rect.midY)
        let radius = min(rect.width, rect.height) * 0.5
        var p = Path()
        p.move(to: center)
        p.addArc(
            center: center,
            radius: radius,
            startAngle: .degrees(-90),
            endAngle: .degrees(-90 + 360.0 * clamped),
            clockwise: false
        )
        p.closeSubpath()
        return p
    }
}

/// Authentic Ludo Star corner player unit (`IMG_1406`, `IMG_1409`–`IMG_1412`):
/// - Circular portrait avatar (`58x58`) with metallic gold outer rim, vibrant team inner ring,
///   and translucent green radial pie-slice countdown timer overlay (`IMG_1406.png`).
/// - Crisp name tag above (bottom seats) or below (top seats) + mini rolled-dice history icons (`[6]`, `[1]`).
/// - Adjacent speech-bubble Dice Pod (`◀` on left seats, `▶` on right seats):
///   - Live 3D `DiceTrayRealityView` when `isActiveTurn == true`
///   - Dimmed static speech-bubble pod showing the seat's last rolled face when inactive (`IMG_1410.png`).
struct CornerPlayerPodView: View {
    let seatConfig: PlayerSeatConfig?
    let seat: Seat
    let isTopRow: Bool
    let isLeftColumn: Bool
    let isActiveTurn: Bool
    let showIdleCrownInPod: Bool
    let canHumanRoll: Bool
    let lastRolledFace: Int?
    let currentTurnRolls: [Int]
    let cosmetics: EquippedCosmetics
    let diceAnimator: DiceRollPhysicsAnimator
    let timerModel: TurnTimerModel
    let is3DPaused: Bool
    let showRiskMicroDot: Bool
    let onDicePodTouchDown: (Double) -> Void

    var body: some View {
        if let seatConfig {
            VStack(alignment: isLeftColumn ? .leading : .trailing, spacing: 4) {
                if !isTopRow {
                    // Bottom seats: mini rolled-dice strip + player name sit right above avatar (IMG_1409, IMG_1411)
                    if isActiveTurn && !currentTurnRolls.isEmpty {
                        miniDiceHistoryRow
                    }
                    playerNameTag(seatConfig.name)
                }

                HStack(spacing: 8) {
                    if isLeftColumn {
                        circularAvatar(for: seatConfig)
                        dicePodSlot
                    } else {
                        dicePodSlot
                        circularAvatar(for: seatConfig)
                    }
                }

                if isTopRow {
                    // Top seats: player name + mini rolled-dice strip sit right below avatar (IMG_1409, IMG_1410)
                    playerNameTag(seatConfig.name)
                    if isActiveTurn && !currentTurnRolls.isEmpty {
                        miniDiceHistoryRow
                    }
                }
            }
        } else {
            // Empty corner in 2P / 3P games stays completely clean like IMG_1406!
            Color.clear
                .frame(width: 140, height: 84)
                .allowsHitTesting(false)
        }
    }

    // MARK: - Circular Portrait Avatar + Green Pie-Slice Countdown Timer (IMG_1406)

    private func circularAvatar(for config: PlayerSeatConfig) -> some View {
        let teamColor = RoyalTokens.color(for: seat)
        return ZStack {
            // Outer metallic gold ring
            Circle()
                .fill(
                    LinearGradient(
                        colors: [
                            Color(red: 0.98, green: 0.84, blue: 0.34),
                            Color(red: 0.72, green: 0.50, blue: 0.10)
                        ],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                )

            // Soft sky-silver portrait backdrop
            Circle()
                .fill(
                    LinearGradient(
                        colors: [
                            Color(red: 0.84, green: 0.90, blue: 0.98),
                            Color(red: 0.70, green: 0.78, blue: 0.90)
                        ],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                )
                .padding(4)

            // Clean Ludo Star white player head-and-shoulders silhouette (or Bot badge)
            Image(systemName: config.controller == .bot ? "desktopcomputer" : "person.fill")
                .font(.system(size: config.controller == .bot ? 22 : 30, weight: .bold))
                .foregroundStyle(.white)
                .offset(y: config.controller == .bot ? 0 : 4)
                .clipShape(Circle().inset(by: 4))

            // Authentic Ludo Star green radial pie-slice countdown wipe overlay (IMG_1406.png)
            if isActiveTurn && timerModel.isActive && timerModel.activeSeat == seat {
                RadialPieWedgeShape(progress: timerModel.progress)
                    .fill(
                        (timerModel.progress < 0.22 ? RoyalTokens.dangerCrimson : Color(red: 0.22, green: 0.94, blue: 0.28))
                            .opacity(0.68)
                    )
                    .padding(4)
            }

            // Crisp team-colored inner ring
            Circle()
                .strokeBorder(teamColor, lineWidth: 3.5)
                .padding(2.5)
        }
        .frame(width: 58, height: 58)
        .shadow(color: .black.opacity(0.45), radius: 3, x: 0, y: 2)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(config.name), \(seat.defaultName)\(isActiveTurn ? ", active turn" : "")")
    }

    // MARK: - Active 3D Dice Pod vs Dimmed Last-Roll Speech Pod (IMG_1410)

    @ViewBuilder
    private var dicePodSlot: some View {
        if isActiveTurn {
            DiceTrayRealityView(
                animator: diceAnimator,
                cosmetics: cosmetics,
                seat: seat,
                pointerOnLeft: isLeftColumn,
                showIdleCrownBadge: showIdleCrownInPod,
                canRoll: canHumanRoll,
                isPaused: is3DPaused,
                onTouchDown: onDicePodTouchDown
            )
        } else if let lastFace = lastRolledFace {
            let pointerWidth: CGFloat = 9
            ZStack {
                LudoStarSpeechPodShape(pointerOnLeft: isLeftColumn)
                    .fill(RoyalTokens.color(for: seat).opacity(0.36))

                StaticBeveledDieFaceView(face: lastFace, dimmed: true)
                    .padding(.top, 9)
                    .padding(.bottom, 9)
                    .padding(.leading, isLeftColumn ? (pointerWidth + 9) : 9)
                    .padding(.trailing, isLeftColumn ? 9 : (pointerWidth + 9))
            }
            .frame(width: 72, height: 62)
            .allowsHitTesting(false)
        } else {
            Color.clear
                .frame(width: 72, height: 62)
                .allowsHitTesting(false)
        }
    }

    private func playerNameTag(_ name: String) -> some View {
        HStack(spacing: 4) {
            Text(name)
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(.white)
                .lineLimit(1)

            if showRiskMicroDot {
                Circle()
                    .fill(Color.white.opacity(0.28))
                    .frame(width: 4, height: 4)
                    .accessibilityHidden(true)
            }
        }
        .padding(.horizontal, 6)
        .padding(.vertical, 2)
        .background(Color.black.opacity(0.28), in: RoundedRectangle(cornerRadius: 5, style: .continuous))
    }

    private var miniDiceHistoryRow: some View {
        HStack(spacing: 4) {
            ForEach(Array(currentTurnRolls.enumerated()), id: \.offset) { _, face in
                StaticBeveledDieFaceView(face: face, dimmed: false)
                    .frame(width: 22, height: 22)
                    .shadow(color: .black.opacity(0.4), radius: 1, x: 0, y: 1)
            }
        }
    }
}

/// Iconic Ludo Star animated glossy green-and-gold arrow (`IMG_1406`, `IMG_1409`, `IMG_1410`)
/// pointing straight at the active human player's Dice Pod when waiting to roll!
struct LudoStarRollPromptArrow: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let pointsUp: Bool
    @State private var bounce: Bool = false

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 30.0, paused: reduceMotion)) { timeline in
            let t = timeline.date.timeIntervalSinceReferenceDate
            let dy = reduceMotion ? 0 : CGFloat(sin(t * 6.5)) * 5.0

            Canvas { context, size in
                let w = size.width
                let h = size.height
                var arrow = Path()
                if pointsUp {
                    arrow.move(to: CGPoint(x: w * 0.5, y: 2))
                    arrow.addLine(to: CGPoint(x: w - 2, y: h * 0.42))
                    arrow.addLine(to: CGPoint(x: w * 0.72, y: h * 0.42))
                    arrow.addLine(to: CGPoint(x: w * 0.72, y: h - 2))
                    arrow.addLine(to: CGPoint(x: w * 0.28, y: h - 2))
                    arrow.addLine(to: CGPoint(x: w * 0.28, y: h * 0.42))
                    arrow.addLine(to: CGPoint(x: 2, y: h * 0.42))
                } else {
                    arrow.move(to: CGPoint(x: w * 0.28, y: 2))
                    arrow.addLine(to: CGPoint(x: w * 0.72, y: 2))
                    arrow.addLine(to: CGPoint(x: w * 0.72, y: h * 0.58))
                    arrow.addLine(to: CGPoint(x: w - 2, y: h * 0.58))
                    arrow.addLine(to: CGPoint(x: w * 0.5, y: h - 2))
                    arrow.addLine(to: CGPoint(x: 2, y: h * 0.58))
                    arrow.addLine(to: CGPoint(x: w * 0.28, y: h * 0.58))
                }
                arrow.closeSubpath()

                context.fill(
                    arrow,
                    with: .linearGradient(
                        Gradient(colors: [
                            Color(red: 0.78, green: 1.0, blue: 0.36),
                            Color(red: 0.20, green: 0.82, blue: 0.24)
                        ]),
                        startPoint: CGPoint(x: w * 0.5, y: 0),
                        endPoint: CGPoint(x: w * 0.5, y: h)
                    )
                )
                context.stroke(
                    arrow,
                    with: .color(Color(red: 0.76, green: 0.52, blue: 0.12)),
                    lineWidth: 2.0
                )
            }
            .frame(width: 30, height: 42)
            .shadow(color: .black.opacity(0.45), radius: 3, x: 0, y: 2)
            .offset(y: dy)
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}
