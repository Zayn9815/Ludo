import Foundation
import SwiftUI
import UIKit
import CoreGraphics
import RealityKit
import simd
import LudoCore

/// Owns and updates the 3D RealityKit Ludo Star board scene:
/// - Subtle, distortion-free `~9.0°` tabletop camera tilt (`1.80 m` distance, `32.8°` FOV) paired with
///   a `1.12 x 1.12` theme-matched wood/stone surround skirt at `y = -0.002` so perspective never reveals corner gaps.
/// - Selective 3D collision masking (`CollisionComponent` enabled ONLY on pawns movable by ANY die in `pendingRolls`
///   plus `landingMarkers`) + closed-form 2D ray-to-board-plane `(u, v)` fallback (`0.085` radius).
/// - Dynamic apex shadow shrink, `120 ms` damped squash-and-stretch landing settle, Arrow Mode cross-arm glide,
///   stack-count badges (`2..4`), linked golden Twin Blockade rings, and Capture / Crown radial burst rings.
@MainActor
final class BoardSceneController {
    static let cameraEye = SIMD3<Float>(0, 1.77784, 0.28158) // 1.80m at exact 9.0° tilt
    static let cameraFOVDegrees: Float = 32.8

    let rootAnchor = AnchorEntity(world: .zero)

    private var surroundSkirtEntity: ModelEntity?
    private var boardPlaneEntity: ModelEntity?
    private var pawnEntities: [Int: Entity] = [:]
    private var pawnBaseScales: [Int: Float] = [:]
    private var selectionRings: [Int: ModelEntity] = [:]
    private var landingMarkers: [ModelEntity] = []
    private var landingDestinationsByPawn: [(pawnId: Int, norm: NormalizedPoint)] = []
    private var blockadeShields: [Int: Entity] = [:]
    private var stackBadges: [String: ModelEntity] = [:]
    private var tokenArrows: [ModelEntity] = []
    private var pathBeads: [ModelEntity] = []

    private var activeRenderSignature: BoardRenderSignature?
    private var activeSoldierTheme: SoldierTheme?
    private var activeCosmetics: EquippedCosmetics = EquippedCosmetics()
    private var isBuilt = false

    private var updateSubscription: EventSubscription?

    struct PawnHopAnimation {
        let pawnId: Int
        let seat: Seat
        let waypoints: [SIMD3<Float>]
        let stepDurations: [Double]
        let arrowSegmentIndex: Int?
        let peakHeight: Float
        let isCaptureZip: Bool
        var elapsed: Double = 0
        var lastPlayedStepIndex: Int = -1
        let onStep: (Int, Bool) -> Void
        let onComplete: () -> Void
    }

    private struct LandingSettleAnimation {
        let pawnId: Int
        var elapsed: Double = 0
        let duration: Double = 0.12 // 120 ms damped squash-and-stretch settle
    }

    private struct BurstRingAnimation {
        let entity: ModelEntity
        var elapsed: Double = 0
        let duration: Double
        let startScale: Float
        let endScale: Float
    }

    private var activeHopAnimations: [PawnHopAnimation] = []
    private var activeLandingSettles: [LandingSettleAnimation] = []
    private var activeBurstRings: [BurstRingAnimation] = []

    private var shakeRemaining: Double = 0.0
    private var shakeIntensity: Float = 0.0
    private var idleClock: Double = 0.0

    var isPaused: Bool = false
    private(set) var primaryHighlightedPawnIds: Set<Int> = []
    private(set) var secondaryHighlightedPawnIds: Set<Int> = []
    var currentMatchState: MatchState?

    private let landingBeaconMesh = MeshResource.generateCylinder(height: 0.004, radius: 0.023)
    private let shieldOuterMesh = MeshResource.generateCylinder(height: 0.003, radius: 0.036)
    private let shieldInnerMesh = MeshResource.generateCylinder(height: 0.004, radius: 0.027)
    private var haloPlaneMesh: MeshResource?
    private var burstPlaneMesh: MeshResource?
    private var badgePlaneMesh: MeshResource?
    private var primaryHaloMaterial: UnlitMaterial?
    private var secondaryHaloMaterial: UnlitMaterial?
    private static var countBadgeMaterialCache: [Int: UnlitMaterial] = [:]
    private static var burstRingTexture: TextureResource?

    var allMovablePawnIds: Set<Int> {
        primaryHighlightedPawnIds.union(secondaryHighlightedPawnIds)
    }

