import SwiftUI
import UIKit
import RealityKit
import LudoCore

/// Owns the dedicated bottom-center 3D Dice Tray RealityKit scene.
/// Strongly retains its `EventSubscription` and frees old dice textures immediately on theme switch.
@MainActor
final class DiceTraySceneController {
    let rootAnchor = AnchorEntity(world: .zero)
    private var dieEntity: ModelEntity?
    private var trayFloorEntity: ModelEntity?
    private var activeDiceTheme: DiceTheme?
    private var activeBoardAcoustic: BoardSurfaceAcoustic?
    private var isBuilt = false

    // Strongly retained RealityKit frame subscription (critical device safeguard)
    private var updateSubscription: EventSubscription?

    var isPaused: Bool = false

    func buildSceneIfNeeded(
        animator: DiceRollPhysicsAnimator,
        diceTheme: DiceTheme,
        boardTheme: BoardTheme
    ) {
        guard !isBuilt else {
            applyTheme(diceTheme: diceTheme, boardTheme: boardTheme)
            return
        }
        isBuilt = true

        // Dedicated studio close-up camera looking down at ~34° into the recessed dice tray
        let camera = PerspectiveCamera()
        camera.camera.fieldOfViewInDegrees = 36
        camera.look(at: SIMD3(0, 0.06, 0), from: SIMD3(0, 0.44, 0.34), relativeTo: nil)
        rootAnchor.addChild(camera)

        let keyLight = DirectionalLight()
        keyLight.light.color = UIColor(red: 1.0, green: 0.97, blue: 0.92, alpha: 1.0)
        keyLight.light.intensity = 2500
        keyLight.shadow = DirectionalLightComponent.Shadow(maximumDistance: 2.0, depthBias: 0.002)
        keyLight.look(at: .zero, from: SIMD3(-0.35, 0.85, 0.45), relativeTo: nil)
        rootAnchor.addChild(keyLight)

        let rimLight = DirectionalLight()
        rimLight.light.color = UIColor(red: 0.80, green: 0.88, blue: 1.0, alpha: 1.0)
        rimLight.light.intensity = 1100
        rimLight.look(at: .zero, from: SIMD3(0.45, 0.60, -0.45), relativeTo: nil)
        rootAnchor.addChild(rimLight)

        // Recessed luxury dice tray floor
        let trayMesh = MeshResource.generateCylinder(height: 0.012, radius: 0.22)
        let tray = ModelEntity(mesh: trayMesh, materials: [makeTrayMaterial(for: boardTheme.surfaceAcoustic)])
        tray.position = SIMD3(0, -0.006, 0)
        rootAnchor.addChild(tray)
        trayFloorEntity = tray
        activeBoardAcoustic = boardTheme.surfaceAcoustic

        // Beveled physical 3D die
        if let dieMesh = DiceMeshFactory.makeBeveledDieMesh(size: 0.16, cornerRadius: 0.026, subdivisions: 10) {
            let die = ModelEntity(mesh: dieMesh, materials: [DiceTextureAtlasBuilder.makeDiceMaterial(for: diceTheme)])
            die.position = animator.currentPosition
            die.orientation = animator.currentOrientation
            rootAnchor.addChild(die)
            dieEntity = die
            activeDiceTheme = diceTheme
        }
    }

    func retainUpdateSubscription(_ subscription: EventSubscription) {
        updateSubscription = subscription
    }

    func stepFrame(animator: DiceRollPhysicsAnimator) {
        guard !isPaused else { return }
        let sample = animator.tick()
        dieEntity?.position = sample.position
        dieEntity?.orientation = sample.orientation
    }

    func applyTheme(diceTheme: DiceTheme, boardTheme: BoardTheme) {
        if activeDiceTheme != diceTheme, let die = dieEntity {
            activeDiceTheme = diceTheme
            // Release old dice atlas texture immediately
            die.model?.materials = []
            die.model?.materials = [DiceTextureAtlasBuilder.makeDiceMaterial(for: diceTheme)]
        }
        if activeBoardAcoustic != boardTheme.surfaceAcoustic, let tray = trayFloorEntity {
            activeBoardAcoustic = boardTheme.surfaceAcoustic
            tray.model?.materials = [makeTrayMaterial(for: boardTheme.surfaceAcoustic)]
        }
    }

