import SwiftUI
import LudoCore

/// Brand-new Royal Plum-Magenta Arcade Match Screen:
/// - Full-bleed `ArcadeDamaskBackground` + `1.0 s` Match Entry FX + `0.667 s` `elasticOut` board reveal
/// - Persistent pre-warmed 3D `DiceTrayRealityView` wrapped in 3-layer `DiceAuraBackLayerView` & `DiceAuraFrontBurstView`
/// - Zero-jump fixed-height `114 pt` speech-bubble `CornerPlayerPodView`s
/// - Post-roll Undo & Special Undo (High 4-6 / Low 1-3) floating pill strip
/// - Tabbed 21 Quick-Chat Taunts & 8 Animated 2.5s Super Reactions tray + In-Match Voice HUD toggles
/// - Dedicated `>= 44 pt` bottom clearance keeping `StealthTapOverlayView` 100% clear of Dice Pods.
struct MatchScreenView: View {
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    let viewModel: MatchViewModel
    let coordinator: AppCoordinator

    @State private var showExitConfirmation: Bool = false
    @State private var cornerDiceSlotFrames: [Seat: CGRect] = [:]
    @State private var reactionTab: Int = 0 // 0 = Super Emojis, 1 = 21 Quick Chat

    var body: some View {
        let state = viewModel.matchState
        let is3DPaused = coordinator.isBackground3DPaused || scenePhase != .active
        let activeSeat = state.activeSeat
        let activePointerOnLeft = (activeSeat == .red || activeSeat == .green)

        GeometryReader { rootGeo in
            let activePodRect = resolvedActivePodRect(for: activeSeat, in: rootGeo.size)

            ZStack {
                ArcadeDamaskBackground()

                VStack(spacing: 0) {
                    // Top Arcade HUD Row
                    topHUDRow(state: state)
                        .padding(.horizontal, 12)
                        .padding(.top, 4)

                    if viewModel.isEmoteBarExpanded {
                        tabbedReactionDrawer
                            .padding(.horizontal, 12)
                            .padding(.top, 6)
                            .transition(.move(edge: .top).combined(with: .opacity))
                    }

                    // Floating Post-Roll Undo / Special Undo Bar (High 4-6 / Low 1-3) or Gentle Auto-Play Resume Pill
                    if viewModel.isLocalSeatInGentleAutoPlay {
                        gentleAutoPlayBanner
                            .padding(.top, 4)
                    } else if viewModel.canUndoCurrentRoll {
                        undoActionStrip
                            .padding(.top, 4)
                            .transition(.scale(scale: 0.85).combined(with: .opacity))
                    }

                    Spacer(minLength: 4)

                    // Top Corner Players: Green (TL) & Yellow (TR)
                    HStack(alignment: .bottom) {
                        cornerUnit(for: .green, isTopRow: true, isLeftColumn: true, state: state)
                        Spacer(minLength: 8)
                        cornerUnit(for: .yellow, isTopRow: true, isLeftColumn: false, state: state)
                    }
                    .padding(.horizontal, 10)
                    .padding(.bottom, 4)

                    // Carved-Wood Framed 3D Board + Center Royal Toast Banner
                    ZStack {
                        BoardRealityView(
                            controller: viewModel.boardController,
                            cosmetics: coordinator.settings.cosmetics,
                            matchState: state,
                            isPaused: is3DPaused,
                            onTapPawn: { pawnId in
                                viewModel.handleTapPawn(pawnId)
                            }
                        )
                        .padding(.horizontal, 6)
                        .scaleEffect(viewModel.boardEntered ? 1.0 : 0.84)
                        .animation(
                            reduceMotion ? .none : AnimationTimingSpec.elasticReveal(duration: AnimationTimingSpec.startingGameAnim),
                            value: viewModel.boardEntered
                        )

                        if let banner = viewModel.statusBanner {
                            Text(banner)
                                .font(ArcadeFont.display(16))
                                .foregroundStyle(.white)
                                .tracking(0.6)
                                .shadow(color: .black.opacity(0.65), radius: 2, x: 0, y: 2)
                                .multilineTextAlignment(.center)
                                .padding(.vertical, 8)
                                .padding(.horizontal, 18)
                                .background(
                                    Capsule()
                                        .fill(
                                            LinearGradient(
                                                colors: [ArcadePalette.rubyButton.top, ArcadePalette.plumMagenta],
                                                startPoint: .top,
                                                endPoint: .bottom
                                            )
                                        )
                                )
                                .overlay(Capsule().strokeBorder(ArcadePalette.goldBright, lineWidth: 2))
                                .shadow(color: .black.opacity(0.55), radius: 8, x: 0, y: 4)
                                .allowsHitTesting(false)
                                .transition(.scale(scale: 0.78).combined(with: .opacity))
                        }

                        // 1.0 s Match Entry FX Crest Reveal
                        if viewModel.showMatchEntryFX {
                            matchEntryFXBanner(state: state)
                                .transition(.scale(scale: 1.15).combined(with: .opacity))
                        }
                    }

                    // Bottom Corner Players: Red (BL) & Blue (BR)
                    HStack(alignment: .top) {
                        cornerUnit(for: .red, isTopRow: false, isLeftColumn: true, state: state)
                        Spacer(minLength: 8)
                        cornerUnit(for: .blue, isTopRow: false, isLeftColumn: false, state: state)
                    }
                    .padding(.horizontal, 10)
                    .padding(.top, 4)

                    // Dedicated >= 44 pt bottom clearance keeping Stealth Bottom Strip 100% clear of Dice Pods
                    Spacer(minLength: 44)
                }
                .animation(AnimationTimingSpec.backOutPop, value: viewModel.canUndoCurrentRoll)
                .animation(AnimationTimingSpec.backOutPop, value: viewModel.isEmoteBarExpanded)
                .animation(.easeOut(duration: 0.24), value: viewModel.showMatchEntryFX)

                // Layer 1 (Back): 3-Layer Dice Aura Back Ring (zero hit-testing, decoupled from T_total)
                DiceAuraBackLayerView(
                    theme: coordinator.settings.cosmetics.diceAura,
                    seat: activeSeat,
                    phase: viewModel.diceAuraPhase
                )
                .position(x: activePodRect.midX, y: activePodRect.midY)
                .opacity(state.turnPhase == .matchFinished ? 0.0 : 1.0)

                // Layer 2 (Middle): Persistent pre-warmed 3D RealityKit Dice Pod
                DiceTrayRealityView(
                    animator: viewModel.diceAnimator,
                    cosmetics: coordinator.settings.cosmetics,
                    seat: activeSeat,
                    pointerOnLeft: activePointerOnLeft,
                    showIdleCrownBadge: viewModel.showIdleCrownInActivePod,
                    canRoll: viewModel.canHumanRollNow,
                    isPaused: is3DPaused || state.turnPhase == .matchFinished,
                    onTouchDown: { nowMs in
                        viewModel.handleDicePodTouchDown(atMs: nowMs)
                    }
                )
                .position(x: activePodRect.midX, y: activePodRect.midY)
                .opacity(state.turnPhase == .matchFinished ? 0.0 : 1.0)
                .allowsHitTesting(state.turnPhase != .matchFinished)

                // Layer 3 (Front): 0.600s Normal Roll / 1.400s Six-Burst Front Aura Flare
                DiceAuraFrontBurstView(
                    theme: coordinator.settings.cosmetics.diceAura,
                    phase: viewModel.diceAuraPhase,
                    triggerId: viewModel.diceAuraBurstId
                )
                .position(x: activePodRect.midX, y: activePodRect.midY)
                .opacity(state.turnPhase == .matchFinished ? 0.0 : 1.0)

                // Invisible Stealth Bezel / Edge Zone (passes through all touches outside Stage 1)
                StealthTapOverlayView(
                    isActive: !is3DPaused
                        && viewModel.isStage1WindowOpen
                        && coordinator.settings.directorConfig.tapInputSurface == .stealthEdgeZone,
                    placement: coordinator.settings.directorConfig.stealthZonePlacement,
                    onStealthTouchDownMs: { nowMs in
                        viewModel.handleStealthEdgeTouchDown(atMs: nowMs)
                    }
                )
                .ignoresSafeArea()

                if let winner = state.winner {
                    VictoryOverlayView(
                        winner: winner,
                        matchState: state,
                        reward: viewModel.latestVictoryReward,
                        onPlayAgain: { viewModel.restartMatch() },
                        onReturnLobby: { coordinator.exitMatchToLobby() }
                    )
                }
            }
            .coordinateSpace(name: "MatchRootSpace")
            .onPreferenceChange(CornerDiceSlotFramesKey.self) { updatedFrames in
                cornerDiceSlotFrames.merge(updatedFrames) { _, latest in latest }
            }
        }
        .onChange(of: scenePhase) { _, newPhase in
            viewModel.setPaused(newPhase != .active || coordinator.isBackground3DPaused)
        }
        .onChange(of: coordinator.isBackground3DPaused) { _, paused in
            viewModel.setPaused(paused || scenePhase != .active)
        }
        .alert("Leave Match?", isPresented: $showExitConfirmation) {
            Button("Save & Lobby", role: .destructive) {
                coordinator.exitMatchToLobby()
            }
            Button("Keep Playing", role: .cancel) {}
        } message: {
            Text("Your progress is automatically saved so you can resume anytime from the Royal Lobby.")
        }
    }

