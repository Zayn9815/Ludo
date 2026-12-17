import Foundation
import SwiftUI
import UIKit
import RealityKit
import simd
import LudoCore

/// Owns and updates the 3D RealityKit Ludo Star board scene:
/// - Near-top-down overhead camera (`~2.5°` tilt) filling the square board viewport edge-to-edge
///   with zero trapezoid distortion while showcasing 3D token depth and smooth parabolic hop arcs.
/// - Unlit high-contrast `2048x2048` board surface so whites stay pure crisp `#F8F9FA` and colors pop
///   identically to Ludo Star (`IMG_1406`–`IMG_1412`), paired with directional lighting on 3D tokens.
/// - Strongly retains `SceneEvents.Update` subscription and frees old 2K textures on theme switches.
@MainActor
final class BoardSceneController {
    let rootAnchor = AnchorEntity(world: .zero)

    private var boardPlaneEntity: ModelEntity?
    private var pawnEntities: [Int: Entity] = [:]
    private var selectionRings: [Int: ModelEntity] = [:]
    private var landingMarkers: [ModelEntity] = []
    private var blockadeShields: [Int: ModelEntity] = [:]

    private var activeBoardTheme: BoardTheme?
    private var activeSoldierTheme: SoldierTheme?
    private var isBuilt = false

    private var updateSubscription: EventSubscription?

    struct PawnHopAnimation {
        let pawnId: Int
        let seat: Seat
        let waypoints: [SIMD3<Float>]
        let stepDuration: Double
        let peakHeight: Float
        let isCaptureZip: Bool
        var elapsed: Double = 0
        var lastPlayedStepIndex: Int = -1
        let onStep: (Int) -> Void
        let onComplete: () -> Void
    }

    private var activeHopAnimations: [PawnHopAnimation] = []
    private var shakeRemaining: Double = 0.0
    private var shakeIntensity: Float = 0.0
    private var idleClock: Double = 0.0

    var isPaused: Bool = false
    var highlightedPawnIds: Set<Int> = []
    var currentMatchState: MatchState?

    private let landingBeaconMesh = MeshResource.generateCylinder(height: 0.005, radius: 0.022)
    private let shieldMesh = MeshResource.generateCylinder(height: 0.004, radius: 0.035)
    private var haloPlaneMesh: MeshResource?
    private var haloMaterial: UnlitMaterial?

    func buildSceneIfNeeded(cosmetics: EquippedCosmetics, state: MatchState) {
        guard !isBuilt else {
            applyBoardTheme(cosmetics.board)
            applySoldierTheme(cosmetics.soldier, state: state)
            return
        }
        isBuilt = true
        currentMatchState = state

        // 1. Edge-to-edge overhead camera (`1.0 x 1.0` board fills the entire square viewport!)
        // Distance 1.80m with 31.3° vertical FOV frames [-0.502, +0.502] edge-to-edge with zero wasted margin.
        let camera = PerspectiveCamera()
        camera.camera.fieldOfViewInDegrees = 31.3
        camera.look(at: SIMD3<Float>(0, 0.0, 0.0), from: SIMD3<Float>(0, 1.80, 0.055), relativeTo: nil)
        rootAnchor.addChild(camera)

        // 2. Bright balanced studio lighting for 3D gold rims & sculpted Vault pieces
        let keyLight = DirectionalLight()
        keyLight.light.color = .white
        keyLight.light.intensity = 2400
        keyLight.look(at: .zero, from: SIMD3<Float>(-0.6, 2.2, 0.9), relativeTo: nil)
        rootAnchor.addChild(keyLight)

        let fillLight = DirectionalLight()
        fillLight.light.color = UIColor(red: 0.94, green: 0.96, blue: 1.0, alpha: 1.0)
        fillLight.light.intensity = 1500
        fillLight.look(at: .zero, from: SIMD3<Float>(0.8, 2.0, -0.7), relativeTo: nil)
        rootAnchor.addChild(fillLight)

        // 3. Exact 1.0 x 1.0 UV-mapped board plane
        if let planeMesh = DiceMeshFactory.makeExactBoardPlaneMesh(size: 1.0) {
            let plane = ModelEntity(mesh: planeMesh, materials: [UnlitMaterial()])
            plane.position = SIMD3(0, 0.0, 0)
            plane.name = "BoardPlane"
            rootAnchor.addChild(plane)
            boardPlaneEntity = plane
        }

        haloPlaneMesh = DiceMeshFactory.makeExactBoardPlaneMesh(size: 0.078)
        haloMaterial = SoldierMeshFactory.makeSelectionHaloMaterial()

        applyBoardTheme(cosmetics.board)
        rebuildPawns(for: state, soldierTheme: cosmetics.soldier)
    }

