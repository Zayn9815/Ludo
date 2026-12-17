import SwiftUI
import QuartzCore
import RealityKit
import LudoCore

/// Full-width Ludo Star 3D board framed inside the iconic warm rounded 3D wood/stone table bezel
/// with zero-miss dual hit-testing (selective 3D `SpatialTapGesture` + deterministic 2D ray-to-board-plane fallback).
struct BoardRealityView: View {
    let controller: BoardSceneController
    let cosmetics: EquippedCosmetics
    let matchState: MatchState
    let isPaused: Bool
    let onTapPawn: (Int) -> Void

    @State private var lastDispatchedTapMs: Double = 0

    var body: some View {
        ZStack {
            // 3D lower wood/stone lip shadow matching IMG_1409
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .fill(bezelBottomLipColor)
                .offset(y: 4)

            // Warm rounded outer wood/stone frame matching equipped board theme
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .fill(bezelFrameGradient)

            GeometryReader { geo in
                let viewportSize = geo.size
                RealityView { content in
                    content.camera = .virtual
                    controller.buildSceneIfNeeded(cosmetics: cosmetics, state: matchState)
                    content.add(controller.rootAnchor)
                    let sub = content.subscribe(to: SceneEvents.Update.self) { [weak controller] event in
                        MainActor.assumeIsolated {
                            controller?.stepFrame(deltaTime: event.deltaTime)
                        }
                    }
                    controller.retainUpdateSubscription(sub)
                } update: { _ in
                    controller.isPaused = isPaused
                    controller.syncBoardSurface(theme: cosmetics.board, state: matchState)
                    controller.applySoldierTheme(cosmetics.soldier, state: matchState)
                }
                .gesture(
                    SpatialTapGesture(coordinateSpace: .local)
                        .targetedToAnyEntity()
                        .onEnded { value in
                            if let pawnId = controller.pawnId(forTappedEntity: value.entity) {
                                dispatchPawnTapOnce(pawnId)
                            } else if let fallbackId = controller.resolvePawnIdFrom2DTap(at: value.location, viewportSize: viewportSize) {
                                dispatchPawnTapOnce(fallbackId)
                            }
                        }
                )
                .simultaneousGesture(
                    SpatialTapGesture(coordinateSpace: .local)
                        .onEnded { value in
                            // Fires whenever a tap misses 3D capsule geometry (e.g. grazed edge or crowded 4-pawn Safe Star)
                            if let fallbackId = controller.resolvePawnIdFrom2DTap(at: value.location, viewportSize: viewportSize) {
                                dispatchPawnTapOnce(fallbackId)
                            }
                        }
                )
                .clipShape(RoundedRectangle(cornerRadius: 9, style: .continuous))
            }
            .padding(6)
        }
        .aspectRatio(1.0, contentMode: .fit)
        .shadow(color: .black.opacity(0.45), radius: 8, x: 0, y: 5)
        .accessibilityLabel("Ludo Game Board")
    }

    private func dispatchPawnTapOnce(_ pawnId: Int) {
        let nowMs = CACurrentMediaTime() * 1000.0
        guard (nowMs - lastDispatchedTapMs) > 45.0 else { return }
        lastDispatchedTapMs = nowMs
        onTapPawn(pawnId)
    }

    private var bezelFrameGradient: LinearGradient {
        switch cosmetics.board {
        case .royalClassic, .mahoganyClub:
            return LinearGradient(
                colors: [Color(red: 0.55, green: 0.35, blue: 0.21), Color(red: 0.42, green: 0.25, blue: 0.14)],
                startPoint: .top,
                endPoint: .bottom
            )
        case .mughalMarble:
            return LinearGradient(
                colors: [Color(red: 0.88, green: 0.84, blue: 0.76), Color(red: 0.70, green: 0.64, blue: 0.54)],
                startPoint: .top,
                endPoint: .bottom
            )
        case .obsidianNeon:
            return LinearGradient(
                colors: [Color(red: 0.20, green: 0.22, blue: 0.28), Color(red: 0.10, green: 0.11, blue: 0.15)],
                startPoint: .top,
                endPoint: .bottom
            )
        case .imperialJade:
            return LinearGradient(
                colors: [Color(red: 0.34, green: 0.58, blue: 0.44), Color(red: 0.20, green: 0.38, blue: 0.28)],
                startPoint: .top,
                endPoint: .bottom
            )
        case .desertSandstone:
            return LinearGradient(
                colors: [Color(red: 0.72, green: 0.48, blue: 0.32), Color(red: 0.52, green: 0.32, blue: 0.20)],
                startPoint: .top,
                endPoint: .bottom
            )
        }
    }

    private var bezelBottomLipColor: Color {
        switch cosmetics.board {
        case .obsidianNeon: return Color.black.opacity(0.85)
        default: return RoyalTokens.boardWoodShadow
        }
    }
}
