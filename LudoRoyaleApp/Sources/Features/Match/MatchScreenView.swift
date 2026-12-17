import SwiftUI
import LudoCore

/// Main live 3D Match screen:
/// - Top Liquid Glass HUD cluster (Pause/Settings, Variant/Mode pill, Sound toggle)
/// - Top corner player pods (Green Seat 1 TL, Yellow Seat 2 TR)
/// - Focal ~16° 3D RealityKit 15x15 Board
/// - Bottom corner player pods (Red Seat 0 BL, Blue Seat 3 BR) flanking the generous bottom-center 3D Dice Tray/Pod
struct MatchScreenView: View {
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    let viewModel: MatchViewModel
    let coordinator: AppCoordinator

    var body: some View {
        let state = viewModel.matchState
        let activeColor = RoyalTokens.color(for: state.activeSeat)
        let is3DPaused = coordinator.isBackground3DPaused || scenePhase != .active

        ZStack {
            RoyalTokens.midnightBackdrop
                .ignoresSafeArea()

            VStack(spacing: RoyalTokens.Spacing.md) {
                topControlBar(state: state)

                // Top Corner Pods: Seat 1 (Green, Top-Left) & Seat 2 (Yellow, Top-Right)
                HStack(spacing: RoyalTokens.Spacing.sm) {
                    cornerPod(for: .green, state: state)
                    cornerPod(for: .yellow, state: state)
                }
                .padding(.horizontal, RoyalTokens.Spacing.md)

                // Focal 15x15 3D RealityKit Board
                ZStack(alignment: .top) {
                    BoardRealityView(
                        controller: viewModel.boardController,
                        cosmetics: coordinator.settings.cosmetics,
                        matchState: state,
                        isPaused: is3DPaused,
                        onTapPawn: { pawnId in
                            viewModel.handleTapPawn(pawnId)
                        }
                    )

                    if let banner = viewModel.statusBanner {
                        Text(banner)
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(RoyalTokens.champagneText)
                            .padding(.horizontal, RoyalTokens.Spacing.md)
                            .padding(.vertical, RoyalTokens.Spacing.sm)
                            .royalGlassCapsule(tint: activeColor, interactive: false)
                            .padding(.top, RoyalTokens.Spacing.sm)
                            .transition(reduceMotion ? .opacity : .move(edge: .top).combined(with: .opacity))
                            .allowsHitTesting(false)
                    }
                }
                .padding(.horizontal, RoyalTokens.Spacing.md)

                // Bottom Corner Pods flanking the dedicated bottom-center 3D Dice Tray/Pod
                HStack(alignment: .center, spacing: RoyalTokens.Spacing.sm) {
                    cornerPod(for: .red, state: state)

                    DiceTrayRealityView(
                        controller: viewModel.diceController,
                        animator: viewModel.diceAnimator,
                        cosmetics: coordinator.settings.cosmetics,
                        activeSeatColor: activeColor,
                        canRoll: viewModel.canHumanRollNow,
                        isPaused: is3DPaused,
                        onTouchDown: { nowMs in
                            viewModel.handleDicePodTouchDown(atMs: nowMs)
                        }
                    )

                    cornerPod(for: .blue, state: state)
                }
                .padding(.horizontal, RoyalTokens.Spacing.md)

                // Clean turn prompt footer above Home Indicator
                turnPromptFooter(state: state, activeColor: activeColor)
                    .padding(.bottom, RoyalTokens.Spacing.sm)
            }
            .padding(.top, RoyalTokens.Spacing.xs)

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
        .onChange(of: is3DPaused) { _, paused in
            viewModel.setPaused(paused)
        }
        .animation(reduceMotion ? nil : .easeOut(duration: 0.2), value: viewModel.statusBanner)
    }

    private func topControlBar(state: MatchState) -> some View {
        RoyalGlassContainer(spacing: RoyalTokens.Spacing.sm) {
            HStack(spacing: RoyalTokens.Spacing.sm) {
                Button {
                    coordinator.audio.playUITap()
                    coordinator.presentedSheet = .settings(inMatch: true)
                } label: {
                    Image(systemName: "pause.fill")
                        .font(.body.weight(.semibold))
                        .foregroundStyle(RoyalTokens.champagneText)
                        .frame(width: 44, height: 44)
                        .contentShape(Rectangle())
                }
                .royalGlassCapsule(interactive: true)
                .accessibilityLabel("Pause and Settings")

                Spacer(minLength: 4)

                HStack(spacing: RoyalTokens.Spacing.xs) {
                    Text(state.config.variant.title)
                        .font(.footnote.weight(.bold))
                        .foregroundStyle(RoyalTokens.softGold)
                    Text("•")
                        .foregroundStyle(RoyalTokens.champagneText.opacity(0.4))
                    Text(state.config.playMode.title)
                        .font(.footnote.weight(.medium))
                        .foregroundStyle(RoyalTokens.champagneText)
                }
                .padding(.horizontal, RoyalTokens.Spacing.lg)
                .frame(minHeight: 40)
                .royalGlassCapsule(interactive: false)

                Spacer(minLength: 4)

                Button {
                    coordinator.settings.soundEnabled.toggle()
                    if coordinator.settings.soundEnabled {
                        coordinator.audio.playUITap()
                    }
                } label: {
                    Image(systemName: coordinator.settings.soundEnabled ? "speaker.wave.2.fill" : "speaker.slash.fill")
                        .font(.body.weight(.semibold))
                        .foregroundStyle(RoyalTokens.champagneText)
                        .frame(width: 44, height: 44)
                        .contentShape(Rectangle())
                }
                .royalGlassCapsule(interactive: true)
                .accessibilityLabel(coordinator.settings.soundEnabled ? "Mute Sound Effects" : "Unmute Sound Effects")
            }
            .padding(.horizontal, RoyalTokens.Spacing.md)
        }
    }

    private func cornerPod(for seat: Seat, state: MatchState) -> some View {
        CornerPlayerPodView(
            seatConfig: state.config.seatConfig(for: seat),
            seat: seat,
            isActiveTurn: state.activeSeat == seat && state.turnPhase != .matchFinished,
            finishedCount: state.finishedCount(for: seat),
            requiredToWin: state.config.variant.pawnsRequiredToWin,
            is2v2: state.config.playMode == .teamUp2v2,
            timerModel: viewModel.timerModel,
            showRiskMicroDot: (state.activeSeat == seat) && viewModel.shouldShowRiskMicroTellDot
        )
    }

    private func turnPromptFooter(state: MatchState, activeColor: Color) -> some View {
        let activeName = state.config.seatConfig(for: state.activeSeat)?.name ?? state.activeSeat.defaultName
        let controlled = state.controlledSeatForCurrentTurn()
        let promptText: String
        if state.turnPhase == .matchFinished {
            promptText = "Match Completed"
        } else if viewModel.isDiceRolling {
            promptText = "\(activeName) Rolling..."
        } else if state.turnPhase == .awaitingMove {
            let suffix = (controlled != state.activeSeat) ? " (Partner's Soldiers)" : ""
            promptText = "\(activeName) — Choose a Soldier\(suffix)"
        } else if state.config.seatConfig(for: state.activeSeat)?.controller == .bot {
            promptText = "\(activeName) Thinking..."
        } else {
            promptText = "\(activeName) — Tap Dice to Roll"
        }

        return HStack(spacing: RoyalTokens.Spacing.sm) {
            Circle()
                .fill(activeColor)
                .frame(width: 8, height: 8)
            Text(promptText)
                .font(.footnote.weight(.semibold))
                .foregroundStyle(RoyalTokens.champagneText.opacity(0.90))
                .lineLimit(1)
        }
        .padding(.horizontal, RoyalTokens.Spacing.lg)
        .padding(.vertical, RoyalTokens.Spacing.sm)
        .background(
            Capsule()
                .fill(RoyalTokens.navyElevated.opacity(0.9))
        )
    }
}