    func retainUpdateSubscription(_ subscription: EventSubscription) {
        updateSubscription = subscription
    }

    func stepFrame(deltaTime: Double) {
        handleFrameUpdate(deltaTime: deltaTime)
    }

    func applyBoardTheme(_ theme: BoardTheme) {
        guard activeBoardTheme != theme else { return }
        activeBoardTheme = theme
        guard let plane = boardPlaneEntity else { return }

        // Release old 2K board texture immediately before assigning new one (< ~80 MB active RAM)
        plane.model?.materials = []

        var mat = UnlitMaterial()
        if let texture = BoardTextureCompositor.makeBoardTexture(for: theme) {
            mat.color = .init(tint: .white, texture: .init(texture))
        }
        plane.model?.materials = [mat]
    }

    func applySoldierTheme(_ theme: SoldierTheme, state: MatchState) {
        guard activeSoldierTheme != theme else { return }
        rebuildPawns(for: state, soldierTheme: theme)
    }

    func rebuildPawns(for state: MatchState, soldierTheme: SoldierTheme) {
        activeSoldierTheme = soldierTheme
        currentMatchState = state

        for entity in pawnEntities.values { entity.removeFromParent() }
        for ring in selectionRings.values { ring.removeFromParent() }
        pawnEntities.removeAll()
        selectionRings.removeAll()

        let hMesh = haloPlaneMesh ?? MeshResource.generateCylinder(height: 0.002, radius: 0.036)
        let hMat = haloMaterial ?? UnlitMaterial(color: .white)

        for pawn in state.pawns {
            let entity = SoldierMeshFactory.makeSoldierEntity(
                theme: soldierTheme,
                seat: pawn.seat,
                name: "pawn_\(pawn.id)",
                interactive: true
            )
            rootAnchor.addChild(entity)
            pawnEntities[pawn.id] = entity

            let ring = ModelEntity(mesh: hMesh, materials: [hMat])
            ring.isEnabled = false
            rootAnchor.addChild(ring)
            selectionRings[pawn.id] = ring
        }

        syncBoardPositions(from: state)
    }

    func syncBoardPositions(from state: MatchState, excludingPawnIds: Set<Int> = []) {
        currentMatchState = state

        struct SquareKey: Hashable {
            let isOuter: Bool
            let seatRaw: Int
            let index: Int
        }

        var groups: [SquareKey: [PawnState]] = [:]
        for pawn in state.pawns {
            switch pawn.location {
            case .outerTrack(let offset):
                let global = BoardMath.globalTrackIndex(for: pawn.seat, offsetFromStart: offset)
                groups[SquareKey(isOuter: true, seatRaw: -1, index: global), default: []].append(pawn)
            case .homeStretch(let lane):
                groups[SquareKey(isOuter: false, seatRaw: pawn.seat.rawValue, index: lane), default: []].append(pawn)
            case .base, .finished:
                break
            }
        }

        for pawn in state.pawns where !excludingPawnIds.contains(pawn.id) {
            guard let entity = pawnEntities[pawn.id] else { continue }
            var norm = BoardMath.normalizedPosition(for: pawn.seat, location: pawn.location, slotIndex: pawn.slotIndex)
            var scale: Float = 1.0

            switch pawn.location {
            case .outerTrack(let offset):
                let global = BoardMath.globalTrackIndex(for: pawn.seat, offsetFromStart: offset)
                let key = SquareKey(isOuter: true, seatRaw: -1, index: global)
                if let group = groups[key], group.count > 1,
                   let idx = group.firstIndex(where: { $0.id == pawn.id }) {
                    let placement = BoardMath.miniGroupPlacement(indexInGroup: idx, groupCount: group.count)
                    norm = norm.offset(du: placement.du, dv: placement.dv)
                    scale = Float(placement.scale)
                }
            case .homeStretch(let lane):
                let key = SquareKey(isOuter: false, seatRaw: pawn.seat.rawValue, index: lane)
                if let group = groups[key], group.count > 1,
                   let idx = group.firstIndex(where: { $0.id == pawn.id }) {
                    let placement = BoardMath.miniGroupPlacement(indexInGroup: idx, groupCount: group.count)
                    norm = norm.offset(du: placement.du, dv: placement.dv)
                    scale = Float(placement.scale)
                }
            case .finished:
                scale = 0.68
            case .base:
                scale = 1.08
            }

            let worldPos = worldPosition(from: norm)
            entity.position = worldPos
            entity.scale = SIMD3<Float>(repeating: scale)

            if let ring = selectionRings[pawn.id] {
                let ringScale: Float = pawn.location.isInBase ? 1.12 : 1.0
                ring.position = SIMD3(worldPos.x, 0.002, worldPos.z)
                ring.scale = SIMD3(ringScale, 1.0, ringScale)
            }
        }

        updateBlockadeShields(for: state)
    }

