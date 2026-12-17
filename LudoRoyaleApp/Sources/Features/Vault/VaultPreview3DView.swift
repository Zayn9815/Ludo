import SwiftUI
import UIKit
import RealityKit
import simd
import LudoCore

/// Live 3D RealityKit turntable controller for the Collection Vault.
/// - Strongly retains its `SceneEvents.Update` subscription.
/// - Releases previous board/dice `TextureResource` immediately on item switches and on `.onDisappear`
///   to keep active texture memory comfortably below ~80 MB on 4 GB RAM iPhones.
@MainActor
final class VaultPreview3DController {
    let rootAnchor = AnchorEntity(world: .zero)
    private let turntablePivot = Entity()

    private var cameraEntity: PerspectiveCamera?
    private var updateSubscription: EventSubscription?
    private var isBuilt = false

    private var currentBoard: BoardTheme?
    private var currentDice: DiceTheme?
    private var currentSoldier: SoldierTheme?
    private var currentCategory: VaultView.Category?

    var userYawOffset: Float = 0.0
    var autoRotateEnabled: Bool = true
    private var autoYaw: Float = 0.0

    func buildSceneIfNeeded() {
        guard !isBuilt else { return }
        isBuilt = true

        let cam = PerspectiveCamera()
        cam.camera.fieldOfViewInDegrees = 35
        cam.look(at: SIMD3(0, 0.05, 0), from: SIMD3(0, 0.52, 0.72), relativeTo: nil)
        rootAnchor.addChild(cam)
        cameraEntity = cam

        let key = DirectionalLight()
        key.light.color = UIColor(red: 1.0, green: 0.96, blue: 0.90, alpha: 1.0)
        key.light.intensity = 2600
        key.shadow = DirectionalLightComponent.Shadow(maximumDistance: 3.0, depthBias: 0.003)
        key.look(at: .zero, from: SIMD3(-0.7, 1.4, 0.9), relativeTo: nil)
        rootAnchor.addChild(key)

        let rim = DirectionalLight()
        rim.light.color = UIColor(red: 0.76, green: 0.86, blue: 1.0, alpha: 1.0)
        rim.light.intensity = 1200
        rim.look(at: .zero, from: SIMD3(0.8, 0.9, -0.8), relativeTo: nil)
        rootAnchor.addChild(rim)

        rootAnchor.addChild(turntablePivot)
    }

    func retainUpdateSubscription(_ subscription: EventSubscription) {
        updateSubscription = subscription
    }

    func stepFrame(deltaTime: Double) {
        if autoRotateEnabled {
            autoYaw += Float(min(deltaTime, 0.05)) * 0.55
        }
        turntablePivot.orientation = simd_quatf(angle: autoYaw + userYawOffset, axis: SIMD3(0, 1, 0))
    }

    func display(category: VaultView.Category, cosmetics: EquippedCosmetics) {
        buildSceneIfNeeded()

        switch category {
        case .boards:
            guard currentCategory != .boards || currentBoard != cosmetics.board else { return }
            clearTurntable()
            currentCategory = .boards
            currentBoard = cosmetics.board

            cameraEntity?.look(at: SIMD3(0, 0.0, 0), from: SIMD3(0, 0.72, 0.76), relativeTo: nil)

            // Beveled dark wood plinth + live 2K composited board plane scaled cleanly for preview
            var plinthMat = PhysicallyBasedMaterial()
            plinthMat.baseColor = .init(tint: UIColor(red: 0.14, green: 0.10, blue: 0.08, alpha: 1.0))
            plinthMat.roughness = .init(floatLiteral: 0.32)
            let plinth = ModelEntity(
                mesh: MeshResource.generateBox(width: 0.54, height: 0.022, depth: 0.54, cornerRadius: 0.010),
                materials: [plinthMat]
            )
            plinth.position = SIMD3(0, -0.012, 0)
            turntablePivot.addChild(plinth)

            if let planeMesh = DiceMeshFactory.makeExactBoardPlaneMesh(size: 0.51) {
                var boardMat = PhysicallyBasedMaterial()
                if let tex = BoardTextureCompositor.makeBoardTexture(for: cosmetics.board) {
                    boardMat.baseColor = .init(tint: .white, texture: .init(tex))
                }
                boardMat.roughness = .init(floatLiteral: 0.38)
                let plane = ModelEntity(mesh: planeMesh, materials: [boardMat])
                plane.position = SIMD3(0, 0.001, 0)
                turntablePivot.addChild(plane)
            }

        case .dices:
            guard currentCategory != .dices || currentDice != cosmetics.dice else { return }
            clearTurntable()
            currentCategory = .dices
            currentDice = cosmetics.dice

            cameraEntity?.look(at: SIMD3(0, 0.09, 0), from: SIMD3(0, 0.28, 0.42), relativeTo: nil)

            addPedestal(radius: 0.17)
            if let mesh = DiceMeshFactory.makeBeveledDieMesh(size: 0.17, cornerRadius: 0.028, subdivisions: 10) {
                let die = ModelEntity(mesh: mesh, materials: [DiceTextureAtlasBuilder.makeDiceMaterial(for: cosmetics.dice)])
                die.position = SIMD3(0, 0.11, 0)
                die.orientation = simd_quatf(angle: 0.52, axis: simd_normalize(SIMD3(1, 0.35, 0.8)))
                turntablePivot.addChild(die)
            }

        case .soldiers:
            guard currentCategory != .soldiers || currentSoldier != cosmetics.soldier else { return }
            clearTurntable()
            currentCategory = .soldiers
            currentSoldier = cosmetics.soldier

            cameraEntity?.look(at: SIMD3(0, 0.11, 0), from: SIMD3(0, 0.28, 0.56), relativeTo: nil)

            addPedestal(radius: 0.22)
            let offsets: [(Seat, SIMD3<Float>)] = [
                (.red, SIMD3(-0.085, 0.008, 0.065)),
                (.green, SIMD3(-0.085, 0.008, -0.065)),
                (.yellow, SIMD3(0.085, 0.008, -0.065)),
                (.blue, SIMD3(0.085, 0.008, 0.065))
            ]
            for (seat, pos) in offsets {
                let soldier = SoldierMeshFactory.makeSoldierEntity(
                    theme: cosmetics.soldier,
                    seat: seat,
                    name: "preview_\(seat.rawValue)",
                    interactive: false
                )
                soldier.scale = SIMD3<Float>(repeating: 2.05)
                soldier.position = pos
                turntablePivot.addChild(soldier)
            }
        }
    }

