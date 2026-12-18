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

/// Brand-new Ludo Star Revamp Corner Player Pod with strict fixed `114 pt` height (`0.0 px` board jump):
/// - Vibrant `dice_layer_{seat}_9slice` speech-bubble dice chamber
/// - Measured 60 fps choreography (`diceActive` 0.083s, `diceInactive` 0.167s, `playerTurnNudge` ±4 deg)
/// - Ornate golden Avatar Frame with painted Lion King portrait + green countdown ring + Voice speaking halo
/// - 3 Glossy Red Turn-Miss Hearts (non-kicking visual cue in v1)
/// - 2v2 Dice Sharing crown pill & Duo Dash flame streak badge (`Lv 1..4`)
/// - Animated Super Reactions (2.5s) & Quick-Chat speech bubbles.
struct CornerPlayerPodView: View {
    static let fixedUnitHeight: CGFloat = 114

    let seatConfig: PlayerSeatConfig?
    let seat: Seat
    let avatarSymbolName: String?
    let avatarPaintedAsset: String?
    let profileFrame: ProfileFrameTheme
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
    let missedTurnsCount: Int
    let isDiceSharingActive: Bool
    let duoDashLevel: Int
    let isSpeaking: Bool
    let turnNudgeNonce: Int
    let activeReaction: ActiveSeatReaction?
    let timerModel: TurnTimerModel
    let showRiskMicroDot: Bool
    let onSelectPendingRoll: (Int) -> Void

    @State private var burnShakePhase: CGFloat = 0
    @State private var burnOpacity: Double = 1.0
    @State private var nudgeAngle: Double = 0

    var body: some View {
        if let seatConfig {
            VStack(alignment: isLeftColumn ? .leading : .trailing, spacing: 2) {
                if !isTopRow {
                    reservedQueuedDiceStrip
                    nameAndStatusRow(seatConfig.name)
                }

                HStack(spacing: 7) {
                    if isLeftColumn {
                        ornateAvatarUnit(for: seatConfig)
                        dicePodSlotAnchor
                    } else {
                        dicePodSlotAnchor
                        ornateAvatarUnit(for: seatConfig)
                    }
                }
                .frame(height: DiceTrayRealityView.podHeight)

                if isTopRow {
                    nameAndStatusRow(seatConfig.name)
                    reservedQueuedDiceStrip
                }
            }
            .frame(height: Self.fixedUnitHeight)
            .overlay(alignment: isTopRow ? .bottom : .top) {
                if let activeReaction {
                    reactionBubble(activeReaction)
                        .offset(y: isTopRow ? 28 : -28)
                        .transition(.scale(scale: 0.65).combined(with: .opacity))
                        .zIndex(20)
                }
            }
            .animation(AnimationTimingSpec.backOutPop, value: activeReaction)
            .onChange(of: turnNudgeNonce) { _, _ in
                guard isActiveTurn else { return }
                // Exact `playerTurnNudge` (0.333 s ±4 deg)
                Task { @MainActor in
                    withAnimation(.easeInOut(duration: 0.08)) { nudgeAngle = 4.5 }
                    try? await Task.sleep(for: .milliseconds(80))
                    withAnimation(.easeInOut(duration: 0.09)) { nudgeAngle = -4.5 }
                    try? await Task.sleep(for: .milliseconds(90))
                    withAnimation(.easeInOut(duration: 0.08)) { nudgeAngle = 2.5 }
                    try? await Task.sleep(for: .milliseconds(80))
                    withAnimation(.easeOut(duration: 0.083)) { nudgeAngle = 0 }
                }
            }
            .onChange(of: burnedTripleSixRolls) { _, newBurned in
                guard !newBurned.isEmpty else {
                    burnShakePhase = 0
                    burnOpacity = 1.0
                    return
                }
                burnShakePhase = 0
                burnOpacity = 1.0
                withAnimation(.linear(duration: 0.34)) { burnShakePhase = 1.0 }
                withAnimation(.easeIn(duration: 0.38)) { burnOpacity = 0.08 }
            }
        } else {
            Color.clear
                .frame(width: 146, height: Self.fixedUnitHeight)
                .allowsHitTesting(false)
        }
    }

