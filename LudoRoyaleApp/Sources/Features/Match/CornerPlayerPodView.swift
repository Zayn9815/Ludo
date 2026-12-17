import SwiftUI
import LudoCore

/// Radial pie-wedge shape sweeping clockwise from 12 o'clock for Ludo Star's green avatar countdown wipe.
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

/// Authentic Ludo Star corner player unit with STRICT FIXED HEIGHT (`114 pt`) so adding/removing
/// stacked `[6]`, `[6, 4]` chips shifts `BoardRealityView` by `0.0 px`!
/// - Reports its exact `75x66 pt` Dice Pod slot rect via `CornerDiceSlotFramesKey` so the single persistent
///   `DiceTrayRealityView` mounted at `MatchScreenView` root floats directly over the active player's pod slot.
/// - Tappable queued dice chips (`>= 44x44 pt` hit expansion) with glowing gold border on `selectedRollIndex`
///   and `380 ms` crimson horizontal shake + fade on `[6, 6, 6]` burn.
/// - Displays 4 Crown finish pips (or 1 in Quick Mode), Capture-Gate locked/unlocked badge, and vector emote speech bubbles.
struct CornerPlayerPodView: View {
    static let fixedUnitHeight: CGFloat = 114

    let seatConfig: PlayerSeatConfig?
    let seat: Seat
    let avatarSymbolName: String?
    let isTopRow: Bool
    let isLeftColumn: Bool
    let isActiveTurn: Bool
    let lastRolledFace: Int?
    let pendingRolls: [Int]
    let selectedRollIndex: Int
    let burnedTripleSixRolls: [Int]
    let finishedPawnsCount: Int
    let requiredPawnsCount: Int
    let enforcesCaptureGate: Bool
    let isCaptureGateUnlocked: Bool
    let activeEmote: TabletopEmote?
    let timerModel: TurnTimerModel
    let showRiskMicroDot: Bool
    let onSelectPendingRoll: (Int) -> Void

    @State private var burnShakePhase: CGFloat = 0
    @State private var burnOpacity: Double = 1.0

    var body: some View {
        if let seatConfig {
            VStack(alignment: isLeftColumn ? .leading : .trailing, spacing: 2) {
                if !isTopRow {
                    reservedQueuedDiceStrip
                    nameAndProgressRow(seatConfig.name)
                }

                HStack(spacing: 8) {
                    if isLeftColumn {
                        circularAvatar(for: seatConfig)
                        dicePodSlotAnchor
                    } else {
                        dicePodSlotAnchor
                        circularAvatar(for: seatConfig)
                    }
                }
                .frame(height: DiceTrayRealityView.podHeight)

                if isTopRow {
                    nameAndProgressRow(seatConfig.name)
                    reservedQueuedDiceStrip
                }
            }
            .frame(height: Self.fixedUnitHeight)
            .overlay(alignment: isTopRow ? .bottom : .top) {
                if let activeEmote {
                    emoteSpeechBubble(activeEmote)
                        .offset(y: isTopRow ? 26 : -26)
                        .transition(.scale(scale: 0.7).combined(with: .opacity))
                        .zIndex(10)
                }
            }
            .animation(.spring(response: 0.24, dampingFraction: 0.74), value: activeEmote)
            .onChange(of: burnedTripleSixRolls) { _, newBurned in
                guard !newBurned.isEmpty else {
                    burnShakePhase = 0
                    burnOpacity = 1.0
                    return
                }
                burnShakePhase = 0
                burnOpacity = 1.0
                withAnimation(.linear(duration: 0.34)) {
                    burnShakePhase = 1.0
                }
                withAnimation(.easeIn(duration: 0.38)) {
                    burnOpacity = 0.08
                }
            }
        } else {
            // Empty corner in 2P / 3P games preserves exact 114 pt height for 0.0 px board stability
            Color.clear
                .frame(width: 142, height: Self.fixedUnitHeight)
                .allowsHitTesting(false)
        }
    }

    // MARK: - Circular Portrait Avatar + Green Pie-Slice Countdown Timer