    func buildSceneIfNeeded(cosmetics: EquippedCosmetics, state: MatchState) {
        activeCosmetics = cosmetics
        guard !isBuilt else {
            syncBoardSurface(theme: cosmetics.board, state: state)
            applySoldierTheme(cosmetics.soldier, state: state)
            return
        }
        isBuilt = true
        currentMatchState = state

        // 1. Subtle ~9.0° tabletop perspective camera framing the 1.0 x 1.0 board cleanly inside the bezel
        let camera = PerspectiveCamera()
        camera.camera.fieldOfViewInDegrees = Self.cameraFOVDegrees
        camera.look(at: .zero, from: Self.cameraEye, relativeTo: nil)
        rootAnchor.addChild(camera)

        // 2. Balanced 3-point tabletop studio lighting for 24K gold rims & PBR clearcoat domes
        let keyLight = DirectionalLight()
        keyLight.light.color = .white
        keyLight.light.intensity = 2600
        keyLight.look(at: .zero, from: SIMD3<Float>(-0.65, 2.25, 0.95), relativeTo: nil)
        rootAnchor.addChild(keyLight)

        let fillLight = DirectionalLight()
        fillLight.light.color = UIColor(red: 0.94, green: 0.96, blue: 1.0, alpha: 1.0)
        fillLight.light.intensity = 1550
        fillLight.look(at: .zero, from: SIMD3<Float>(0.85, 2.0, -0.70), relativeTo: nil)
        rootAnchor.addChild(fillLight)

        // 3. 1.12 x 1.12 theme-matched surround skirt at y = -0.002 eliminating any corner gap under ~9° tilt
        if let skirtMesh = DiceMeshFactory.makeExactBoardPlaneMesh(size: 1.12) {
            let skirt = ModelEntity(mesh: skirtMesh, materials: [makeSurroundSkirtMaterial(for: cosmetics.board)])
            skirt.position = SIMD3(0, -0.002, 0)
            skirt.name = "BoardSurroundSkirt"
            rootAnchor.addChild(skirt)
            surroundSkirtEntity = skirt
        }

        // 4. Exact 1.0 x 1.0 UV-mapped board plane at y = 0.0
        if let planeMesh = DiceMeshFactory.makeExactBoardPlaneMesh(size: 1.0) {
            let plane = ModelEntity(mesh: planeMesh, materials: [UnlitMaterial()])
            plane.position = .zero
            plane.name = "BoardPlane"
            rootAnchor.addChild(plane)
            boardPlaneEntity = plane
        }

        haloPlaneMesh = DiceMeshFactory.makeExactBoardPlaneMesh(size: 0.080)
        burstPlaneMesh = DiceMeshFactory.makeExactBoardPlaneMesh(size: 0.090)
        badgePlaneMesh = DiceMeshFactory.makeExactBoardPlaneMesh(size: 0.025)
        primaryHaloMaterial = SoldierMeshFactory.makeSelectionHaloMaterial()
        secondaryHaloMaterial = SoldierMeshFactory.makeSecondaryHaloMaterial()

        syncBoardSurface(theme: cosmetics.board, state: state)
        rebuildPawns(for: state, soldierTheme: cosmetics.soldier)
    }

    func retainUpdateSubscription(_ subscription: EventSubscription) {
        updateSubscription = subscription
    }

    func stepFrame(deltaTime: Double) {
        handleFrameUpdate(deltaTime: deltaTime)
    }