    // MARK: - Top HUD Row

    private func topHUDRow(state: MatchState) -> some View {
        HStack(spacing: 8) {
            LudoStarTopSquareButton(
                systemName: "rectangle.portrait.and.arrow.right",
                accessibilityTitle: "Exit Match"
            ) {
                coordinator.audio.playUITap()
                showExitConfirmation = true
            }

            LudoStarTopSquareButton(
                systemName: "gearshape.fill",
                accessibilityTitle: "Match Settings"
            ) {
                coordinator.audio.playUITap()
                coordinator.presentedSheet = .settings(inMatch: true)
            }

            Spacer(minLength: 4)

            // Mode & Stake / 8-Min Timed Clock Center Ribbon
            VStack(spacing: 1) {
                HStack(spacing: 5) {
                    Text(state.config.variant.badgeLabel)
                        .font(ArcadeFont.display(13))
                        .foregroundStyle(ArcadePalette.goldLight)
                    if let code = state.config.onlineRoomCode {
                        Text("• #\(code)")
                            .font(ArcadeFont.extraBold(10))
                            .foregroundStyle(.white)
                    } else if let clockSec = viewModel.remainingTournamentSeconds {
                        Text(String(format: "• %02d:%02d", clockSec / 60, clockSec % 60))
                            .font(ArcadeFont.extraBold(11))
                            .foregroundStyle(clockSec <= 60 ? ArcadePalette.rubyButton.top : ArcadePalette.emeraldButton.top)
                            .monospacedDigit()
                    }
                }
                Text(state.config.betTier.title)
                    .font(ArcadeFont.bold(8.5))
                    .foregroundStyle(.white.opacity(0.75))
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 5)
            .background(ArcadePalette.plumHudBar.opacity(0.92), in: Capsule())
            .overlay(Capsule().strokeBorder(ArcadePalette.goldBright.opacity(0.72), lineWidth: 1.5))

            Spacer(minLength: 4)

            // In-Match Voice HUD (Mic & Speaker Toggles backed by VoiceTransportProtocol)
            LudoStarTopSquareButton(
                systemName: viewModel.isVoiceMicMuted ? "mic.slash.fill" : "mic.fill",
                tint: viewModel.isVoiceMicMuted ? .white.opacity(0.65) : ArcadePalette.emeraldButton.top,
                accessibilityTitle: "Toggle Voice Microphone"
            ) {
                viewModel.toggleVoiceMic()
            }

            LudoStarTopSquareButton(
                systemName: "face.smiling.fill",
                tint: viewModel.isEmoteBarExpanded ? ArcadePalette.goldBright : ArcadePalette.goldLight,
                accessibilityTitle: "Quick Chat & Super Reactions"
            ) {
                coordinator.audio.playUITap()
                viewModel.isEmoteBarExpanded.toggle()
            }
        }
    }

