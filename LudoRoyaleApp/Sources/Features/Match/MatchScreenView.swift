import SwiftUI
import LudoCore

/// Authentic Ludo Star live match screen:
/// - Zero-jump fixed-height corner player pods (`0.0 px` board shift on `[6]`, `[6, 4]` queue updates)
/// - Single persistent, pre-warmed `75x66 pt` `DiceTrayRealityView` mounted once at match root and floated
///   to the active player's corner slot via `CornerDiceSlotFramesKey` (eliminating `Tap 0` Metal cold-start stalls)
/// - Collapsible vector tabletop quick-emote bar (zero Unicode emojis in UI chrome)
/// - Dedicated `44 pt` bottom margin keeping `StealthTapOverlayView` (`lowerBottomStrip`) clear of Dice Pods.
struct MatchScreenView: View {
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    let viewModel: MatchViewModel
    let coordinator: AppCoordinator

    @State private var showExitConfirmation: Bool = false
    @State private var cornerDiceSlotFrames: [Seat: CGRect] = [:]

    var body: some View {
        let state = viewModel.matchState
        let is3DPaused = coordinator.isBackground3DPaused || scenePhase != .active
        let activeSeat = state.activeSeat
        let activePointerOnLeft = (activeSeat == .red || activeSeat == .green)

        GeometryReader { rootGeo in
            let activePodRect = resolvedActivePodRect(for: activeSeat, in: rootGeo.size)

            ZStack {
                LudoStarDamaskBackground()

                VStack(spacing: 0) {
                    // Top HUD Row: Exit, Settings, Variation Pill, Quick-Emote Toggle, Diagnostic Logs
                    topHUDRow(state: state)
                        .padding(.horizontal, 12)
                        .padding(.top, 4)

                    if viewModel.isEmoteBarExpanded {
                        quickEmoteTray
                            .padding(.horizontal, 12)
                            .padding(.top, 6)
                            .transition(.move(edge: .top).combined(with: .opacity))
                    }

                    Spacer(minLength: 4)

                    // Top Corner Players: Seat 1 (Green, Top-Left) & Seat 2 (Yellow, Top-Right)
                    HStack(alignment: .bottom) {
                        cornerUnit(for: .green, isTopRow: true, isLeftColumn: true, state: state)
                        Spacer(minLength: 8)
                        cornerUnit(for: .yellow, isTopRow: true, isLeftColumn: false, state: state)
                    }
                    .padding(.horizontal, 10)
                    .padding(.bottom, 4)

                    // Edge-to-Edge 3D Ludo Star Board + Bouncing Green Roll Arrow + Center Toast Bar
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

                        if let banner = viewModel.statusBanner {
                            Text(banner)
                                .font(.system(size: 14, weight: .heavy, design: .rounded))
                                .foregroundStyle(.white)
                                .multilineTextAlignment(.center)
                                .padding(.vertical, 8)
                                .frame(maxWidth: .infinity)
                                .background(
                                    LinearGradient(
                                        colors: [
                                            Color.black.opacity(0.15),
                                            Color.black.opacity(0.80),
                                            Color.black.opacity(0.80),
                                            Color.black.opacity(0.15)
                                        ],
                                        startPoint: .leading,
                                        endPoint: .trailing
                                    )
                                )
                                .overlay(alignment: .top) {
                                    Rectangle().fill(Color.white.opacity(0.28)).frame(height: 1)
                                }
                                .overlay(alignment: .bottom) {
                                    Rectangle().fill(Color.white.opacity(0.28)).frame(height: 1)
                                }
                                .padding(.horizontal, 12)
                                .allowsHitTesting(false)
                        }

                        if viewModel.canHumanRollNow {
                            rollArrowOverlay(activeSeat: activeSeat)
                        }
                    }

                    // Bottom Corner Players: Seat 0 (Red, Bottom-Left) & Seat 3 (Blue, Bottom-Right)
                    HStack(alignment: .top) {
                        cornerUnit(for: .red, isTopRow: false, isLeftColumn: true, state: state)
                        Spacer(minLength: 8)
                        cornerUnit(for: .blue, isTopRow: false, isLeftColumn: false, state: state)
                    }
                    .padding(.horizontal, 10)
                    .padding(.top, 4)

                    // Dedicated >= 44pt bottom damask clearance keeping Stealth Bottom Strip 100% clear of Dice Pods
                    Spacer(minLength: 44)
                }

                // ONE persistent, pre-warmed 3D RealityKit Dice Pod for the entire match lifecycle!
                // Never unmounted on Tap 0 or turn transitions; hidden via opacity only after match ends.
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

                // Invisible Stealth Bezel / Edge Zone (custom hitTest passes through all touches outside active zone or outside Stage 1)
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
        .confirmationDialog(
            "Save & Leave Match?",
            isPresented: $showExitConfirmation,
            titleVisibility: .visible
        ) {
            Button("Save & Return to Lobby") {
                coordinator.exitMatchToLobby()
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("Your match progress is automatically saved so you can resume anytime from the Lobby.")
        }
        .onChange(of: is3DPaused) { _, paused in
            viewModel.setPaused(paused)
        }
        .animation(reduceMotion ? nil : .easeOut(duration: 0.18), value: viewModel.statusBanner)
        .animation(reduceMotion ? nil : .spring(response: 0.24, dampingFraction: 0.80), value: viewModel.isEmoteBarExpanded)
    }

    /// Resolves the active seat's `75x66 pt` Dice Pod slot frame, providing a deterministic non-zero Frame-1
    /// fallback corner rect before `CornerDiceSlotFramesKey` delivers its first layout pass.
    private func resolvedActivePodRect(for seat: Seat, in rootSize: CGSize) -> CGRect {
        if let measured = cornerDiceSlotFrames[seat], measured.width > 10, measured.height > 10 {
            return measured
        }
        let w = max(320, rootSize.width)
        let h = max(640, rootSize.height)
        let isLeft = (seat == .red || seat == .green)
        let isTop = (seat == .green || seat == .yellow)
        let cx: CGFloat = isLeft ? 113 : (w - 113)
        let cy: CGFloat = isTop ? 128 : (h - 112)
        return CGRect(
            x: cx - DiceTrayRealityView.podWidth * 0.5,
            y: cy - DiceTrayRealityView.podHeight * 0.5,
            width: DiceTrayRealityView.podWidth,
            height: DiceTrayRealityView.podHeight
        )
    }

    private func topHUDRow(state: MatchState) -> some View {
        HStack(spacing: 8) {
            LudoStarTopSquareButton(
                systemName: "rectangle.portrait.and.arrow.right",
                accessibilityTitle: "Save and Exit Match"
            ) {
                coordinator.audio.playUITap()
                showExitConfirmation = true
            }

            LudoStarTopSquareButton(
                systemName: "gearshape.fill",
                badgeAlert: AppLogger.shared.hasUnreadCrashOrError,
                accessibilityTitle: "Settings"
            ) {
                coordinator.audio.playUITap()
                coordinator.presentedSheet = .settings(inMatch: true)
            }

            Spacer()

            HStack(spacing: 8) {
                Text(state.config.variant.badgeLabel)
                    .font(.system(size: 11, weight: .black, design: .rounded))
                    .foregroundStyle(RoyalTokens.softGold)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 6)
                    .background(Color.black.opacity(0.34), in: Capsule())
                    .overlay(Capsule().strokeBorder(RoyalTokens.subtleRim, lineWidth: 1))

                LudoStarTopSquareButton(
                    systemName: viewModel.isEmoteBarExpanded ? "bubble.left.and.bubble.right.fill" : "bubble.left.fill",
                    accessibilityTitle: "Tabletop Quick Reactions"
                ) {
                    coordinator.audio.playUITap()
                    viewModel.isEmoteBarExpanded.toggle()
                }

                LudoStarTopSquareButton(
                    systemName: "doc.text.magnifyingglass",
                    badgeAlert: AppLogger.shared.hasUnreadCrashOrError,
                    accessibilityTitle: "Diagnostic and Crash Logs"
                ) {
                    coordinator.audio.playUITap()
                    coordinator.presentedSheet = .logs
                }
            }
        }
    }

    private var quickEmoteTray: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(TabletopEmote.allCases) { emote in
                    Button {
                        viewModel.sendHumanEmote(emote)
                    } label: {
                        HStack(spacing: 5) {
                            Image(systemName: emote.systemSymbolName)
                                .font(.system(size: 13, weight: .bold))
                                .foregroundStyle(RoyalTokens.burnishedGold)
                            Text(emote.shortText)
                                .font(.system(size: 12, weight: .bold, design: .rounded))
                                .foregroundStyle(.white)
                        }
                        .padding(.horizontal, 11)
                        .frame(minHeight: 38)
                        .background(
                            Capsule()
                                .fill(RoyalTokens.navyCard)
                        )
                        .overlay(
                            Capsule()
                                .strokeBorder(RoyalTokens.burnishedGold.opacity(0.55), lineWidth: 1.2)
                        )
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.vertical, 2)
        }
    }

