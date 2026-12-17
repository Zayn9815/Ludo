import SwiftUI
import LudoCore

/// Authentic Ludo Star live match screen (`IMG_1406`, `IMG_1409`–`IMG_1412`):
/// - Deep Royal Plum Damask wallpaper (`LudoStarDamaskBackground`)
/// - Top-left rounded-square beveled Exit Door & Settings Gear buttons (+ Logs quick button)
/// - Top corner player pods (Green TL & Yellow TR) with circular silhouette avatars & speech-bubble Dice Pods
/// - Full-width edge-to-edge 3D Ludo Star board with bouncing green roll arrow & center translucent toast bar
/// - Bottom corner player pods (Red BL & Blue BR) with mini rolled-dice strip, pie-slice countdown, & 3D Dice Pods
/// - Dedicated bottom Stealth Bezel zone cleanly separated below the player pods.
struct MatchScreenView: View {
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    let viewModel: MatchViewModel
    let coordinator: AppCoordinator

    @State private var showExitConfirmation: Bool = false

    var body: some View {
        let state = viewModel.matchState
        let is3DPaused = coordinator.isBackground3DPaused || scenePhase != .active

        ZStack {
            LudoStarDamaskBackground()

            VStack(spacing: 0) {
                // Top-left Exit & Settings buttons matching IMG_1409–IMG_1412
                topHUDRow(state: state)
                    .padding(.horizontal, 12)
                    .padding(.top, 4)

                Spacer(minLength: 6)

                // Top Corner Players: Seat 1 (Green, Top-Left) & Seat 2 (Yellow, Top-Right)
                HStack(alignment: .bottom) {
                    cornerUnit(for: .green, isTopRow: true, isLeftColumn: true, state: state, is3DPaused: is3DPaused)
                    Spacer(minLength: 8)
                    cornerUnit(for: .yellow, isTopRow: true, isLeftColumn: false, state: state, is3DPaused: is3DPaused)
                }
                .padding(.horizontal, 10)
                .padding(.bottom, 6)

                // Edge-to-Edge 3D Ludo Star Board + Bouncing Green Arrow + Center Toast Bar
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

                    // Center horizontal translucent toast bar matching IMG_1409
                    if let banner = viewModel.statusBanner {
                        Text(banner)
                            .font(.system(size: 14, weight: .bold))
                            .foregroundStyle(.white)
                            .multilineTextAlignment(.center)
                            .padding(.vertical, 8)
                            .frame(maxWidth: .infinity)
                            .background(
                                LinearGradient(
                                    colors: [
                                        Color.black.opacity(0.15),
                                        Color.black.opacity(0.78),
                                        Color.black.opacity(0.78),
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

                    // Iconic Ludo Star bouncing glossy green arrow pointing straight at the active Dice Pod!
                    if viewModel.canHumanRollNow {
                        rollArrowOverlay(activeSeat: state.activeSeat)
                    }
                }

                // Bottom Corner Players: Seat 0 (Red, Bottom-Left) & Seat 3 (Blue, Bottom-Right)
                HStack(alignment: .top) {
                    cornerUnit(for: .red, isTopRow: false, isLeftColumn: true, state: state, is3DPaused: is3DPaused)
                    Spacer(minLength: 8)
                    cornerUnit(for: .blue, isTopRow: false, isLeftColumn: false, state: state, is3DPaused: is3DPaused)
                }
                .padding(.horizontal, 10)
                .padding(.top, 6)

                // Open bottom damask margin matching IMG_1409 (and keeping Stealth Bottom Strip 100% clear of Dice Pods!)
                Spacer(minLength: 44)
            }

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
                    onPlayAgain: { viewModel.restartMatch() },
                    onReturnLobby: { coordinator.exitMatchToLobby() }
                )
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
    }

    private func topHUDRow(state: MatchState) -> some View {
        HStack(spacing: 10) {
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

            // Subtle non-intrusive mode badge + 1-tap Diagnostic Logs button if needed
            HStack(spacing: 8) {
                Text(state.config.variant.title.uppercased())
                    .font(.system(size: 11, weight: .heavy))
                    .foregroundStyle(RoyalTokens.softGold)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 6)
                    .background(Color.black.opacity(0.32), in: Capsule())
                    .overlay(Capsule().strokeBorder(RoyalTokens.subtleRim, lineWidth: 1))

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

    private func cornerUnit(
        for seat: Seat,
        isTopRow: Bool,
        isLeftColumn: Bool,
        state: MatchState,
        is3DPaused: Bool
    ) -> some View {
        let isActive = (state.activeSeat == seat && state.turnPhase != .matchFinished)
        return CornerPlayerPodView(
            seatConfig: state.config.seatConfig(for: seat),
            seat: seat,
            isTopRow: isTopRow,
            isLeftColumn: isLeftColumn,
            isActiveTurn: isActive,
            showIdleCrownInPod: isActive && viewModel.showIdleCrownInActivePod,
            canHumanRoll: isActive && viewModel.canHumanRollNow,
            lastRolledFace: viewModel.lastRollBySeat[seat],
            currentTurnRolls: isActive ? viewModel.currentTurnRolls : [],
            cosmetics: coordinator.settings.cosmetics,
            diceAnimator: viewModel.diceAnimator,
            timerModel: viewModel.timerModel,
            is3DPaused: is3DPaused,
            showRiskMicroDot: isActive && viewModel.shouldShowRiskMicroTellDot,
            onDicePodTouchDown: { nowMs in
                viewModel.handleDicePodTouchDown(atMs: nowMs)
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