    /// Explicitly frees all preview meshes & textures immediately when leaving the Vault.
    func clearTurntable() {
        for child in turntablePivot.children {
            if let model = child as? ModelEntity {
                model.model?.materials = []
            }
            child.removeFromParent()
        }
        currentBoard = nil
        currentDice = nil
        currentSoldier = nil
        currentCategory = nil
    }

    func tearDown() {
        updateSubscription?.cancel()
        updateSubscription = nil
        clearTurntable()
    }

    private func addPedestal(radius: Float) {
        var mat = PhysicallyBasedMaterial()
        mat.baseColor = .init(tint: UIColor(red: 0.10, green: 0.15, blue: 0.26, alpha: 1.0))
        mat.roughness = .init(floatLiteral: 0.30)
        mat.metallic = .init(floatLiteral: 0.45)

        var rimMat = PhysicallyBasedMaterial()
        rimMat.baseColor = .init(tint: UIColor(red: 0.90, green: 0.72, blue: 0.30, alpha: 1.0))
        rimMat.roughness = .init(floatLiteral: 0.22)
        rimMat.metallic = .init(floatLiteral: 0.90)

        let base = ModelEntity(mesh: MeshResource.generateCylinder(height: 0.016, radius: radius), materials: [mat])
        base.position = SIMD3(0, 0, 0)
        let rim = ModelEntity(mesh: MeshResource.generateCylinder(height: 0.004, radius: radius + 0.006), materials: [rimMat])
        rim.position = SIMD3(0, 0.007, 0)
        turntablePivot.addChild(base)
        turntablePivot.addChild(rim)
    }
}

/// Interactive drag-to-orbit live 3D preview banner at the top of the Collection Vault.
struct VaultPreview3DView: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    let category: VaultView.Category
    let cosmetics: EquippedCosmetics

    @State private var controller = VaultPreview3DController()
    @State private var dragBaseYaw: Float = 0

    var body: some View {
        ZStack(alignment: .bottomLeading) {
            RealityView { content in
                content.camera = .virtual
                controller.buildSceneIfNeeded()
                controller.autoRotateEnabled = !reduceMotion
                controller.display(category: category, cosmetics: cosmetics)
                content.add(controller.rootAnchor)

                let sub = content.subscribe(to: SceneEvents.Update.self) { [weak controller] event in
                    MainActor.assumeIsolated {
                        controller?.stepFrame(deltaTime: event.deltaTime)
                    }
                }
                controller.retainUpdateSubscription(sub)
            } update: { _ in
                controller.autoRotateEnabled = !reduceMotion
                controller.display(category: category, cosmetics: cosmetics)
            }
            .gesture(
                DragGesture()
                    .onChanged { value in
                        controller.userYawOffset = dragBaseYaw + Float(value.translation.width) * 0.014
                    }
                    .onEnded { _ in
                        dragBaseYaw = controller.userYawOffset
                    }
            )

            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text(activeItemTitle)
                        .font(.subheadline.weight(.bold))
                        .foregroundStyle(RoyalTokens.champagneText)
                    Text(activeItemSubtitle)
                        .font(.caption)
                        .foregroundStyle(RoyalTokens.softGold.opacity(0.90))
                }
                Spacer()
                Label("3D Preview", systemImage: "rotate.3d")
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(RoyalTokens.champagneText.opacity(0.85))
                    .padding(.horizontal, RoyalTokens.Spacing.sm)
                    .padding(.vertical, 5)
                    .royalGlassCapsule(interactive: false)
            }
            .padding(RoyalTokens.Spacing.md)
            .background(
                LinearGradient(
                    colors: [.clear, RoyalTokens.midnightBackdrop.opacity(0.82)],
                    startPoint: .top,
                    endPoint: .bottom
                )
            )
            .allowsHitTesting(false)
        }
        .frame(height: 210)
        .background(RoyalTokens.navyElevated)
        .clipShape(RoundedRectangle(cornerRadius: RoyalTokens.Radius.card, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: RoyalTokens.Radius.card, style: .continuous)
                .strokeBorder(RoyalTokens.burnishedGold.opacity(0.45), lineWidth: 1.2)
                .allowsHitTesting(false)
        )
        .onDisappear {
            controller.tearDown()
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Live 3D preview of \(activeItemTitle). Drag horizontally to rotate.")
    }

    private var activeItemTitle: String {
        switch category {
        case .boards: return cosmetics.board.title
        case .dices: return cosmetics.dice.title
        case .soldiers: return cosmetics.soldier.title
        }
    }

    private var activeItemSubtitle: String {
        switch category {
        case .boards: return cosmetics.board.subtitle
        case .dices: return cosmetics.dice.subtitle
        case .soldiers: return cosmetics.soldier.subtitle
        }
    }
}