    func updateMoveHighlights(legalMoves: [LegalMove], previewedMove: LegalMove? = nil) {
        highlightedPawnIds = Set(legalMoves.map(\.pawnId))

        for (pawnId, ring) in selectionRings {
            ring.isEnabled = highlightedPawnIds.contains(pawnId)
        }

        for marker in landingMarkers { marker.removeFromParent() }
        landingMarkers.removeAll()

        let movesToMark = previewedMove.map { [$0] } ?? legalMoves
        var seenDestinations: Set<PawnLocation> = []

        for move in movesToMark where seenDestinations.insert(move.toLocation).inserted {
            let norm = BoardMath.normalizedPosition(for: move.seat, location: move.toLocation, slotIndex: 0)
            let worldPos = worldPosition(from: norm)

            let color: UIColor = move.isCapture
                ? UIColor(red: 1.0, green: 0.24, blue: 0.20, alpha: 0.90)
                : RoyalTokens.uiColor(for: move.seat).withAlphaComponent(0.75)
            var mat = UnlitMaterial(color: color)
            mat.blending = .transparent(opacity: .init(floatLiteral: 0.78))

            let marker = ModelEntity(mesh: landingBeaconMesh, materials: [mat])
            marker.position = SIMD3(worldPos.x, 0.003, worldPos.z)
            marker.name = "landing_\(move.pawnId)"
            let hitShape = ShapeResource.generateBox(width: 0.068, height: 0.03, depth: 0.068)
            marker.components.set(CollisionComponent(shapes: [hitShape]))
            marker.components.set(InputTargetComponent(allowedInputTypes: .all))
            rootAnchor.addChild(marker)
            landingMarkers.append(marker)
        }
    }

    func animatePawnHop(
        pawnId: Int,
        seat: Seat,
        slotIndex: Int,
        fromLocation: PawnLocation,
        path: [PawnLocation],
        stepDuration: Double,
        isCaptureZip: Bool,
        onStep: @escaping (Int) -> Void,
        onComplete: @escaping () -> Void
    ) {
        guard !path.isEmpty else {
            onComplete()
            return
        }
        var waypoints: [SIMD3<Float>] = [
            worldPosition(from: BoardMath.normalizedPosition(for: seat, location: fromLocation, slotIndex: slotIndex))
        ]
        for loc in path {
            waypoints.append(
                worldPosition(from: BoardMath.normalizedPosition(for: seat, location: loc, slotIndex: slotIndex))
            )
        }

        let anim = PawnHopAnimation(
            pawnId: pawnId,
            seat: seat,
            waypoints: waypoints,
            stepDuration: max(0.012, stepDuration),
            peakHeight: isCaptureZip ? 0.025 : 0.060,
            isCaptureZip: isCaptureZip,
            onStep: onStep,
            onComplete: onComplete
        )
        activeHopAnimations.removeAll { $0.pawnId == pawnId }
        activeHopAnimations.append(anim)
    }

    func triggerBoardShake(intensity: Float = 0.012, duration: Double = 0.28) {
        shakeIntensity = intensity
        shakeRemaining = duration
    }

    func worldPosition(from norm: NormalizedPoint) -> SIMD3<Float> {
        SIMD3<Float>(Float(norm.u - 0.5), 0.001, Float(norm.v - 0.5))
    }

    func pawnId(forTappedEntity entity: Entity) -> Int? {
        var current: Entity? = entity
        while let node = current {
            if node.name.hasPrefix("pawn_"), let id = Int(node.name.dropFirst(5)) {
                return id
            }
            if node.name.hasPrefix("landing_"), let id = Int(node.name.dropFirst(8)) {
                return id
            }
            current = node.parent
        }
        return nil
    }