    // MARK: - Ornate Golden Avatar + Countdown Ring + 3 Turn-Miss Hearts

    private func ornateAvatarUnit(for config: PlayerSeatConfig) -> some View {
        let isTimerRunning = isActiveTurn && timerModel.isActive && timerModel.activeSeat == seat
        let frameBorderColor: Color = {
            switch profileFrame {
            case .rubyCrown:       return ArcadePalette.rubyButton.top
            case .sapphireDiamond: return ArcadePalette.skyButton.top
            case .titanImperial:   return ArcadePalette.amethystButton.top
            case .classicGold:     return ArcadePalette.goldBright
            }
        }()

        return ZStack(alignment: .bottom) {
            ZStack {
                if isSpeaking {
                    Circle()
                        .strokeBorder(ArcadePalette.emeraldButton.top, lineWidth: 3)
                        .frame(width: 60, height: 60)
                        .opacity(0.85)
                }

                // Ornate gold & seat-colored medallion base
                Circle()
                    .fill(
                        LinearGradient(
                            colors: [ArcadePalette.seatColor(seat), ArcadePalette.seatDarkColor(seat)],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )
                    .frame(width: 54, height: 54)
                    .overlay {
                        if isTimerRunning {
                            RadialPieWedgeShape(progress: timerModel.progress)
                                .fill(
                                    timerModel.remainingSeconds <= 5
                                        ? ArcadePalette.rubyButton.top
                                        : ArcadePalette.emeraldButton.top
                                )
                                .frame(width: 54, height: 54)
                                .clipShape(Circle())
                        }
                    }
                    .overlay {
                        Circle()
                            .strokeBorder(
                                isActiveTurn ? ArcadePalette.goldBright : frameBorderColor.opacity(0.72),
                                lineWidth: isActiveTurn ? 2.6 : 1.8
                            )
                    }

                // Avatar Portrait (Painted Lion King or stylized crest)
                ZStack {
                    Circle()
                        .fill(ArcadePalette.plumCard)
                    if config.controller == .human, let painted = avatarPaintedAsset {
                        Image(painted)
                            .resizable()
                            .scaledToFill()
                            .clipShape(Circle())
                    } else {
                        Image(systemName: config.controller == .bot ? "cpu.fill" : (avatarSymbolName ?? "crown.fill"))
                            .font(.system(size: 20, weight: .black))
                            .foregroundStyle(ArcadePalette.goldLight)
                    }
                }
                .frame(width: 44, height: 44)
                .overlay(Circle().strokeBorder(.white.opacity(0.35), lineWidth: 1))

                if showRiskMicroDot {
                    Circle()
                        .fill(ArcadePalette.goldBright)
                        .frame(width: 5, height: 5)
                        .offset(x: 20, y: -20)
                }
            }
            .scaleEffect(isActiveTurn ? 1.04 : 0.94)
            .animation(
                isActiveTurn
                    ? AnimationTimingSpec.backOut(duration: AnimationTimingSpec.diceActive)
                    : .easeOut(duration: AnimationTimingSpec.diceInactive),
                value: isActiveTurn
            )

            // 3 Glossy Red Turn-Miss Hearts docked neatly beneath avatar rim
            HStack(spacing: 2) {
                ForEach(0..<3, id: \.self) { idx in
                    let alive = idx < max(0, 3 - missedTurnsCount)
                    Image(systemName: alive ? "heart.fill" : "heart")
                        .font(.system(size: 7.5, weight: .black))
                        .foregroundStyle(alive ? ArcadePalette.rubyButton.top : Color.white.opacity(0.28))
                        .shadow(color: .black.opacity(0.65), radius: 1, x: 0, y: 0.5)
                }
            }
            .padding(.horizontal, 5)
            .padding(.vertical, 1.5)
            .background(ArcadePalette.plumDeepest.opacity(0.88), in: Capsule())
            .overlay(Capsule().strokeBorder(ArcadePalette.goldBright.opacity(0.45), lineWidth: 0.8))
            .offset(y: 4)
        }
        .frame(width: 56, height: 60)
    }

    // MARK: - Speech-Bubble Dice Pod Anchor (`dice_layer_{seat}_9slice`)

    private var dicePodSlotAnchor: some View {
        let pointerLeft = isLeftColumn
        return ZStack {
            // Vibrant colored speech-bubble shell (`dice_layer_{seat}_9slice`)
            LudoStarSpeechPodShape(pointerOnLeft: pointerLeft)
                .fill(
                    LinearGradient(
                        colors: isActiveTurn
                            ? [ArcadePalette.seatColor(seat), ArcadePalette.seatDarkColor(seat)]
                            : [ArcadePalette.plumElevated.opacity(0.82), ArcadePalette.plumDeepest.opacity(0.90)],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                )
                .overlay {
                    LudoStarSpeechPodShape(pointerOnLeft: pointerLeft)
                        .strokeBorder(
                            isActiveTurn ? ArcadePalette.goldBright : Color.white.opacity(0.22),
                            lineWidth: isActiveTurn ? 2.2 : 1.2
                        )
                }

            // Inactive dimmed die preview (active seat floats the persistent 3D `DiceTrayRealityView` here)
            if !isActiveTurn {
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(Color.white.opacity(0.14))
                    .frame(width: 44, height: 44)
                    .overlay {
                        if let face = lastRolledFace {
                            Text("\(face)")
                                .font(ArcadeFont.display(22))
                                .foregroundStyle(.white.opacity(0.55))
                        } else {
                            Image(systemName: "crown.fill")
                                .font(.system(size: 16, weight: .bold))
                                .foregroundStyle(ArcadePalette.goldLight.opacity(0.38))
                        }
                    }
                    .offset(x: pointerLeft ? 4 : -4)
            }
        }
        .frame(width: DiceTrayRealityView.podWidth, height: DiceTrayRealityView.podHeight)
        .rotationEffect(.degrees(nudgeAngle))
        .background(
            GeometryReader { geo in
                Color.clear.preference(
                    key: CornerDiceSlotFramesKey.self,
                    value: [seat: geo.frame(in: .named("MatchRootSpace"))]
                )
            }
        )
    }

    // MARK: - Nameplate, Crown Pips, Dice Sharing & Duo Dash Badges

    private func nameAndStatusRow(_ name: String) -> some View {
        HStack(spacing: 4) {
            if !isLeftColumn {
                statusBadges
            }

            Text(name)
                .font(ArcadeFont.extraBold(11))
                .foregroundStyle(isActiveTurn ? ArcadePalette.goldLight : .white.opacity(0.82))
                .lineLimit(1)
                .shadow(color: .black.opacity(0.65), radius: 1, x: 0, y: 1)

            // Crown finish pips
            HStack(spacing: 2) {
                ForEach(0..<requiredPawnsCount, id: \.self) { idx in
                    Image(systemName: "crown.fill")
                        .font(.system(size: 8, weight: .black))
                        .foregroundStyle(idx < finishedPawnsCount ? ArcadePalette.goldBright : Color.white.opacity(0.22))
                }
            }

            if isLeftColumn {
                statusBadges
            }
        }
        .frame(height: 16)
    }

    @ViewBuilder
    private var statusBadges: some View {
        if isDiceSharingActive && isActiveTurn {
            Text("SHARE")
                .font(ArcadeFont.extraBold(8))
                .foregroundStyle(Color.black)
                .padding(.horizontal, 4)
                .padding(.vertical, 1)
                .background(ArcadePalette.goldBright, in: Capsule())
        }
        if duoDashLevel > 0 {
            HStack(spacing: 1) {
                Image(systemName: "flame.fill")
                    .font(.system(size: 8))
                Text("x\(duoDashLevel)")
                    .font(ArcadeFont.extraBold(8))
            }
            .foregroundStyle(.white)
            .padding(.horizontal, 4)
            .padding(.vertical, 1)
            .background(ArcadePalette.rubyButton.top, in: Capsule())
        }
        if enforcesCaptureGate {
            Image(systemName: isCaptureGateUnlocked ? "lock.open.fill" : "lock.fill")
                .font(.system(size: 9, weight: .black))
                .foregroundStyle(isCaptureGateUnlocked ? ArcadePalette.emeraldButton.top : ArcadePalette.goldRich)
        }
    }

    // MARK: - Fixed-Height Queued Roll Strip (`[6]`, `[6, 4]` — zero board jump!)

    private var reservedQueuedDiceStrip: some View {
        let displayRolls = burnedTripleSixRolls.isEmpty ? pendingRolls : burnedTripleSixRolls
        let isBurning = !burnedTripleSixRolls.isEmpty
        let shakeOffset: CGFloat = isBurning ? sin(burnShakePhase * .pi * 6.0) * 6.0 : 0

        return HStack(spacing: 5) {
            if isActiveTurn && !displayRolls.isEmpty {
                ForEach(Array(displayRolls.enumerated()), id: \.offset) { idx, face in
                    let isSelected = !isBurning && idx == selectedRollIndex
                    Button {
                        onSelectPendingRoll(idx)
                    } label: {
                        Text("\(face)")
                            .font(ArcadeFont.display(14))
                            .foregroundStyle(isBurning ? .white : (isSelected ? Color.black : .white))
                            .frame(width: 24, height: 22)
                            .background(
                                RoundedRectangle(cornerRadius: 7, style: .continuous)
                                    .fill(
                                        isBurning
                                            ? ArcadePalette.rubyButton.top
                                            : (isSelected ? ArcadePalette.goldBright : ArcadePalette.plumElevated)
                                    )
                            )
                            .overlay {
                                RoundedRectangle(cornerRadius: 7, style: .continuous)
                                    .strokeBorder(isSelected ? .white : ArcadePalette.goldBright.opacity(0.65), lineWidth: 1.5)
                            }
                    }
                    .buttonStyle(ArcadePressStyle())
                    .disabled(isBurning)
                }
            }
        }
        .offset(x: shakeOffset)
        .opacity(isBurning ? burnOpacity : 1.0)
        .frame(height: 24)
    }

    // MARK: - Quick-Chat & Animated 2.5s Super Reaction Speech Bubble

    private func reactionBubble(_ reaction: ActiveSeatReaction) -> some View {
        HStack(spacing: 5) {
            if let superRx = reaction.superReaction {
                Text(superRx.glyph)
                    .font(.system(size: 24))
                    .shadow(color: .black.opacity(0.35), radius: 2, x: 0, y: 1)
            } else if let symbol = reaction.symbolName {
                Image(systemName: symbol)
                    .font(.system(size: 13, weight: .black))
                    .foregroundStyle(ArcadePalette.goldBright)
            }
            Text(reaction.text)
                .font(ArcadeFont.extraBold(11))
                .foregroundStyle(.white)
                .lineLimit(1)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
        .background(
            Capsule()
                .fill(
                    LinearGradient(
                        colors: [ArcadePalette.plumMagenta, ArcadePalette.plumCard],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                )
        )
        .overlay(Capsule().strokeBorder(ArcadePalette.goldBright, lineWidth: 1.8))
        .shadow(color: .black.opacity(0.55), radius: 6, x: 0, y: 3)
    }
}