    private func circularAvatar(for config: PlayerSeatConfig) -> some View {
        let teamColor = RoyalTokens.color(for: seat)
        let symbol = config.controller == .bot
            ? "cpu.fill"
            : (avatarSymbolName ?? "person.fill")

        return ZStack {
            Circle()
                .fill(
                    LinearGradient(
                        colors: [
                            Color(red: 0.99, green: 0.86, blue: 0.36),
                            Color(red: 0.74, green: 0.50, blue: 0.10)
                        ],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                )

            Circle()
                .fill(
                    LinearGradient(
                        colors: [
                            Color(red: 0.24, green: 0.16, blue: 0.30),
                            Color(red: 0.14, green: 0.09, blue: 0.19)
                        ],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                )
                .padding(4)

            Image(systemName: symbol)
                .font(.system(size: 22, weight: .bold))
                .foregroundStyle(config.controller == .bot ? Color.white.opacity(0.92) : RoyalTokens.softGold)
                .clipShape(Circle().inset(by: 4))

            if isActiveTurn && timerModel.isActive && timerModel.activeSeat == seat {
                RadialPieWedgeShape(progress: timerModel.progress)
                    .fill(
                        (timerModel.progress < 0.22 ? RoyalTokens.dangerCrimson : Color(red: 0.22, green: 0.94, blue: 0.28))
                            .opacity(0.66)
                    )
                    .padding(4)
            }

            Circle()
                .strokeBorder(teamColor, lineWidth: 3.5)
                .padding(2.5)
        }
        .frame(width: 58, height: 58)
        .shadow(color: .black.opacity(0.45), radius: 3, x: 0, y: 2)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(config.name), \(seat.defaultName)\(isActiveTurn ? ", active turn" : "")")
    }

    // MARK: - Persistent 75x66 Dice Pod Slot Anchor + Inactive Dimmed Last-Roll Pod

    private var dicePodSlotAnchor: some View {
        ZStack {
            if isActiveTurn {
                // The single persistent pre-warmed `DiceTrayRealityView` floats directly over this exact 75x66 rect!
                Color.clear
            } else if let lastFace = lastRolledFace {
                ZStack {
                    LudoStarSpeechPodShape(pointerOnLeft: isLeftColumn)
                        .fill(RoyalTokens.color(for: seat).opacity(0.34))

                    StaticBeveledDieFaceView(face: lastFace, dimmed: true)
                        .padding(.top, 10)
                        .padding(.bottom, 10)
                        .padding(.leading, isLeftColumn ? (DiceTrayRealityView.pointerWidth + 10) : 10)
                        .padding(.trailing, isLeftColumn ? 10 : (DiceTrayRealityView.pointerWidth + 10))
                }
                .allowsHitTesting(false)
            } else {
                LudoStarSpeechPodShape(pointerOnLeft: isLeftColumn)
                    .fill(Color.black.opacity(0.18))
                    .allowsHitTesting(false)
            }
        }
        .frame(width: DiceTrayRealityView.podWidth, height: DiceTrayRealityView.podHeight)
        .background(
            GeometryReader { geo in
                Color.clear.preference(
                    key: CornerDiceSlotFramesKey.self,
                    value: [seat: geo.frame(in: .named("MatchRootSpace"))]
                )
            }
        )
    }

    // MARK: - Fixed 20pt Player Name + 4 Crown Pips + Capture-Gate Status Badge

    private func nameAndProgressRow(_ name: String) -> some View {
        HStack(spacing: 5) {
            Text(name)
                .font(.system(size: 12, weight: .bold, design: .rounded))
                .foregroundStyle(.white)
                .lineLimit(1)

            // Crown finish pips (4 in Classic/Arrow/Master, 1 in Quick)
            HStack(spacing: 2) {
                ForEach(0..<max(1, requiredPawnsCount), id: \.self) { idx in
                    Circle()
                        .fill(idx < finishedPawnsCount ? RoyalTokens.burnishedGold : Color.white.opacity(0.22))
                        .frame(width: 5.5, height: 5.5)
                }
            }

            // Capture-Gate unlock crossed-swords / lock indicator (Quick & Master)
            if enforcesCaptureGate {
                Image(systemName: isCaptureGateUnlocked ? "shield.checkered" : "lock.fill")
                    .font(.system(size: 9, weight: .heavy))
                    .foregroundStyle(isCaptureGateUnlocked ? RoyalTokens.successEmerald : RoyalTokens.warningAmber)
                    .accessibilityLabel(isCaptureGateUnlocked ? "Home Gate Unlocked" : "Home Gate Locked")
            }

            if showRiskMicroDot {
                Circle()
                    .fill(Color.white.opacity(0.28))
                    .frame(width: 4, height: 4)
                    .accessibilityHidden(true)
            }
        }
        .padding(.horizontal, 7)
        .frame(height: 20)
        .background(Color.black.opacity(0.32), in: Capsule())
    }

    // MARK: - Permanently Reserved 24pt Queued Dice Strip (`0.0 px` Vertical Board Shift!)

    private var reservedQueuedDiceStrip: some View {
        ZStack(alignment: isLeftColumn ? .leading : .trailing) {
            if !burnedTripleSixRolls.isEmpty {
                // 380 ms crimson horizontal shake + fade on [6, 6, 6] burn
                HStack(spacing: 5) {
                    ForEach(Array(burnedTripleSixRolls.enumerated()), id: \.offset) { _, face in
                        StaticBeveledDieFaceView(face: face, crimsonBurned: true)
                            .frame(width: 22, height: 22)
                            .overlay(
                                RoundedRectangle(cornerRadius: 5, style: .continuous)
                                    .strokeBorder(RoyalTokens.dangerCrimson, lineWidth: 1.5)
                            )
                    }
                }
                .offset(x: sin(burnShakePhase * .pi * 6.0) * 7.0)
                .opacity(burnOpacity)
                .allowsHitTesting(false)
            } else if isActiveTurn && !pendingRolls.isEmpty {
                HStack(spacing: 2) {
                    ForEach(Array(pendingRolls.enumerated()), id: \.offset) { idx, face in
                        let isSelected = (idx == selectedRollIndex)
                        Button {
                            onSelectPendingRoll(idx)
                        } label: {
                            ZStack {
                                StaticBeveledDieFaceView(face: face, dimmed: false)
                                    .frame(width: 22, height: 22)
                                    .overlay(
                                        RoundedRectangle(cornerRadius: 5, style: .continuous)
                                            .strokeBorder(
                                                isSelected ? RoyalTokens.burnishedGold : Color.clear,
                                                lineWidth: 2.2
                                            )
                                    )
                                    .shadow(
                                        color: isSelected ? RoyalTokens.burnishedGold.opacity(0.75) : .black.opacity(0.35),
                                        radius: isSelected ? 4 : 1,
                                        x: 0,
                                        y: 1
                                    )
                                    .scaleEffect(isSelected ? 1.08 : 0.96)
                            }
                            // >= 44pt vertical hit expansion while keeping compact 24pt visual strip height!
                            .frame(width: 32, height: 44)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("Queued die \(face)\(isSelected ? ", selected" : "")")
                    }
                }
                .frame(height: 24)
            } else {
                Color.clear
            }
        }
        .frame(height: 24)
    }

    private func emoteSpeechBubble(_ emote: TabletopEmote) -> some View {
        HStack(spacing: 5) {
            Image(systemName: emote.systemSymbolName)
                .font(.system(size: 12, weight: .bold))
                .foregroundStyle(RoyalTokens.burnishedGold)
            Text(emote.shortText)
                .font(.system(size: 11, weight: .heavy, design: .rounded))
                .foregroundStyle(.white)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 5)
        .background(
            Capsule()
                .fill(Color(red: 0.16, green: 0.10, blue: 0.22).opacity(0.96))
        )
        .overlay(
            Capsule()
                .strokeBorder(RoyalTokens.burnishedGold, lineWidth: 1.5)
        )
        .shadow(color: .black.opacity(0.45), radius: 3, x: 0, y: 2)
        .allowsHitTesting(false)
    }
}

/// Iconic Ludo Star animated glossy green-and-gold arrow pointing straight at the active human player's Dice Pod!
struct LudoStarRollPromptArrow: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let pointsUp: Bool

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