    func syncBoardSurface(theme: BoardTheme, state: MatchState) {
        let unlockedSeats = Set(state.config.activeSeats.filter { state.captureCountForGate(seat: $0) >= 1 })
        let signature = BoardRenderSignature(
            theme: theme,
            variant: state.config.variant,
            captureGateActive: state.config.enforcesCaptureGate,
            unlockedGateSeats: state.config.enforcesCaptureGate ? unlockedSeats : []
        )
        guard activeRenderSignature != signature else { return }
        let themeChanged = (activeRenderSignature?.theme != theme)
        activeRenderSignature = signature

        if themeChanged, let skirt = surroundSkirtEntity {
            skirt.model?.materials = [makeSurroundSkirtMaterial(for: theme)]
        }

        guard let plane = boardPlaneEntity else { return }
        // Release previous 2K board texture immediately before assigning new one (< ~80 MB active RAM)
        plane.model?.materials = []

        var mat = UnlitMaterial()
        if let texture = BoardTextureCompositor.makeBoardTexture(
            for: signature.theme,
            variant: signature.variant,
            captureGateActive: signature.captureGateActive,
            unlockedGateSeats: signature.unlockedGateSeats
        ) {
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
        pawnBaseScales.removeAll()
        selectionRings.removeAll()

        let hMesh = haloPlaneMesh ?? MeshResource.generateCylinder(height: 0.002, radius: 0.036)
        let hMat = primaryHaloMaterial ?? UnlitMaterial(color: .white)

        for pawn in state.pawns {
            // Start with collision disabled; enabled selectively ONLY on movable pawns during `.awaitingMove`!
            let entity = SoldierMeshFactory.makeSoldierEntity(
                theme: soldierTheme,
                seat: pawn.seat,
                name: "pawn_\(pawn.id)",
                interactive: false
            )
            rootAnchor.addChild(entity)
            pawnEntities[pawn.id] = entity
            pawnBaseScales[pawn.id] = 1.0

            let ring = ModelEntity(mesh: hMesh, materials: [hMat])
            ring.isEnabled = false
            rootAnchor.addChild(ring)
            selectionRings[pawn.id] = ring
        }

        syncBoardPositions(from: state)
    }

    func syncBoardPositions(from state: MatchState, excludingPawnIds: Set<Int> = []) {
        currentMatchState = state
        if let currentTheme = activeRenderSignature?.theme {
            syncBoardSurface(theme: currentTheme, state: state)
        }

        struct SquareKey: Hashable {
            let isOuter: Bool
            let seatRaw: Int
            let index: Int

            var badgeId: String { "\(isOuter ? "o" : "h")_\(seatRaw)_\(index)" }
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
            pawnBaseScales[pawn.id] = scale

            if let body = entity.findEntity(named: "token_body"),
               !activeLandingSettles.contains(where: { $0.pawnId == pawn.id }) {
                body.position = .zero
                body.scale = SIMD3<Float>(repeating: 1.0)
            }
            if let shadow = entity.findEntity(named: "token_shadow") {
                shadow.position = SIMD3(0, 0.0006, 0)
                shadow.scale = SIMD3<Float>(repeating: 1.0)
            }

            if let ring = selectionRings[pawn.id] {
                let ringScale: Float = pawn.location.isInBase ? 1.12 : 1.0
                ring.position = SIMD3(worldPos.x, 0.0022, worldPos.z)
                ring.scale = SIMD3(ringScale, 1.0, ringScale)
            }
        }

        updateStackBadges(groups: groups.map { ($0.key.badgeId, $0.key.isOuter, $0.key.seatRaw, $0.key.index, $0.value.count) })
        updateBlockadeShields(for: state)
    }

    /// Updates multi-die selection halos, landing beacons, and selective 3D collision masking:
    /// - Enables `CollisionComponent`/`InputTargetComponent` ONLY on pawns movable by ANY die in `state.pendingRolls`!
    /// - Disables collision on all non-movable/enemy pawns so co-located stacks NEVER block raycasts!
    func updateMoveHighlights(for state: MatchState, previewedMove: LegalMove? = nil) {
        currentMatchState = state
        let buckets = RuleEngine.movablePawnBuckets(in: state)
        primaryHighlightedPawnIds = buckets.primarySelectedPawnIds
        secondaryHighlightedPawnIds = buckets.secondaryQueuedPawnIds
        let movableUnion = allMovablePawnIds
        let controlledSeat = state.controlledSeatForCurrentTurn()

        let pMat = primaryHaloMaterial ?? UnlitMaterial(color: .white)
        let sMat = secondaryHaloMaterial ?? pMat

        for arrow in tokenArrows { arrow.removeFromParent() }
        tokenArrows.removeAll()
        for bead in pathBeads { bead.removeFromParent() }
        pathBeads.removeAll()

        let arrowMesh = MeshResource.generateCone(height: 0.024, radius: 0.012)
        let arrowMat = UnlitMaterial(color: UIColor(red: 1.0, green: 0.88, blue: 0.22, alpha: 1.0))

        for (pawnId, entity) in pawnEntities {
            let isMovable = movableUnion.contains(pawnId)
            let isPrimary = primaryHighlightedPawnIds.contains(pawnId)
            SoldierMeshFactory.setCollisionEnabled(isMovable, on: entity)

            // `token_disable` visual contrast: gently dim non-movable friendly tokens, pop movable ones
            let baseScale = pawnBaseScales[pawnId] ?? 1.0
            if let pawn = state.pawn(id: pawnId), pawn.seat == controlledSeat, !movableUnion.isEmpty {
                let factor: Float = isPrimary ? 1.07 : (isMovable ? 1.02 : 0.87)
                entity.scale = SIMD3<Float>(repeating: baseScale * factor)
            } else {
                entity.scale = SIMD3<Float>(repeating: baseScale)
            }

            if let ring = selectionRings[pawnId] {
                if isPrimary {
                    ring.model?.materials = [pMat]
                    ring.isEnabled = true
                } else if secondaryHighlightedPawnIds.contains(pawnId) {
                    ring.model?.materials = [sMat]
                    ring.isEnabled = true
                } else {
                    ring.isEnabled = false
                }
            }

            // Bouncing 3D pointer arrow (`tokenArrowFx`) hovering cleanly above primary movable pawns
            if isPrimary {
                let arrow = ModelEntity(mesh: arrowMesh, materials: [arrowMat])
                arrow.orientation = simd_quatf(angle: .pi, axis: SIMD3<Float>(1, 0, 0))
                arrow.position = SIMD3(entity.position.x, 0.092, entity.position.z)
                arrow.name = "token_arrow_\(pawnId)"
                rootAnchor.addChild(arrow)
                tokenArrows.append(arrow)
            }
        }

        for marker in landingMarkers { marker.removeFromParent() }
        landingMarkers.removeAll()
        landingDestinationsByPawn.removeAll()

        let movesToMark = previewedMove.map { [$0] } ?? buckets.selectedMoves
        var seenDestinations: Set<PawnLocation> = []
        var seenPathTiles: Set<PawnLocation> = []
        var pawnIdsByDestination: [PawnLocation: Set<Int>] = [:]
        for move in movesToMark {
            pawnIdsByDestination[move.toLocation, default: []].insert(move.pawnId)
        }

        let beadMesh = MeshResource.generateCylinder(height: 0.0022, radius: 0.011)
        for move in movesToMark {
            // `BoardPathHighlighter`: glowing step-by-step beads leading up to the final landing beacon
            if move.path.count > 1 {
                for stepLoc in move.path.dropLast() where seenPathTiles.insert(stepLoc).inserted {
                    let norm = BoardMath.normalizedPosition(for: move.seat, location: stepLoc, slotIndex: 0)
                    let pos = worldPosition(from: norm)
                    var bMat = UnlitMaterial(color: RoyalTokens.uiColor(for: move.seat).withAlphaComponent(0.62))
                    bMat.blending = .transparent(opacity: .init(floatLiteral: 0.62))
                    let bead = ModelEntity(mesh: beadMesh, materials: [bMat])
                    bead.position = SIMD3(pos.x, 0.0024, pos.z)
                    rootAnchor.addChild(bead)
                    pathBeads.append(bead)
                }
            }

            guard seenDestinations.insert(move.toLocation).inserted else { continue }
            let norm = BoardMath.normalizedPosition(for: move.seat, location: move.toLocation, slotIndex: 0)
            let worldPos = worldPosition(from: norm)

            let color: UIColor = move.isCapture
                ? UIColor(red: 1.0, green: 0.24, blue: 0.20, alpha: 0.92)
                : RoyalTokens.uiColor(for: move.seat).withAlphaComponent(0.82)
            var mat = UnlitMaterial(color: color)
            mat.blending = .transparent(opacity: .init(floatLiteral: 0.84))

            let marker = ModelEntity(mesh: landingBeaconMesh, materials: [mat])
            marker.position = SIMD3(worldPos.x, 0.0032, worldPos.z)
            marker.name = "landing_\(move.pawnId)"
            let hitShape = ShapeResource.generateBox(width: 0.068, height: 0.032, depth: 0.068)
            marker.components.set(CollisionComponent(shapes: [hitShape]))
            marker.components.set(InputTargetComponent(allowedInputTypes: .all))
            rootAnchor.addChild(marker)
            landingMarkers.append(marker)

            if pawnIdsByDestination[move.toLocation]?.count == 1 {
                landingDestinationsByPawn.append((pawnId: move.pawnId, norm: norm))
            }
        }
    }

    func clearMoveHighlights() {
        primaryHighlightedPawnIds.removeAll()
        secondaryHighlightedPawnIds.removeAll()
        for (pawnId, entity) in pawnEntities {
            SoldierMeshFactory.setCollisionEnabled(false, on: entity)
            let baseScale = pawnBaseScales[pawnId] ?? 1.0
            entity.scale = SIMD3<Float>(repeating: baseScale)
        }
        for ring in selectionRings.values {
            ring.isEnabled = false
        }
        for arrow in tokenArrows { arrow.removeFromParent() }
        tokenArrows.removeAll()
        for bead in pathBeads { bead.removeFromParent() }
        pathBeads.removeAll()
        for marker in landingMarkers {
            marker.removeFromParent()
        }
        landingMarkers.removeAll()
        landingDestinationsByPawn.removeAll()
    }

    func animatePawnHop(
        pawnId: Int,
        seat: Seat,
        slotIndex: Int,
        fromLocation: PawnLocation,
        path: [PawnLocation],
        stepDuration: Double,
        didTakeArrowShortcut: Bool = false,
        arrowGlideDuration: Double = 0.22,
        isCaptureZip: Bool,
        onStep: @escaping (Int, Bool) -> Void,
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

        let segCount = max(1, waypoints.count - 1)
        let arrowIdx: Int? = (didTakeArrowShortcut && segCount >= 1) ? (segCount - 1) : nil
        let durations: [Double] = (0..<segCount).map { idx in
            (idx == arrowIdx) ? max(0.08, arrowGlideDuration) : max(0.012, stepDuration)
        }

        let anim = PawnHopAnimation(
            pawnId: pawnId,
            seat: seat,
            waypoints: waypoints,
            stepDurations: durations,
            arrowSegmentIndex: arrowIdx,
            peakHeight: isCaptureZip ? 0.024 : 0.062,
            isCaptureZip: isCaptureZip,
            onStep: onStep,
            onComplete: onComplete
        )
        activeHopAnimations.removeAll { $0.pawnId == pawnId }
        activeLandingSettles.removeAll { $0.pawnId == pawnId }
        activeHopAnimations.append(anim)
    }

    /// Spawns an expanding radial shockwave burst ring on Capture or Crown (`56`) finish.
    func triggerBurstRing(at location: PawnLocation, for seat: Seat, slotIndex: Int = 0, isCapture: Bool) {
        if isCapture {
            triggerKillFX(at: location, for: seat, slotIndex: slotIndex, theme: activeCosmetics.killFX)
        } else {
            triggerHomeCrownFX(at: location, for: seat, slotIndex: slotIndex)
        }
    }

    /// Cosmetic Slot 5 — Kill FX (themed dual-ring impact shockwave + subtle camera shake).
    func triggerKillFX(at location: PawnLocation, for seat: Seat, slotIndex: Int = 0, theme: KillFXTheme) {
        let primaryTint: UIColor
        let secondaryTint: UIColor
        switch theme {
        case .royalBurst:    primaryTint = UIColor(red: 1.0, green: 0.30, blue: 0.22, alpha: 1.0); secondaryTint = UIColor(red: 1.0, green: 0.85, blue: 0.22, alpha: 1.0)
        case .swordSlash:    primaryTint = UIColor(red: 1.0, green: 0.90, blue: 0.35, alpha: 1.0); secondaryTint = .white
        case .dragonFlame:   primaryTint = UIColor(red: 1.0, green: 0.42, blue: 0.08, alpha: 1.0); secondaryTint = UIColor(red: 1.0, green: 0.84, blue: 0.14, alpha: 1.0)
        case .starlightNova: primaryTint = UIColor(red: 0.86, green: 0.34, blue: 1.0, alpha: 1.0); secondaryTint = UIColor(red: 0.48, green: 0.92, blue: 1.0, alpha: 1.0)
        case .thunderStrike: primaryTint = UIColor(red: 0.36, green: 0.86, blue: 1.0, alpha: 1.0); secondaryTint = .white
        }
        spawnRing(at: location, for: seat, slotIndex: slotIndex, tint: primaryTint, duration: 0.36, startScale: 0.32, endScale: 2.05)
        spawnRing(at: location, for: seat, slotIndex: slotIndex, tint: secondaryTint, duration: 0.26, startScale: 0.18, endScale: 1.35)
        triggerBoardShake(intensity: 0.011, duration: 0.24)
    }

    /// Cosmetic Slot 6 — Safe Star Shield Pulse (`0.500 s` glowing barrier halo).
    func triggerSafeShieldFX(at location: PawnLocation, for seat: Seat, slotIndex: Int = 0, theme: SafeFXTheme) {
        let tint: UIColor
        switch theme {
        case .goldenStarPulse: tint = UIColor(red: 1.0, green: 0.88, blue: 0.30, alpha: 1.0)
        case .aegisShield:     tint = UIColor(red: 0.38, green: 0.84, blue: 1.0, alpha: 1.0)
        case .lotusBloom:      tint = UIColor(red: 0.95, green: 0.42, blue: 0.88, alpha: 1.0)
        case .emeraldDome:     tint = UIColor(red: 0.24, green: 0.92, blue: 0.48, alpha: 1.0)
        }
        spawnRing(at: location, for: seat, slotIndex: slotIndex, tint: tint, duration: AnimationTimingSpec.safeShieldPulse, startScale: 0.35, endScale: 1.55)
    }

    /// Cosmetic Slot 7 — Moving Trail FX (glowing ribbon/spark bead dropped behind hopping pawns).
    func triggerTrailDot(at worldPos: SIMD3<Float>, seat: Seat, theme: TrailFXTheme) {
        guard theme != .none else { return }
        let tint: UIColor
        switch theme {
        case .goldDust:    tint = UIColor(red: 1.0, green: 0.86, blue: 0.26, alpha: 1.0)
        case .cometArc:    tint = UIColor(red: 0.56, green: 0.92, blue: 1.0, alpha: 1.0)
        case .frostShards: tint = UIColor(red: 0.72, green: 0.96, blue: 1.0, alpha: 1.0)
        case .emberRibbon: tint = UIColor(red: 1.0, green: 0.46, blue: 0.12, alpha: 1.0)
        case .none:        return
        }
        let mesh = burstPlaneMesh ?? MeshResource.generateCylinder(height: 0.001, radius: 0.025)
        var mat = UnlitMaterial()
        if let tex = Self.sharedBurstRingTexture() {
            mat.color = .init(tint: tint, texture: .init(tex))
        } else {
            mat.color = .init(tint: tint)
        }
        mat.blending = .transparent(opacity: .init(floatLiteral: 0.82))
        let entity = ModelEntity(mesh: mesh, materials: [mat])
        entity.position = SIMD3(worldPos.x, 0.0030, worldPos.z)
        entity.scale = SIMD3<Float>(repeating: 0.26)
        rootAnchor.addChild(entity)
        activeBurstRings.append(
            BurstRingAnimation(entity: entity, elapsed: 0, duration: 0.28, startScale: 0.26, endScale: 0.68)
        )
    }

    /// Cosmetic Slot 8 / Home `token_hide` Sparkle Burst.
    func triggerHomeCrownFX(at location: PawnLocation, for seat: Seat, slotIndex: Int = 0) {
        spawnRing(at: location, for: seat, slotIndex: slotIndex, tint: UIColor(red: 1.0, green: 0.88, blue: 0.28, alpha: 1.0), duration: 0.48, startScale: 0.35, endScale: 2.35)
        spawnRing(at: location, for: seat, slotIndex: slotIndex, tint: .white, duration: 0.32, startScale: 0.20, endScale: 1.45)
    }

    private func spawnRing(at location: PawnLocation, for seat: Seat, slotIndex: Int, tint: UIColor, duration: Double, startScale: Float, endScale: Float) {
        let mesh = burstPlaneMesh ?? MeshResource.generateCylinder(height: 0.001, radius: 0.045)
        let norm = BoardMath.normalizedPosition(for: seat, location: location, slotIndex: slotIndex)
        let pos = worldPosition(from: norm)

        var mat = UnlitMaterial()
        if let tex = Self.sharedBurstRingTexture() {
            mat.color = .init(tint: tint, texture: .init(tex))
        } else {
            mat.color = .init(tint: tint)
        }
        mat.blending = .transparent(opacity: .init(floatLiteral: 0.92))

        let entity = ModelEntity(mesh: mesh, materials: [mat])
        entity.position = SIMD3(pos.x, 0.0038, pos.z)
        entity.scale = SIMD3<Float>(repeating: startScale)
        rootAnchor.addChild(entity)

        activeBurstRings.append(
            BurstRingAnimation(entity: entity, elapsed: 0, duration: duration, startScale: startScale, endScale: endScale)
        )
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
            if node.name.hasPrefix("pawn_"), let id = Int(node.name.dropFirst(5)), allMovablePawnIds.contains(id) {
                return id
            }
            if node.name.hasPrefix("landing_"), let id = Int(node.name.dropFirst(8)), allMovablePawnIds.contains(id) {
                return id
            }
            current = node.parent
        }
        return nil
    }

