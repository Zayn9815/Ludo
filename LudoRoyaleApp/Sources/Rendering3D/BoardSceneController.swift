import Foundation
import SwiftUI
import UIKit
import RealityKit
import simd
import LudoCore

/// Owns and updates the 3D RealityKit board scene:
/// - Strongly retains its `SceneEvents.Update` `EventSubscription` so updates never deallocate on device.
/// - Pauses all per-frame animations cleanly when full sheets (like Vault/Settings) cover the board.
/// - Releases old 2K board `TextureResource` references immediately on theme switches (< ~80 MB active RAM).
/// - Renders dead-center sculpted 3D pawns, Safe-Square mini-grouping, glowing Twin Blockade shields,
///   selectable highlight rings, landing preview markers, tile-by-tile hop arcs, and backward capture zips.
@MainActor
final class BoardSceneController {
    let rootAnchor = AnchorEntity(world: .zero)

    private var boardPlaneEntity: ModelEntity?
    private var boardFrameEntity: ModelEntity?
    private var pawnEntities: [Int: Entity] = [:]
    private var selectionRings: [Int: ModelEntity] = [:]
    private var landingMarkers: [ModelEntity] = []
    private var blockadeShields: [Int: ModelEntity] = [:]

    private var activeBoardTheme: BoardTheme?
    private var activeSoldierTheme: SoldierTheme?
    private var isBuilt = false

    // Strongly retained RealityKit frame subscription (critical device lifecycle safeguard)
    private var updateSubscription: EventSubscription?

    // Active animation tracks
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

    // Shared small indicator meshes (reused across pawns/markers)
    private let ringMesh = MeshResource.generateCylinder(height: 0.003, radius: 0.031)
    private let landingBeaconMesh = MeshResource.generateCylinder(height: 0.005, radius: 0.025)
    private let shieldMesh = MeshResource.generateCylinder(height: 0.004, radius: 0.036)

    func buildSceneIfNeeded(cosmetics: EquippedCosmetics, state: MatchState) {
        guard !isBuilt else {
            applyBoardTheme(cosmetics.board)
            applySoldierTheme(cosmetics.soldier, state: state)
            return
        }
        isBuilt = true
        currentMatchState = state

        // 1. Subtle ~16° elevated 3D perspective camera framing the square 15x15 board edge-to-edge
        let camera = PerspectiveCamera()
        camera.camera.fieldOfViewInDegrees = 37
        let camPos = SIMD3<Float>(0, 1.56, 0.44)
        camera.look(at: SIMD3<Float>(0, -0.01, 0.02), from: camPos, relativeTo: nil)
        rootAnchor.addChild(camera)

        // 2. Warm key directional light with soft shadows + cool royal rim fill light
        let keyLight = DirectionalLight()
        keyLight.light.color = UIColor(red: 1.0, green: 0.96, blue: 0.90, alpha: 1.0)
        keyLight.light.intensity = 2200
        keyLight.shadow = DirectionalLightComponent.Shadow(maximumDistance: 4.0, depthBias: 0.004)
        keyLight.look(at: .zero, from: SIMD3<Float>(-0.9, 2.2, 1.1), relativeTo: nil)
        rootAnchor.addChild(keyLight)

        let fillLight = DirectionalLight()
        fillLight.light.color = UIColor(red: 0.78, green: 0.86, blue: 1.0, alpha: 1.0)
        fillLight.light.intensity = 950
        fillLight.look(at: .zero, from: SIMD3<Float>(1.1, 1.6, -1.0), relativeTo: nil)
        rootAnchor.addChild(fillLight)

        // 3. Beveled dark-mahogany & burnished-gold board plinth beneath the exact 1.0 x 1.0 board plane
        var frameMat = PhysicallyBasedMaterial()
        frameMat.baseColor = .init(tint: UIColor(red: 0.14, green: 0.10, blue: 0.08, alpha: 1.0))
        frameMat.roughness = .init(floatLiteral: 0.35)
        frameMat.metallic = .init(floatLiteral: 0.25)
        let plinthMesh = MeshResource.generateBox(width: 1.05, height: 0.032, depth: 1.05, cornerRadius: 0.014)
        let frame = ModelEntity(mesh: plinthMesh, materials: [frameMat])
        frame.position = SIMD3(0, -0.017, 0)
        rootAnchor.addChild(frame)
        boardFrameEntity = frame

        // 4. Exact 1.0 x 1.0 UV-mapped board plane holding the 2048x2048 composited TextureResource
        if let planeMesh = DiceMeshFactory.makeExactBoardPlaneMesh(size: 1.0) {
            let plane = ModelEntity(mesh: planeMesh, materials: [SimpleMaterial()])
            plane.position = SIMD3(0, 0.0005, 0)
            plane.name = "BoardPlane"
            rootAnchor.addChild(plane)
            boardPlaneEntity = plane
        }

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

        // Release previous board material/texture immediately before allocating the new 2K texture
        plane.model?.materials = []

        var mat = PhysicallyBasedMaterial()
        if let texture = BoardTextureCompositor.makeBoardTexture(for: theme) {
            mat.baseColor = .init(tint: .white, texture: .init(texture))
        }
        mat.roughness = .init(floatLiteral: theme == .mahoganyClub ? 0.32 : 0.42)
        mat.metallic = .init(floatLiteral: theme == .obsidianNeon ? 0.18 : 0.05)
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

        for pawn in state.pawns {
            let entity = SoldierMeshFactory.makeSoldierEntity(
                theme: soldierTheme,
                seat: pawn.seat,
                name: "pawn_\(pawn.id)",
                interactive: true
            )
            rootAnchor.addChild(entity)
            pawnEntities[pawn.id] = entity

            var ringMat = UnlitMaterial(color: UIColor(red: 1.0, green: 0.88, blue: 0.36, alpha: 0.92))
            ringMat.blending = .transparent(opacity: .init(floatLiteral: 0.88))
            let ring = ModelEntity(mesh: ringMesh, materials: [ringMat])
            ring.isEnabled = false
            rootAnchor.addChild(ring)
            selectionRings[pawn.id] = ring
        }

        syncBoardPositions(from: state)
    }

