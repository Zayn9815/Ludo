import SwiftUI
import RealityKit
import LudoCore

/// Full-width Ludo Star 3D board framed inside the iconic warm rounded 3D wood table bezel (`IMG_1406`–`IMG_1412`).
struct BoardRealityView: View {
    let controller: BoardSceneController
    let cosmetics: EquippedCosmetics
    let matchState: MatchState
    let isPaused: Bool
    let onTapPawn: (Int) -> Void

    var body: some View {
        ZStack {
            // 3D lower wood lip shadow matching IMG_1409
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .fill(bezelBottomLipColor)
                .offset(y: 4)

            // Warm rounded outer wood/stone frame matching equipped board theme
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .fill(bezelFrameGradient)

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
                controller.applyBoardTheme(cosmetics.board)
                controller.applySoldierTheme(cosmetics.soldier, state: matchState)
            }
            .gesture(
                SpatialTapGesture()
                    .targetedToAnyEntity()
                    .onEnded { value in
                        if let pawnId = controller.pawnId(forTappedEntity: value.entity) {
                            onTapPawn(pawnId)
                        }
                    }
            )
            .clipShape(RoundedRectangle(cornerRadius: 9, style: .continuous))
            .padding(6)
        }
        .aspectRatio(1.0, contentMode: .fit)
        .shadow(color: .black.opacity(0.45), radius: 8, x: 0, y: 5)
        .accessibilityLabel("Ludo Game Board")
    }

    private var bezelFrameGradient: LinearGradient {
        switch cosmetics.board {
        case .royalClassic, .mahoganyClub:
            return LinearGradient(
                colors: [Color(red: 0.53, green: 0.34, blue: 0.21), Color(red: 0.43, green: 0.26, blue: 0.15)],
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