    /// Deterministic closed-form 2D tap fallback intersecting the ~9.0° `PerspectiveCamera` ray
    /// with the board token plane (`y = 0.008`), converting to normalized `(u, v)`, and matching the closest
    /// movable pawn (by any die in `pendingRolls`) or unambiguous landing tile within `0.085` normalized radius.
    func resolvePawnIdFrom2DTap(at point: CGPoint, viewportSize: CGSize) -> Int? {
        guard viewportSize.width > 1, viewportSize.height > 1 else { return nil }
        let movableIds = allMovablePawnIds
        guard !movableIds.isEmpty else { return nil }

        let nx = Float((2.0 * point.x / viewportSize.width) - 1.0)
        let ny = Float(1.0 - (2.0 * point.y / viewportSize.height))
        let aspect = Float(viewportSize.width / viewportSize.height)
        let tanHalfFov = tan((Self.cameraFOVDegrees * .pi / 180.0) * 0.5)

        let forward = simd_normalize(-Self.cameraEye)
        let right = SIMD3<Float>(1, 0, 0)
        let camUp = simd_normalize(simd_cross(right, forward))

        let rayDir = simd_normalize(
            forward
            + right * (nx * tanHalfFov * aspect)
            + camUp * (ny * tanHalfFov)
        )
        guard abs(rayDir.y) > 1e-4 else { return nil }
        let targetPlaneY: Float = 0.008
        let rayT = (targetPlaneY - Self.cameraEye.y) / rayDir.y
        guard rayT > 0 else { return nil }

        let worldHit = Self.cameraEye + rayDir * rayT
        let tapU = Double(worldHit.x + 0.5)
        let tapV = Double(worldHit.z + 0.5)
        let maxRadius = 0.085

        var bestPawnId: Int?
        var bestEffectiveDist = maxRadius

        for pawnId in movableIds {
            guard let entity = pawnEntities[pawnId] else { continue }
            let pu = Double(entity.position.x + 0.5)
            let pv = Double(entity.position.z + 0.5)
            let rawDist = hypot(tapU - pu, tapV - pv)
            // Tiny tie-break preference (0.003) toward primary selected die when stacked with secondary pawn
            let effective = primaryHighlightedPawnIds.contains(pawnId) ? max(0, rawDist - 0.003) : rawDist
            if effective <= maxRadius && effective < bestEffectiveDist {
                bestEffectiveDist = effective
                bestPawnId = pawnId
            }
        }

        for dest in landingDestinationsByPawn where movableIds.contains(dest.pawnId) {
            let dist = hypot(tapU - dest.norm.u, tapV - dest.norm.v)
            if dist <= (maxRadius * 0.85) && dist < bestEffectiveDist {
                bestEffectiveDist = dist
                bestPawnId = dest.pawnId
            }
        }

        return bestPawnId
    }