    private func handleFrameUpdate(deltaTime: Double) {
        guard !isPaused else { return }
        let dt = min(deltaTime, 0.05)
        idleClock += dt

        // 1. Rotate & pulse Ludo Star white segmented selection halos (IMG_1411.png)
        let pulse = Float(1.02 + 0.11 * sin(idleClock * 6.2))
        let haloSpin = simd_quatf(angle: Float(idleClock * 1.35), axis: SIMD3(0, 1, 0))
        for pawnId in highlightedPawnIds {
            if let ring = selectionRings[pawnId], ring.isEnabled {
                ring.scale = SIMD3(pulse, 1.0, pulse)
                ring.orientation = haloSpin
            }
        }
        for marker in landingMarkers {
            let mPulse = Float(0.88 + 0.18 * sin(idleClock * 7.0))
            marker.scale = SIMD3(mPulse, 1.0, mPulse)
        }

        // 2. Subtle floating crystal hover when Crystal Prism theme is equipped
        if activeSoldierTheme == .crystalPrism {
            let spin = simd_quatf(angle: Float(idleClock * 1.15), axis: SIMD3(0, 1, 0))
            for (pawnId, entity) in pawnEntities where !activeHopAnimations.contains(where: { $0.pawnId == pawnId }) {
                entity.orientation = spin
            }
        }

        // 3. Advance active tile-by-tile pawn hops and backward capture zips
        if !activeHopAnimations.isEmpty {
            var completedCallbacks: [() -> Void] = []
            var remaining: [PawnHopAnimation] = []

            for var anim in activeHopAnimations {
                anim.elapsed += dt
                let segmentCount = max(1, anim.waypoints.count - 1)
                let totalDur = Double(segmentCount) * anim.stepDuration

                if anim.elapsed >= totalDur {
                    if let entity = pawnEntities[anim.pawnId], let finalPos = anim.waypoints.last {
                        entity.position = finalPos
                        entity.scale = SIMD3<Float>(repeating: 1.0)
                    }
                    completedCallbacks.append(anim.onComplete)
                } else {
                    let exactSeg = anim.elapsed / anim.stepDuration
                    let segIdx = min(segmentCount - 1, Int(exactSeg))
                    let t = Float(exactSeg - Double(segIdx))

                    if segIdx > anim.lastPlayedStepIndex {
                        anim.lastPlayedStepIndex = segIdx
                        anim.onStep(segIdx)
                    }

                    let a = anim.waypoints[segIdx]
                    let b = anim.waypoints[segIdx + 1]
                    var pos = simd_mix(a, b, SIMD3<Float>(repeating: t))
                    let hopArc = 4.0 * t * (1.0 - t)
                    pos.y += anim.peakHeight * hopArc

                    if let entity = pawnEntities[anim.pawnId] {
                        entity.position = pos
                        // Subtle 3D perspective pop scale during mid-hop apex so jumps feel springy & alive
                        let hopScale: Float = anim.isCaptureZip ? 0.90 : (1.0 + 0.18 * hopArc)
                        entity.scale = SIMD3<Float>(repeating: hopScale)
                    }
                    remaining.append(anim)
                }
            }
            activeHopAnimations = remaining
            for cb in completedCallbacks { cb() }
        }

        // 4. Blocked / Triple-6 board shake
        if shakeRemaining > 0 {
            shakeRemaining = max(0, shakeRemaining - dt)
            let decay = Float(shakeRemaining / 0.28)
            rootAnchor.position.x = sin(Float(idleClock * 58.0)) * shakeIntensity * decay
        } else if rootAnchor.position.x != 0 {
            rootAnchor.position.x = 0
        }
    }

    private func updateBlockadeShields(for state: MatchState) {
        let blockades = RuleEngine.activeBlockades(in: state)
        let activeGlobals = Set(blockades.keys)

        for (globalIdx, entity) in blockadeShields where !activeGlobals.contains(globalIdx) {
            entity.removeFromParent()
            blockadeShields.removeValue(forKey: globalIdx)
        }

        for (globalIdx, ownerSeat) in blockades {
            let norm = BoardMath.outerTrackCoords[globalIdx].normalizedCenter
            let pos = worldPosition(from: norm)

            if let existing = blockadeShields[globalIdx] {
                existing.position = SIMD3(pos.x, 0.0022, pos.z)
            } else {
                var shieldMat = UnlitMaterial(color: UIColor(red: 1.0, green: 0.84, blue: 0.22, alpha: 0.85))
                shieldMat.blending = .transparent(opacity: .init(floatLiteral: 0.85))
                let shield = ModelEntity(mesh: shieldMesh, materials: [shieldMat])
                shield.position = SIMD3(pos.x, 0.0022, pos.z)
                rootAnchor.addChild(shield)
                blockadeShields[globalIdx] = shield
            }
        }
    }
}