    private func cornerUnit(
        for seat: Seat,
        isTopRow: Bool,
        isLeftColumn: Bool,
        state: MatchState
    ) -> some View {
        let isActive = (state.activeSeat == seat && state.turnPhase != .matchFinished)
        let seatCfg = state.config.seatConfig(for: seat)
        let primaryHumanSeat = state.config.seats.first(where: { $0.controller == .human })?.seat
        let avatarSymbol: String? = (seat == primaryHumanSeat)
            ? coordinator.profileStore.profile.avatar.systemSymbolName
            : nil

        return CornerPlayerPodView(
            seatConfig: seatCfg,
            seat: seat,
            avatarSymbolName: avatarSymbol,
            isTopRow: isTopRow,
            isLeftColumn: isLeftColumn,
            isActiveTurn: isActive,
            lastRolledFace: viewModel.lastRollBySeat[seat],
            pendingRolls: isActive ? state.pendingRolls : [],
            selectedRollIndex: isActive ? state.selectedRollIndex : 0,
            burnedTripleSixRolls: (viewModel.burningTripleSixSeat == seat) ? viewModel.burnedTripleSixRolls : [],
            finishedPawnsCount: state.finishedCount(for: seat),
            requiredPawnsCount: state.config.variant.pawnsRequiredToWin,
            enforcesCaptureGate: state.config.enforcesCaptureGate,
            isCaptureGateUnlocked: state.canEnterHomeStretch(for: seat),
            activeEmote: viewModel.activeEmoteBySeat[seat],
            timerModel: viewModel.timerModel,
            showRiskMicroDot: isActive && viewModel.shouldShowRiskMicroTellDot,
            onSelectPendingRoll: { index in
                viewModel.handleSelectPendingRollChip(at: index)
            }
        )
    }

    @ViewBuilder
    private func rollArrowOverlay(activeSeat: Seat) -> some View {
        let isTop = (activeSeat == .green || activeSeat == .yellow)
        let isLeft = (activeSeat == .red || activeSeat == .green)

        VStack {
            if isTop {
                HStack {
                    if isLeft {
                        LudoStarRollPromptArrow(pointsUp: true)
                            .padding(.leading, 88)
                        Spacer()
                    } else {
                        Spacer()
                        LudoStarRollPromptArrow(pointsUp: true)
                            .padding(.trailing, 88)
                    }
                }
                .offset(y: -18)
                Spacer()
            } else {
                Spacer()
                HStack {
                    if isLeft {
                        LudoStarRollPromptArrow(pointsUp: false)
                            .padding(.leading, 88)
                        Spacer()
                    } else {
                        Spacer()
                        LudoStarRollPromptArrow(pointsUp: false)
                            .padding(.trailing, 88)
                    }
                }
                .offset(y: 18)
            }
        }
        .allowsHitTesting(false)
    }
}