    // MARK: - 60/120fps Frame Loop

    private func handleFrameUpdate(deltaTime: Double) {
        guard !isPaused else { return }
        let dt = min(deltaTime, 0.05)
        idleClock += dt

        // 1. Rotate & pulse primary (bright white) and secondary (subtle gold) selection halos
        let primaryPulse = Float(1.03 + 0.11 * sin(idleClock * 6.2))
        let secondaryPulse = Float(0.96 + 0.06 * sin(idleClock * 4.4))
        let haloSpin = simd_quatf(angle: Float(idleClock * 1.35), axis: SIMD3(0, 1, 0))
        let revSpin = simd_quatf(angle: Float(-idleClock * 0.85), axis: SIMD3(0, 1, 0))

        for pawnId in primaryHighlightedPawnIds {
            if let ring = selectionRings[pawnId], ring.isEnabled {
                ring.scale = SIMD3(primaryPulse, 1.0, primaryPulse)
                ring.orientation = haloSpin
            }
        }
        for pawnId in secondaryHighlightedPawnIds {
            if let ring = selectionRings[pawnId], ring.isEnabled {
                ring.scale = SIMD3(secondaryPulse, 1.0, secondaryPulse)
                ring.orientation = revSpin
            }
        }
        for marker in landingMarkers {
            let mPulse = Float(0.88 + 0.18 * sin(idleClock * 7.0))
            marker.scale = SIMD3(mPulse, 1.0, mPulse)
        }
        for shield in blockadeShields.values {
            let sPulse = Float(0.96 + 0.07 * sin(idleClock * 4.8))
            shield.scale = SIMD3(sPulse, 1.0, sPulse)
        }

        // 2. Subtle floating crystal hover when Crystal Prism theme is equipped
        if activeSoldierTheme == .crystalPrism {
            let spin = simd_quatf(angle: Float(idleClock * 1.15), axis: SIMD3(0, 1, 0))
            for (pawnId, entity) in pawnEntities where !activeHopAnimations.contains(where: { $0.pawnId == pawnId }) {
                entity.findEntity(named: "token_body")?.orientation = spin
            }
        }

        // 3. Advance active tile-by-tile pawn hops, Arrow Mode cross-arm glides, and backward capture zips
        if !activeHopAnimations.isEmpty {
            var completedCallbacks: [() -> Void] = []
            var remaining: [PawnHopAnimation] = []

            for var anim in activeHopAnimations {
                anim.elapsed += dt
                let totalDur = anim.stepDurations.reduce(0.0, +)

                if anim.elapsed >= totalDur {
                    if let entity = pawnEntities[anim.pawnId], let finalPos = anim.waypoints.last {
                        let baseScale = pawnBaseScales[anim.pawnId] ?? 1.0
                        entity.position = finalPos
                        entity.scale = SIMD3<Float>(repeating: baseScale)
                        if let body = entity.findEntity(named: "token_body") {
                            body.position = .zero
                            body.scale = SIMD3<Float>(repeating: 1.0)
                        }
                        if let shadow = entity.findEntity(named: "token_shadow") {
                            shadow.scale = SIMD3<Float>(repeating: 1.0)
                        }
                        if !anim.isCaptureZip {
                            activeLandingSettles.append(LandingSettleAnimation(pawnId: anim.pawnId))
                        }
                    }
                    completedCallbacks.append(anim.onComplete)
                } else {
                    var cumulative = 0.0
                    var segIdx = 0
                    var localT: Float = 0.0

                    for (idx, dur) in anim.stepDurations.enumerated() {
                        if anim.elapsed < cumulative + dur || idx == anim.stepDurations.count - 1 {
                            segIdx = idx
                            let frac = (anim.elapsed - cumulative) / max(0.001, dur)
                            localT = Float(min(1.0, max(0.0, frac)))
                            break
                        }
                        cumulative += dur
                    }

                    let isArrowGlide = (anim.arrowSegmentIndex == segIdx)
                    if segIdx > anim.lastPlayedStepIndex {
                        anim.lastPlayedStepIndex = segIdx
                        anim.onStep(segIdx, isArrowGlide)
                        if !anim.isCaptureZip {
                            triggerTrailDot(at: anim.waypoints[segIdx], seat: anim.seat, theme: activeCosmetics.trailFX)
                        }
                    }

                    let a = anim.waypoints[segIdx]
                    let b = anim.waypoints[segIdx + 1]
                    let easedT: Float = isArrowGlide
                        ? (localT * localT * (3.0 - 2.0 * localT))
                        : localT
                    let groundPos = simd_mix(a, b, SIMD3<Float>(repeating: easedT))
                    let hopArc = 4.0 * localT * (1.0 - localT)
                    let liftY = (isArrowGlide ? 0.016 : anim.peakHeight) * hopArc

                    if let entity = pawnEntities[anim.pawnId] {
                        entity.position = groundPos
                        if let body = entity.findEntity(named: "token_body") {
                            body.position = SIMD3(0, liftY, 0)
                            let stretch = anim.isCaptureZip ? 0.90 : (1.0 + (isArrowGlide ? 0.08 : 0.16) * hopArc)
                            body.scale = SIMD3(stretch * 0.96, stretch * 1.06, stretch * 0.96)
                        } else {
                            entity.position.y += liftY
                        }
                        if let shadow = entity.findEntity(named: "token_shadow") {
                            let shadowShrink = max(0.54, 1.0 - 0.38 * hopArc)
                            shadow.scale = SIMD3(shadowShrink, 1.0, shadowShrink)
                        }
                    }
                    remaining.append(anim)
                }
            }
            activeHopAnimations = remaining
            for cb in completedCallbacks { cb() }
        }

        // 4. Advance 120 ms damped squash-and-stretch landing settles
        if !activeLandingSettles.isEmpty {
            var remainingSettles: [LandingSettleAnimation] = []
            for var settle in activeLandingSettles {
                settle.elapsed += dt
                let u = Float(min(1.0, settle.elapsed / settle.duration))
                if let body = pawnEntities[settle.pawnId]?.findEntity(named: "token_body") {
                    if u >= 1.0 {
                        body.scale = SIMD3<Float>(repeating: 1.0)
                    } else {
                        let squash = 0.17 * sin(u * .pi * 2.0) * (1.0 - u)
                        body.scale = SIMD3(1.0 + squash, max(0.76, 1.0 - 0.85 * squash), 1.0 + squash)
                        remainingSettles.append(settle)
                    }
                }
            }
            activeLandingSettles = remainingSettles
        }

        // 5. Advance expanding Capture / Safe / Trail / Crown radial burst rings
        if !activeBurstRings.isEmpty {
            var remainingBursts: [BurstRingAnimation] = []
            for var burst in activeBurstRings {
                burst.elapsed += dt
                let u = Float(min(1.0, burst.elapsed / burst.duration))
                if u >= 1.0 {
                    burst.entity.removeFromParent()
                } else {
                    let eased = 1.0 - pow(1.0 - u, 2.4)
                    let s = simd_mix(burst.startScale, burst.endScale, eased)
                    burst.entity.scale = SIMD3(s, 1.0, s)
                    let alpha = max(0.02, 0.92 * (1.0 - u))
                    if var mat = burst.entity.model?.materials.first as? UnlitMaterial {
                        mat.blending = .transparent(opacity: .init(floatLiteral: alpha))
                        burst.entity.model?.materials = [mat]
                    }
                    remainingBursts.append(burst)
                }
            }
            activeBurstRings = remainingBursts
        }

        // 6. Bouncing 3D pointer arrows (`tokenArrowFx`) over primary movable pawns
        if !tokenArrows.isEmpty {
            let bob = Float(sin(idleClock * 11.5)) * 0.011
            for arrow in tokenArrows {
                arrow.position.y = 0.094 + bob
            }
        }

        // 7. Blocked / Triple-6 board shake
        if shakeRemaining > 0 {
            shakeRemaining = max(0, shakeRemaining - dt)
            let decay = Float(shakeRemaining / 0.28)
            rootAnchor.position.x = sin(Float(idleClock * 58.0)) * shakeIntensity * decay
        } else if rootAnchor.position.x != 0 {
            rootAnchor.position.x = 0
        }
    }

