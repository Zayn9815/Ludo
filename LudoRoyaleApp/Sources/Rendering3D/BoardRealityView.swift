import SwiftUI
import RealityKit
import LudoCore

/// Non-AR `.virtual` camera RealityKit view presenting the 15x15 3D Ludo board and sculpted soldiers.
struct BoardRealityView: View {
    let controller: BoardSceneController
    let cosmetics: EquippedCosmetics
    let matchState: MatchState
    let isPaused: Bool
    let onTapPawn: (Int) -> Void

    var body: some View {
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
        .aspectRatio(1.0, contentMode: .fit)
        .clipShape(RoundedRectangle(cornerRadius: RoyalTokens.Radius.card, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: RoyalTokens.Radius.card, style: .continuous)
                .strokeBorder(RoyalTokens.burnishedGold.opacity(0.45), lineWidth: 1.5)
                .allowsHitTesting(false)
        )
        .accessibilityLabel("3D Ludo Game Board")
    }
}