    // MARK: - Post-Roll Undo & Special Undo Bar (High 4-6 / Low 1-3)

    private var undoActionStrip: some View {
        let profile = coordinator.profileStore.profile
        return HStack(spacing: 8) {
            undoChipButton(
                title: "UNDO",
                count: profile.normalUndoCards,
                ramp: ArcadePalette.skyButton
            ) {
                viewModel.performUndo(kind: .normal)
            }
            undoChipButton(
                title: "HIGH 4-6",
                count: profile.highUndoCards,
                ramp: ArcadePalette.goldButton
            ) {
                viewModel.performUndo(kind: .highDice)
            }
            undoChipButton(
                title: "LOW 1-3",
                count: profile.lowUndoCards,
                ramp: ArcadePalette.amethystButton
            ) {
                viewModel.performUndo(kind: .lowDice)
            }
        }
        .padding(.horizontal, 14)
    }

    private func undoChipButton(title: String, count: Int, ramp: ArcadePalette.ButtonRamp, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 4) {
                Image(systemName: "arrow.uturn.backward.circle.fill")
                    .font(.system(size: 12, weight: .black))
                Text(title)
                    .font(ArcadeFont.extraBold(10))
                Text("(\(count))")
                    .font(ArcadeFont.bold(9))
                    .opacity(0.85)
            }
            .foregroundStyle(ramp.text)
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
            .background(
                LinearGradient(colors: [ramp.top, ramp.bottom], startPoint: .top, endPoint: .bottom),
                in: Capsule()
            )
            .overlay(Capsule().strokeBorder(ramp.border, lineWidth: 1.4))
            .shadow(color: .black.opacity(0.35), radius: 3, x: 0, y: 2)
        }
        .buttonStyle(ArcadePressStyle())
    }

    private var gentleAutoPlayBanner: some View {
        Button {
            viewModel.resumeHumanControlFromAutoPlay()
        } label: {
            HStack(spacing: 6) {
                Image(systemName: "sparkles")
                Text("AUTO-PLAY ACTIVE • TAP TO RESUME CONTROL")
                    .font(ArcadeFont.extraBold(10.5))
            }
            .foregroundStyle(Color.black)
            .padding(.horizontal, 14)
            .padding(.vertical, 6)
            .background(ArcadePalette.goldBright, in: Capsule())
            .shadow(color: .black.opacity(0.45), radius: 4, x: 0, y: 2)
        }
        .buttonStyle(ArcadePressStyle())
    }

    // MARK: - Tabbed 21 Quick-Chat Taunts & 8 Animated Super Reactions Drawer

    private var tabbedReactionDrawer: some View {
        VStack(spacing: 8) {
            HStack(spacing: 8) {
                reactionTabPill(title: "SUPER EMOJIS (8)", index: 0)
                reactionTabPill(title: "QUICK CHAT (21)", index: 1)
            }

            if reactionTab == 0 {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(SuperReaction.allCases) { rx in
                            Button {
                                viewModel.sendHumanSuperReaction(rx)
                            } label: {
                                VStack(spacing: 2) {
                                    Text(rx.glyph)
                                        .font(.system(size: 24))
                                    Text(rx.title)
                                        .font(ArcadeFont.bold(9))
                                        .foregroundStyle(.white)
                                }
                                .frame(width: 62, height: 52)
                                .background(ArcadePalette.plumCard, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                                .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(ArcadePalette.goldBright.opacity(0.65), lineWidth: 1.2))
                            }
                            .buttonStyle(ArcadePressStyle())
                        }
                    }
                }
            } else {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 6) {
                        ForEach(QuickChatTaunt.all21) { taunt in
                            Button {
                                viewModel.sendHumanQuickChat(taunt)
                            } label: {
                                Text(taunt.text)
                                    .font(ArcadeFont.bold(11))
                                    .foregroundStyle(.white)
                                    .padding(.horizontal, 11)
                                    .padding(.vertical, 7)
                                    .background(ArcadePalette.plumElevated, in: Capsule())
                                    .overlay(Capsule().strokeBorder(ArcadePalette.goldBright.opacity(0.55), lineWidth: 1))
                            }
                            .buttonStyle(ArcadePressStyle())
                        }
                    }
                }
            }
        }
        .padding(10)
        .background(ArcadePalette.plumHudBar.opacity(0.95), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(ArcadePalette.goldBright.opacity(0.75), lineWidth: 1.5))
    }

    private func reactionTabPill(title: String, index: Int) -> some View {
        let active = (reactionTab == index)
        return Button {
            coordinator.audio.playUITap()
            reactionTab = index
        } label: {
            Text(title)
                .font(ArcadeFont.extraBold(10))
                .foregroundStyle(active ? Color.black : .white.opacity(0.8))
                .frame(maxWidth: .infinity)
                .padding(.vertical, 5)
                .background(active ? ArcadePalette.goldBright : ArcadePalette.plumDeepest, in: Capsule())
        }
        .buttonStyle(.plain)
    }

    // MARK: - 1.0 s Match Entry FX Overlay

    private func matchEntryFXBanner(state: MatchState) -> some View {
        VStack(spacing: 6) {
            Image("arcade_royal_crown")
                .resizable()
                .scaledToFit()
                .frame(width: 74, height: 74)
            Text(state.config.variant.title.uppercased())
                .font(ArcadeFont.display(26))
                .foregroundStyle(ArcadePalette.goldLight)
                .shadow(color: .black.opacity(0.75), radius: 3, x: 0, y: 2)
            Text(coordinator.settings.cosmetics.entryFX.title.uppercased())
                .font(ArcadeFont.extraBold(10))
                .foregroundStyle(.white)
                .tracking(1.2)
        }
        .padding(.horizontal, 28)
        .padding(.vertical, 16)
        .background(
            ArcadeVelvetCard(
                topColor: ArcadePalette.plumMagenta,
                bottomColor: ArcadePalette.plumDeepest,
                borderWidth: 2.5,
                cornerRadius: 22,
                shineEnabled: true
            ) { Color.clear }
        )
        .allowsHitTesting(false)
    }

    // MARK: - Corner Unit Helper

    private func cornerUnit(for seat: Seat, isTopRow: Bool, isLeftColumn: Bool, state: MatchState) -> some View {
        let cfg = state.config.seatConfig(for: seat)
        let isActive = (state.activeSeat == seat && state.turnPhase != .matchFinished)
        let isBurnSeat = (viewModel.burningTripleSixSeat == seat)
        let profile = coordinator.profileStore.profile
        let isPrimaryHuman = (cfg?.controller == .human && seat == state.config.seats.first(where: { $0.controller == .human })?.seat)

        return CornerPlayerPodView(
            seatConfig: cfg,
            seat: seat,
            avatarSymbolName: isPrimaryHuman ? profile.avatar.systemSymbolName : nil,
            avatarPaintedAsset: isPrimaryHuman ? (profile.avatar.paintedAssetName ?? "arcade_avatar_lion") : nil,
            profileFrame: isPrimaryHuman ? coordinator.settings.cosmetics.profileFrame : .classicGold,
            isTopRow: isTopRow,
            isLeftColumn: isLeftColumn,
            isActiveTurn: isActive,
            lastRolledFace: viewModel.lastRollBySeat[seat],
            pendingRolls: isActive ? state.pendingRolls : [],
            selectedRollIndex: state.selectedRollIndex,
            burnedTripleSixRolls: isBurnSeat ? viewModel.burnedTripleSixRolls : [],
            finishedPawnsCount: state.finishedCount(for: seat),
            requiredPawnsCount: state.config.variant.pawnsRequiredToWin,
            enforcesCaptureGate: state.config.enforcesCaptureGate,
            isCaptureGateUnlocked: state.canEnterHomeStretch(for: seat),
            missedTurnsCount: state.missedTurnsBySeat[seat] ?? 0,
            isDiceSharingActive: state.isDiceSharingActive,
            duoDashLevel: state.config.playMode == .teamUp2v2 ? (state.duoDashStreakByTeam[seat.teamIndex] ?? 0) : 0,
            isSpeaking: viewModel.speakingSeats.contains(seat),
            turnNudgeNonce: viewModel.turnNudgeNonce,
            activeReaction: viewModel.activeReactionBySeat[seat],
            timerModel: viewModel.timerModel,
            showRiskMicroDot: isActive && viewModel.shouldShowRiskMicroTellDot,
            onSelectPendingRoll: { idx in
                viewModel.handleSelectPendingRollChip(at: idx)
            }
        )
    }

    private func resolvedActivePodRect(for seat: Seat, in size: CGSize) -> CGRect {
        if let rect = cornerDiceSlotFrames[seat], rect.width > 10 {
            return rect
        }
        let isLeft = (seat == .red || seat == .green)
        let isTop = (seat == .green || seat == .yellow)
        let x: CGFloat = isLeft ? 105 : max(105, size.width - 105)
        let y: CGFloat = isTop ? 130 : max(130, size.height - 135)
        return CGRect(
            x: x - DiceTrayRealityView.podWidth * 0.5,
            y: y - DiceTrayRealityView.podHeight * 0.5,
            width: DiceTrayRealityView.podWidth,
            height: DiceTrayRealityView.podHeight
        )
    }
}