    // MARK: - Surround Skirt, Stack Badges, Linked Blockade Shields & Burst Ring Helpers

    private func makeSurroundSkirtMaterial(for theme: BoardTheme) -> UnlitMaterial {
        let color: UIColor = switch theme {
        case .royalClassic, .mahoganyClub:
            UIColor(red: 0.42, green: 0.25, blue: 0.14, alpha: 1.0)
        case .mughalMarble:
            UIColor(red: 0.74, green: 0.68, blue: 0.58, alpha: 1.0)
        case .obsidianNeon:
            UIColor(red: 0.11, green: 0.12, blue: 0.16, alpha: 1.0)
        case .imperialJade:
            UIColor(red: 0.20, green: 0.38, blue: 0.28, alpha: 1.0)
        case .desertSandstone:
            UIColor(red: 0.54, green: 0.34, blue: 0.21, alpha: 1.0)
        }
        return UnlitMaterial(color: color)
    }

    private func updateStackBadges(groups: [(id: String, isOuter: Bool, seatRaw: Int, index: Int, count: Int)]) {
        let multiGroups = groups.filter { $0.count >= 2 }
        let activeKeys = Set(multiGroups.map(\.id))

        for (key, badge) in stackBadges where !activeKeys.contains(key) {
            badge.removeFromParent()
            stackBadges.removeValue(forKey: key)
        }

        let bMesh = badgePlaneMesh ?? MeshResource.generateCylinder(height: 0.001, radius: 0.012)
        for item in multiGroups {
            let norm: NormalizedPoint
            if item.isOuter {
                norm = BoardMath.outerTrackCoords[item.index].normalizedCenter
            } else if let seat = Seat(rawValue: item.seatRaw) {
                norm = BoardMath.homeStretchCoords(for: seat)[max(0, min(4, item.index))].normalizedCenter
            } else {
                continue
            }
            let pos = worldPosition(from: norm.offset(du: 0.019, dv: -0.019))
            let mat = Self.stackCountMaterial(for: min(4, item.count))

            if let existing = stackBadges[item.id] {
                existing.position = SIMD3(pos.x, 0.028, pos.z)
                existing.model?.materials = [mat]
            } else {
                let badge = ModelEntity(mesh: bMesh, materials: [mat])
                badge.position = SIMD3(pos.x, 0.028, pos.z)
                rootAnchor.addChild(badge)
                stackBadges[item.id] = badge
            }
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
                existing.position = SIMD3(pos.x, 0.0024, pos.z)
            } else {
                let container = Entity()
                container.position = SIMD3(pos.x, 0.0024, pos.z)

                var goldOuter = UnlitMaterial(color: UIColor(red: 1.0, green: 0.84, blue: 0.22, alpha: 0.88))
                goldOuter.blending = .transparent(opacity: .init(floatLiteral: 0.85))
                let outer = ModelEntity(mesh: shieldOuterMesh, materials: [goldOuter])
                container.addChild(outer)

                var seatInner = UnlitMaterial(color: RoyalTokens.uiColor(for: ownerSeat).withAlphaComponent(0.75))
                seatInner.blending = .transparent(opacity: .init(floatLiteral: 0.72))
                let inner = ModelEntity(mesh: shieldInnerMesh, materials: [seatInner])
                inner.position = SIMD3(0, 0.0005, 0)
                container.addChild(inner)

                rootAnchor.addChild(container)
                blockadeShields[globalIdx] = container
            }
        }
    }

    private static func stackCountMaterial(for count: Int) -> UnlitMaterial {
        if let cached = countBadgeMaterialCache[count] { return cached }
        let dim: CGFloat = 128
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1.0
        format.opaque = false

        let img = UIGraphicsImageRenderer(size: CGSize(width: dim, height: dim), format: format).image { ctx in
            let cg = ctx.cgContext
            let circle = CGRect(x: 8, y: 8, width: dim - 16, height: dim - 16)
            UIColor(red: 0.14, green: 0.11, blue: 0.18, alpha: 0.94).setFill()
            cg.fillEllipse(in: circle)
            UIColor(red: 1.0, green: 0.84, blue: 0.28, alpha: 1.0).setStroke()
            cg.setLineWidth(8.0)
            cg.strokeEllipse(in: circle)

            let text = "\(count)x" as NSString
            let font = UIFont.systemFont(ofSize: 52, weight: .black)
            let attrs: [NSAttributedString.Key: Any] = [
                .font: font,
                .foregroundColor: UIColor.white
            ]
            let size = text.size(withAttributes: attrs)
            text.draw(
                at: CGPoint(x: (dim - size.width) * 0.5, y: (dim - size.height) * 0.5),
                withAttributes: attrs
            )
        }

        var mat = UnlitMaterial()
        if let cgImg = img.cgImage,
           let tex = try? TextureResource(image: cgImg, options: .init(semantic: .color)) {
            mat.color = .init(tint: .white, texture: .init(tex))
        }
        mat.blending = .transparent(opacity: .init(floatLiteral: 0.95))
        countBadgeMaterialCache[count] = mat
        return mat
    }

    private static func sharedBurstRingTexture() -> TextureResource? {
        if let burstRingTexture { return burstRingTexture }
        let dim: CGFloat = 256
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1.0
        format.opaque = false

        let img = UIGraphicsImageRenderer(size: CGSize(width: dim, height: dim), format: format).image { ctx in
            let cg = ctx.cgContext
            UIColor.white.withAlphaComponent(0.35).setStroke()
            cg.setLineWidth(26)
            cg.strokeEllipse(in: CGRect(x: 24, y: 24, width: dim - 48, height: dim - 48))

            UIColor.white.setStroke()
            cg.setLineWidth(12)
            cg.strokeEllipse(in: CGRect(x: 24, y: 24, width: dim - 48, height: dim - 48))
        }

        guard let cgImg = img.cgImage,
              let tex = try? TextureResource(image: cgImg, options: .init(semantic: .color)) else {
            return nil
        }
        burstRingTexture = tex
        return tex
    }
}