    private func makeTrayMaterial(for acoustic: BoardSurfaceAcoustic) -> PhysicallyBasedMaterial {
        var mat = PhysicallyBasedMaterial()
        switch acoustic {
        case .felt:
            mat.baseColor = .init(tint: UIColor(red: 0.06, green: 0.14, blue: 0.26, alpha: 1.0))
            mat.roughness = .init(floatLiteral: 0.90)
            mat.metallic = .init(floatLiteral: 0.02)
        case .wood:
            mat.baseColor = .init(tint: UIColor(red: 0.24, green: 0.12, blue: 0.07, alpha: 1.0))
            mat.roughness = .init(floatLiteral: 0.42)
            mat.metallic = .init(floatLiteral: 0.08)
        case .marble:
            mat.baseColor = .init(tint: UIColor(red: 0.15, green: 0.17, blue: 0.22, alpha: 1.0))
            mat.roughness = .init(floatLiteral: 0.28)
            mat.metallic = .init(floatLiteral: 0.12)
        }
        return mat
    }
}

/// Renders the dedicated bottom-center 3D Dice Tray/Pod with instant touch-down (`touchesBegan`) capture
/// so finger-lift latency never eats into `firstTapMaxMs` (`210 ms`).
struct DiceTrayRealityView: View {
    let controller: DiceTraySceneController
    let animator: DiceRollPhysicsAnimator
    let cosmetics: EquippedCosmetics
    let activeSeatColor: Color
    let canRoll: Bool
    let isPaused: Bool
    let onTouchDown: (Double) -> Void

    var body: some View {
        ZStack {
            RealityView { content in
                content.camera = .virtual
                controller.buildSceneIfNeeded(
                    animator: animator,
                    diceTheme: cosmetics.dice,
                    boardTheme: cosmetics.board
                )
                content.add(controller.rootAnchor)
                let sub = content.subscribe(to: SceneEvents.Update.self) { [weak controller, weak animator] _ in
                    MainActor.assumeIsolated {
                        guard let controller, let animator else { return }
                        controller.stepFrame(animator: animator)
                    }
                }
                controller.retainUpdateSubscription(sub)
            } update: { _ in
                controller.isPaused = isPaused
                controller.applyTheme(diceTheme: cosmetics.dice, boardTheme: cosmetics.board)
            }
            .allowsHitTesting(false)

            // Instant zero-delay touch-down surface (`touchesBegan` + `CACurrentMediaTime()`)
            // Produces ZERO flash, bounce, or visual tell on follow-up secret taps!
            RawTouchDownSurface(onTouchDownMs: onTouchDown)
        }
        .frame(width: 112, height: 100)
        .clipShape(RoundedRectangle(cornerRadius: RoyalTokens.Radius.card, style: .continuous))
        .royalGlassSurface(
            cornerRadius: RoyalTokens.Radius.card,
            tint: canRoll ? activeSeatColor : nil,
            interactive: false
        )
        .overlay(
            RoundedRectangle(cornerRadius: RoyalTokens.Radius.card, style: .continuous)
                .strokeBorder(
                    canRoll ? activeSeatColor.opacity(0.85) : RoyalTokens.subtleRim,
                    lineWidth: canRoll ? 2.0 : 1.0
                )
                .allowsHitTesting(false)
        )
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(canRoll ? "Roll Dice" : "Dice Tray")
        .accessibilityAddTraits(.isButton)
        .accessibilityAction {
            onTouchDown(CACurrentMediaTime() * 1000.0)
        }
    }
}

/// Low-level UIView touch-down receiver firing immediately on `touchesBegan` (`delaysTouchesBegan = false`)
/// with millisecond-exact `CACurrentMediaTime() * 1000.0` timestamps.
struct RawTouchDownSurface: UIViewRepresentable {
    let onTouchDownMs: (Double) -> Void

    func makeUIView(context: Context) -> TouchDownUIView {
        let view = TouchDownUIView()
        view.backgroundColor = .clear
        view.isMultipleTouchEnabled = true
        view.onTouchDownMs = onTouchDownMs
        return view
    }

    func updateUIView(_ uiView: TouchDownUIView, context: Context) {
        uiView.onTouchDownMs = onTouchDownMs
    }

    final class TouchDownUIView: UIView {
        var onTouchDownMs: ((Double) -> Void)?

        override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
            super.touchesBegan(touches, with: event)
            let nowMs = CACurrentMediaTime() * 1000.0
            onTouchDownMs?(nowMs)
        }
    }
}