    /// Synchronizes all stationary pawns (with Safe-Square mini-grouping) and Master Mode Twin Blockade shields.
    func syncBoardPositions(from state: MatchState, excludingPawnIds: Set<Int> = []) {
        currentMatchState = state

        // Group pawns sharing the same outer track or home stretch square for crisp mini-grouping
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
                scale = 0.72
            case .base:
                scale = 0.96
            }

            let worldPos = worldPosition(from: norm)
            entity.position = worldPos
            entity.scale = SIMD3<Float>(repeating: scale)

            if let ring = selectionRings[pawn.id] {
                ring.position = SIMD3(worldPos.x, 0.003, worldPos.z)
            }
        }

        updateBlockadeShields(for: state)
    }

    /// Updates glowing selectable pawn rings and destination landing preview markers.
    func updateMoveHighlights(legalMoves: [LegalMove], previewedMove: LegalMove? = nil) {
        highlightedPawnIds = Set(legalMoves.map(\.pawnId))

        for (pawnId, ring) in selectionRings {
            ring.isEnabled = highlightedPawnIds.contains(pawnId)
        }

        // Clear old landing markers
        for marker in landingMarkers { marker.removeFromParent() }
        landingMarkers.removeAll()

        let movesToMark: [LegalMove]
        if let previewedMove {
            movesToMark = [previewedMove]
        } else {
            movesToMark = legalMoves
        }

        var seenDestinations: Set<PawnLocation> = []
        for move in movesToMark where seenDestinations.insert(move.toLocation).inserted {
            let norm = BoardMath.normalizedPosition(for: move.seat, location: move.toLocation, slotIndex: 0)
            let worldPos = worldPosition(from: norm)

            let color: UIColor = move.isCapture
                ? UIColor(red: 1.0, green: 0.30, blue: 0.25, alpha: 0.92)
                : UIColor(red: 0.96, green: 0.80, blue: 0.32, alpha: 0.90)
            var mat = UnlitMaterial(color: color)
            mat.blending = .transparent(opacity: .init(floatLiteral: 0.86))

            let marker = ModelEntity(mesh: landingBeaconMesh, materials: [mat])
            marker.position = SIMD3(worldPos.x, 0.004, worldPos.z)
            marker.name = "landing_\(move.pawnId)"
            // Allow tapping directly on a landing preview marker to commit that move as well!
            let hitShape = ShapeResource.generateBox(width: 0.072, height: 0.025, depth: 0.072)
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
            peakHeight: isCaptureZip ? 0.022 : 0.052,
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

    /// Maps an exact `BoardMath.NormalizedPoint` into world `(x, 0, z)` on the 1.0 x 1.0 3D board plane.
    func worldPosition(from norm: NormalizedPoint) -> SIMD3<Float> {
        SIMD3<Float>(Float(norm.u - 0.5), 0.001, Float(norm.v - 0.5))
    }

    /// Extracts pawn ID from a tapped RealityKit entity (either the pawn entity itself or a landing marker).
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

    // MARK: - Private Per-Frame Update

    private func handleFrameUpdate(deltaTime: Double) {
        guard !isPaused else { return }
        let dt = min(deltaTime, 0.05)
        idleClock += dt

        // 1. Subtle pulse on selectable pawn rings & landing preview markers
        let pulse = Float(1.0 + 0.14 * sin(idleClock * 6.0))
        for pawnId in highlightedPawnIds {
            if let ring = selectionRings[pawnId], ring.isEnabled {
                ring.scale = SIMD3(pulse, 1.0, pulse)
            }
        }
        for marker in landingMarkers {
            let mPulse = Float(0.92 + 0.16 * sin(idleClock * 7.0))
            marker.scale = SIMD3(mPulse, 1.0, mPulse)
        }

        // 2. Subtle floating crystal hover/rotation when Crystal Prism soldier theme is equipped
        if activeSoldierTheme == .crystalPrism {
            let spin = simd_quatf(angle: Float(idleClock * 1.15), axis: SIMD3(0, 1, 0))
            let bob = Float(0.004 * sin(idleClock * 3.2))
            for (pawnId, entity) in pawnEntities where !activeHopAnimations.contains(where: { $0.pawnId == pawnId }) {
                entity.orientation = spin
                if let primary = entity.children.first {
                    primary.position.y = bob
                }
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
                    pos.y += 4.0 * anim.peakHeight * t * (1.0 - t)

                    if let entity = pawnEntities[anim.pawnId] {
                        entity.position = pos
                    }
                    remaining.append(anim)
                }
            }
            activeHopAnimations = remaining
            for cb in completedCallbacks { cb() }
        }

        // 4. Blocked / Triple-6 subtle board shake
        if shakeRemaining > 0 {
            shakeRemaining = max(0, shakeRemaining - dt)
            let decay = Float(shakeRemaining / 0.28)
            let offsetX = sin(Float(idleClock * 58.0)) * shakeIntensity * decay
            rootAnchor.position.x = offsetX
        } else if rootAnchor.position.x != 0 {
            rootAnchor.position.x = 0
        }
    }

    private func updateBlockadeShields(for state: MatchState) {
        let blockades = RuleEngine.activeBlockades(in: state)
        let activeGlobals = Set(blockades.keys)

        // Remove expired shields
        for (globalIdx, entity) in blockadeShields where !activeGlobals.contains(globalIdx) {
            entity.removeFromParent()
            blockadeShields.removeValue(forKey: globalIdx)
        }

        // Add/update current Master Mode Twin Blockade shield halos
        for (globalIdx, ownerSeat) in blockades {
            let norm = BoardMath.outerTrackCoords[globalIdx].normalizedCenter
            let pos = worldPosition(from: norm)

            if let existing = blockadeShields[globalIdx] {
                existing.position = SIMD3(pos.x, 0.0025, pos.z)
            } else {
                var shieldMat = PhysicallyBasedMaterial()
                shieldMat.baseColor = .init(tint: RoyalTokens.uiColor(for: ownerSeat))
                shieldMat.metallic = .init(floatLiteral: 0.85)
                shieldMat.roughness = .init(floatLiteral: 0.22)
                shieldMat.emissiveColor = .init(color: RoyalTokens.uiColor(for: ownerSeat))
                shieldMat.emissiveIntensity = 0.65
                let shield = ModelEntity(mesh: shieldMesh, materials: [shieldMat])
                shield.position = SIMD3(pos.x, 0.0025, pos.z)
                rootAnchor.addChild(shield)
                blockadeShields[globalIdx] = shield
            }
        }
    }
}
