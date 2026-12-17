import Foundation
import UIKit
import CoreGraphics
import RealityKit
import simd
import LudoCore

/// Builds all 6 3D soldier silhouettes on-device via `MeshDescriptor`.
/// - Separates `"token_shadow"` (pinned to `y = 0.0006` on the board surface) from `"token_body"`
///   so contact shadows shrink/fade realistically at hop apexes while `"token_body"` executes parabolic arcs
///   and `120 ms` damped squash-and-stretch landing settles.
/// - Upgrades top-cap medallions to `512x512` high-DPI radial dome shading with `PhysicallyBasedMaterial` clearcoat.
/// - Supports dynamic per-pawn collision toggling so non-movable pawns never block raycasts on crowded Safe Stars.
@MainActor
enum SoldierMeshFactory {
    struct SoldierMeshBundle {
        let goldBaseMesh: MeshResource
        let teamCoreMesh: MeshResource
        let whiteAccentMesh: MeshResource
        let topCapMesh: MeshResource?
    }

    private struct RawGeometry {
        var positions: [SIMD3<Float>] = []
        var normals: [SIMD3<Float>] = []
        var uvs: [SIMD2<Float>] = []
        var indices: [UInt32] = []

        mutating func addLathe(profile: [(r: Float, y: Float)], radialSegments: Int = 32, yOffset: Float = 0) {
            guard profile.count >= 2 else { return }
            let startIdx = UInt32(positions.count)
            let cols = radialSegments + 1

            for pIdx in 0..<profile.count {
                let cur = profile[pIdx]
                let prev = profile[max(0, pIdx - 1)]
                let next = profile[min(profile.count - 1, pIdx + 1)]
                let dr = next.r - prev.r
                let dy = next.y - prev.y
                let slopeNormal = simd_normalize(SIMD2<Float>(dy, -dr))
                let vCoord = Float(pIdx) / Float(max(1, profile.count - 1))

                for seg in 0...radialSegments {
                    let frac = Float(seg) / Float(radialSegments)
                    let theta = frac * (.pi * 2.0)
                    let c = cos(theta)
                    let s = sin(theta)
                    positions.append(SIMD3(cur.r * c, cur.y + yOffset, cur.r * s))
                    let n = SIMD3(slopeNormal.x * c, slopeNormal.y, slopeNormal.x * s)
                    normals.append(simd_length(n) > 1e-5 ? simd_normalize(n) : SIMD3(0, 1, 0))
                    uvs.append(SIMD2(frac, vCoord))
                }
            }

            let stride = UInt32(cols)
            for row in 0..<UInt32(profile.count - 1) {
                for seg in 0..<UInt32(radialSegments) {
                    let a = startIdx + row * stride + seg
                    let b = a + 1
                    let c = a + stride
                    let d = c + 1
                    indices.append(contentsOf: [a, b, d, a, d, c])
                }
            }
        }

        mutating func addTopCapDisc(radius: Float, y: Float, domeHeight: Float = 0.0022, segments: Int = 36) {
            let centerIdx = UInt32(positions.count)
            positions.append(SIMD3(0, y + domeHeight, 0))
            normals.append(SIMD3(0, 1, 0))
            uvs.append(SIMD2(0.5, 0.5))

            for i in 0...segments {
                let theta = (Float(i) / Float(segments)) * (.pi * 2.0)
                let c = cos(theta)
                let s = sin(theta)
                positions.append(SIMD3(radius * c, y, radius * s))
                normals.append(simd_normalize(SIMD3(0.14 * c, 1.0, 0.14 * s)))
                uvs.append(SIMD2(0.5 + 0.5 * c, 0.5 - 0.5 * s))
            }

            for i in 0..<UInt32(segments) {
                let p1 = centerIdx + 1 + i
                let p2 = p1 + 1
                indices.append(contentsOf: [centerIdx, p2, p1])
            }
        }

        mutating func addBeveledBox(center: SIMD3<Float>, halfExtents h: SIMD3<Float>, yaw: Float = 0) {
            let rot = simd_quatf(angle: yaw, axis: SIMD3(0, 1, 0))
            let faceSpecs: [(SIMD3<Float>, SIMD3<Float>, SIMD3<Float>)] = [
                (SIMD3(0, 1, 0), SIMD3(1, 0, 0), SIMD3(0, 0, -1)),
                (SIMD3(0, -1, 0), SIMD3(1, 0, 0), SIMD3(0, 0, 1)),
                (SIMD3(0, 0, 1), SIMD3(1, 0, 0), SIMD3(0, 1, 0)),
                (SIMD3(0, 0, -1), SIMD3(-1, 0, 0), SIMD3(0, 1, 0)),
                (SIMD3(1, 0, 0), SIMD3(0, 0, -1), SIMD3(0, 1, 0)),
                (SIMD3(-1, 0, 0), SIMD3(0, 0, 1), SIMD3(0, 1, 0))
            ]
            for (n, u, v) in faceSpecs {
                let base = UInt32(positions.count)
                let wn = rot.act(n)
                let corners: [(Float, Float)] = [(-1, -1), (1, -1), (1, 1), (-1, 1)]
                for (su, sv) in corners {
                    let local = (n + u * su + v * sv) * h
                    positions.append(center + rot.act(local))
                    normals.append(wn)
                    uvs.append(SIMD2((su + 1) * 0.5, (sv + 1) * 0.5))
                }
                indices.append(contentsOf: [base, base + 1, base + 2, base, base + 2, base + 3])
            }
        }

        mutating func addTorusRing(centerY: Float, majorRadius: Float, minorRadius: Float, majorSegs: Int = 32, minorSegs: Int = 12, tiltX: Float = 0, tiltZ: Float = 0) {
            let tilt = simd_quatf(angle: tiltX, axis: SIMD3(1, 0, 0)) * simd_quatf(angle: tiltZ, axis: SIMD3(0, 0, 1))
            let startIdx = UInt32(positions.count)
            for i in 0...majorSegs {
                let u = Float(i) / Float(majorSegs) * .pi * 2
                let cu = cos(u), su = sin(u)
                for j in 0...minorSegs {
                    let v = Float(j) / Float(minorSegs) * .pi * 2
                    let cv = cos(v), sv = sin(v)
                    let r = majorRadius + minorRadius * cv
                    let localPos = SIMD3<Float>(r * cu, minorRadius * sv, r * su)
                    let localNorm = SIMD3<Float>(cv * cu, sv, cv * su)
                    positions.append(SIMD3(0, centerY, 0) + tilt.act(localPos))
                    normals.append(simd_normalize(tilt.act(localNorm)))
                    uvs.append(SIMD2(Float(i) / Float(majorSegs), Float(j) / Float(minorSegs)))
                }
            }
            let stride = UInt32(minorSegs + 1)
            for i in 0..<UInt32(majorSegs) {
                for j in 0..<UInt32(minorSegs) {
                    let a = startIdx + i * stride + j
                    let b = a + 1
                    let c = a + stride
                    let d = c + 1
                    indices.append(contentsOf: [a, c, d, a, d, b])
                }
            }
        }

        mutating func addFacetedPrism(centerY: Float, radius: Float, halfHeight: Float, sides: Int = 6) {
            let apexTop = SIMD3<Float>(0, centerY + halfHeight, 0)
            let apexBottom = SIMD3<Float>(0, centerY - halfHeight, 0)
            let midRing: [SIMD3<Float>] = (0..<sides).map { i in
                let a = Float(i) / Float(sides) * .pi * 2
                return SIMD3(cos(a) * radius, centerY, sin(a) * radius)
            }
            for i in 0..<sides {
                let p0 = midRing[i]
                let p1 = midRing[(i + 1) % sides]
                addFlatTriangle(p0, p1, apexTop)
                addFlatTriangle(p1, p0, apexBottom)
            }
        }

        mutating func addFlatTriangle(_ a: SIMD3<Float>, _ b: SIMD3<Float>, _ c: SIMD3<Float>) {
            let n = simd_normalize(simd_cross(b - a, c - a))
            let base = UInt32(positions.count)
            positions.append(contentsOf: [a, b, c])
            normals.append(contentsOf: [n, n, n])
            uvs.append(contentsOf: [SIMD2(0, 0), SIMD2(1, 0), SIMD2(0.5, 1)])
            indices.append(contentsOf: [base, base + 1, base + 2])
        }

        @MainActor
        func buildMesh(name: String) -> MeshResource? {
            guard !positions.isEmpty, !indices.isEmpty else { return nil }
            var desc = MeshDescriptor(name: name)
            desc.positions = MeshBuffers.Positions(positions)
            desc.normals = MeshBuffers.Normals(normals)
            desc.textureCoordinates = MeshBuffers.TextureCoordinates(uvs)
            desc.primitives = .triangles(indices)
            return try? MeshResource.generate(from: [desc])
        }
    }

    private static var cache: [SoldierTheme: SoldierMeshBundle] = [:]
    private static var topCapTextureCache: [String: TextureResource] = [:]
    private static let collisionShape: ShapeResource = ShapeResource.generateCapsule(height: 0.095, radius: 0.036)
        .offsetBy(translation: SIMD3<Float>(0, 0.042, 0))

    static func clearCache() {
        cache.removeAll()
        topCapTextureCache.removeAll()
    }

    static func meshBundle(for theme: SoldierTheme) -> SoldierMeshBundle? {
        if let existing = cache[theme] { return existing }

        var gold = RawGeometry()
        var team = RawGeometry()
        var white = RawGeometry()
        var topCap = RawGeometry()

        // Bold 3D beveled gold medallion base (diameter 0.056m = 84% of a 0.0667m square)
        gold.addLathe(profile: [
            (0.001, 0.000), (0.0276, 0.000), (0.0288, 0.0042), (0.0282, 0.0125),
            (0.0258, 0.0168), (0.0222, 0.0180)
        ], radialSegments: 36)

        switch theme {
        case .classicPin:
            white.addTorusRing(centerY: 0.0182, majorRadius: 0.0214, minorRadius: 0.0028, majorSegs: 36)
            team.addLathe(profile: [
                (0.0202, 0.0172), (0.0186, 0.0208), (0.001, 0.0220)
            ], radialSegments: 36)
            topCap.addTopCapDisc(radius: 0.0246, y: 0.0218, domeHeight: 0.0024, segments: 36)

        case .armoredKnight:
            white.addTorusRing(centerY: 0.0178, majorRadius: 0.0215, minorRadius: 0.0024)
            team.addLathe(profile: [
                (0.020, 0.017), (0.018, 0.030), (0.014, 0.045), (0.016, 0.058), (0.010, 0.068), (0.001, 0.071)
            ], radialSegments: 28)
            gold.addBeveledBox(center: SIMD3(0, 0.054, 0.011), halfExtents: SIMD3(0.011, 0.0035, 0.005))
            for step in 0..<4 {
                let t = Float(step) / 3.0
                gold.addBeveledBox(center: SIMD3(0, 0.072 - t * 0.008, 0.006 - t * 0.018), halfExtents: SIMD3(0.0035, 0.006, 0.005))
            }

        case .royalCrownJewel:
            white.addTorusRing(centerY: 0.0178, majorRadius: 0.0215, minorRadius: 0.0024)
            team.addLathe(profile: [
                (0.020, 0.017), (0.017, 0.032), (0.021, 0.046), (0.015, 0.051), (0.001, 0.053)
            ], radialSegments: 28)
            team.addFacetedPrism(centerY: 0.062, radius: 0.011, halfHeight: 0.012, sides: 8)
            for i in 0..<6 {
                let a = Float(i) / 6.0 * .pi * 2
                gold.addBeveledBox(center: SIMD3(cos(a) * 0.019, 0.054, sin(a) * 0.019), halfExtents: SIMD3(0.0036, 0.009, 0.0036), yaw: -a)
            }

        case .goldenLion:
            white.addTorusRing(centerY: 0.0178, majorRadius: 0.0215, minorRadius: 0.0024)
            team.addLathe(profile: [
                (0.020, 0.017), (0.018, 0.035), (0.015, 0.052), (0.012, 0.064), (0.001, 0.067)
            ], radialSegments: 28)
            for i in 0..<10 {
                let a = Float(i) / 10.0 * .pi * 2
                gold.addBeveledBox(center: SIMD3(cos(a) * 0.017, 0.052, sin(a) * 0.017), halfExtents: SIMD3(0.0034, 0.010, 0.0045), yaw: -a)
            }

        case .crystalPrism:
            white.addTorusRing(centerY: 0.0178, majorRadius: 0.0215, minorRadius: 0.0022)
            team.addFacetedPrism(centerY: 0.048, radius: 0.018, halfHeight: 0.026, sides: 6)
            gold.addTorusRing(centerY: 0.048, majorRadius: 0.023, minorRadius: 0.0018, tiltX: 0.45, tiltZ: 0.25)
            gold.addTorusRing(centerY: 0.048, majorRadius: 0.021, minorRadius: 0.0017, tiltX: -0.45, tiltZ: -0.30)

        case .chessKing:
            white.addTorusRing(centerY: 0.0178, majorRadius: 0.0215, minorRadius: 0.0024)
            team.addLathe(profile: [
                (0.020, 0.017), (0.014, 0.028), (0.011, 0.044), (0.018, 0.056), (0.014, 0.064), (0.001, 0.066)
            ], radialSegments: 28)
            gold.addBeveledBox(center: SIMD3(0, 0.074, 0), halfExtents: SIMD3(0.0034, 0.010, 0.0034))
            gold.addBeveledBox(center: SIMD3(0, 0.077, 0), halfExtents: SIMD3(0.0095, 0.0032, 0.0034))
        }

        guard let goldMesh = gold.buildMesh(name: "SoldierGold_\(theme.rawValue)"),
              let teamMesh = team.buildMesh(name: "SoldierTeam_\(theme.rawValue)"),
              let whiteMesh = white.buildMesh(name: "SoldierWhite_\(theme.rawValue)") else {
            return nil
        }
        let capMesh = topCap.buildMesh(name: "SoldierCap_\(theme.rawValue)")

        let bundle = SoldierMeshBundle(
            goldBaseMesh: goldMesh,
            teamCoreMesh: teamMesh,
            whiteAccentMesh: whiteMesh,
            topCapMesh: capMesh
        )
        cache.removeAll()
        topCapTextureCache.removeAll()
        cache[theme] = bundle
        return bundle
    }

    static func makeSoldierEntity(
        theme: SoldierTheme,
        seat: Seat,
        name: String,
        interactive: Bool = false
    ) -> Entity {
        let root = Entity()
        root.name = name

        guard let bundle = meshBundle(for: theme) else { return root }

        // 1. Dynamic ground contact shadow disc (stays flat on board at y = 0.0006 while `"token_body"` hops!)
        let shadowMesh = MeshResource.generateCylinder(height: 0.0008, radius: 0.0315)
        var shadowMat = UnlitMaterial(color: UIColor.black.withAlphaComponent(0.36))
        shadowMat.blending = .transparent(opacity: .init(floatLiteral: 0.36))
        let shadowEntity = ModelEntity(mesh: shadowMesh, materials: [shadowMat])
        shadowEntity.name = "token_shadow"
        shadowEntity.position = SIMD3(0, 0.0006, 0)
        root.addChild(shadowEntity)

        // 2. Sculpted 3D token body pivot (receives hop height lift + 120ms squash-and-stretch landing settle)
        let bodyPivot = Entity()
        bodyPivot.name = "token_body"
        root.addChild(bodyPivot)

        // 24K Metallic Gold outer medallion rim
        var goldMat = PhysicallyBasedMaterial()
        goldMat.baseColor = .init(tint: UIColor(red: 0.99, green: 0.80, blue: 0.24, alpha: 1.0))
        goldMat.roughness = .init(floatLiteral: 0.18)
        goldMat.metallic = .init(floatLiteral: 0.90)
        goldMat.clearcoat = .init(floatLiteral: 0.75)
        bodyPivot.addChild(ModelEntity(mesh: bundle.goldBaseMesh, materials: [goldMat]))

        // Crisp porcelain white inner ring
        var whiteMat = PhysicallyBasedMaterial()
        whiteMat.baseColor = .init(tint: .white)
        whiteMat.roughness = .init(floatLiteral: 0.14)
        whiteMat.clearcoat = .init(floatLiteral: 0.85)
        bodyPivot.addChild(ModelEntity(mesh: bundle.whiteAccentMesh, materials: [whiteMat]))

        // Vibrant jewel team core (`clearcoat = 0.90`, `roughness = 0.14`)
        var teamMat = PhysicallyBasedMaterial()
        teamMat.baseColor = .init(tint: RoyalTokens.uiColor(for: seat))
        teamMat.roughness = .init(floatLiteral: 0.14)
        teamMat.metallic = .init(floatLiteral: 0.08)
        teamMat.clearcoat = .init(floatLiteral: 0.90)
        teamMat.clearcoatRoughness = .init(floatLiteral: 0.06)
        bodyPivot.addChild(ModelEntity(mesh: bundle.teamCoreMesh, materials: [teamMat]))

        // 512x512 High-DPI Dome-Shaded Crown Emblem Top Cap with PBR clearcoat sheen
        if let capMesh = bundle.topCapMesh {
            var capMat = PhysicallyBasedMaterial()
            if let tex = crownMedallionTexture(for: seat) {
                capMat.baseColor = .init(tint: .white, texture: .init(tex))
            } else {
                capMat.baseColor = .init(tint: RoyalTokens.uiColor(for: seat))
            }
            capMat.roughness = .init(floatLiteral: 0.14)
            capMat.metallic = .init(floatLiteral: 0.06)
            capMat.clearcoat = .init(floatLiteral: 0.90)
            capMat.clearcoatRoughness = .init(floatLiteral: 0.05)
            bodyPivot.addChild(ModelEntity(mesh: capMesh, materials: [capMat]))
        }

        setCollisionEnabled(interactive, on: root)
        return root
    }

    /// Enables or disables 3D `CollisionComponent` & `InputTargetComponent` dynamically so ONLY movable pawns intercept raycasts.
    static func setCollisionEnabled(_ enabled: Bool, on entity: Entity) {
        if enabled {
            if !entity.components.has(CollisionComponent.self) {
                entity.components.set(CollisionComponent(shapes: [collisionShape]))
            }
            if !entity.components.has(InputTargetComponent.self) {
                entity.components.set(InputTargetComponent(allowedInputTypes: .all))
            }
        } else {
            entity.components.remove(CollisionComponent.self)
            entity.components.remove(InputTargetComponent.self)
        }
    }

    /// High-DPI `512x512` radial dome-shaded Crown medallion texture (Gold bezel -> White ring -> Enamel Dome -> Crown).
    private static func crownMedallionTexture(for seat: Seat) -> TextureResource? {
        let key = "crown_cap_512_\(seat.rawValue)"
        if let cached = topCapTextureCache[key] { return cached }

        let dim: CGFloat = 512
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1.0
        format.opaque = true

        let img = UIGraphicsImageRenderer(size: CGSize(width: dim, height: dim), format: format).image { ctx in
            let cg = ctx.cgContext
            let full = CGRect(x: 0, y: 0, width: dim, height: dim)
            let colorSpace = CGColorSpaceCreateDeviceRGB()

            // 1. Metallic gold outer bezel gradient
            if let goldGrad = CGGradient(
                colorsSpace: colorSpace,
                colors: [
                    UIColor(red: 1.0, green: 0.91, blue: 0.48, alpha: 1.0).cgColor,
                    UIColor(red: 0.80, green: 0.56, blue: 0.12, alpha: 1.0).cgColor
                ] as CFArray,
                locations: [0.0, 1.0]
            ) {
                cg.drawLinearGradient(goldGrad, start: .zero, end: CGPoint(x: dim, y: dim), options: [.drawsAfterEndLocation])
            } else {
                UIColor(red: 0.96, green: 0.76, blue: 0.20, alpha: 1.0).setFill()
                cg.fill(full)
            }

            // 2. Crisp porcelain white ring with subtle inner shadow
            let whiteRect = full.insetBy(dx: 30, dy: 30)
            UIColor.white.setFill()
            cg.fillEllipse(in: whiteRect)
            UIColor.black.withAlphaComponent(0.14).setStroke()
            cg.setLineWidth(4.0)
            cg.strokeEllipse(in: whiteRect)

            // 3. Radial dome-shaded enamel jewel core
            let colorRect = full.insetBy(dx: 80, dy: 80)
            cg.saveGState()
            cg.addEllipse(in: colorRect)
            cg.clip()

            let baseCol = RoyalTokens.uiColor(for: seat)
            baseCol.setFill()
            cg.fill(colorRect)

            if let domeGrad = CGGradient(
                colorsSpace: colorSpace,
                colors: [
                    UIColor.white.withAlphaComponent(0.32).cgColor,
                    UIColor.white.withAlphaComponent(0.0).cgColor,
                    UIColor.black.withAlphaComponent(0.28).cgColor
                ] as CFArray,
                locations: [0.0, 0.58, 1.0]
            ) {
                cg.drawRadialGradient(
                    domeGrad,
                    startCenter: CGPoint(x: dim * 0.42, y: dim * 0.36),
                    startRadius: 8,
                    endCenter: CGPoint(x: dim * 0.5, y: dim * 0.5),
                    endRadius: colorRect.width * 0.54,
                    options: [.drawsAfterEndLocation]
                )
            }

            // Upper specular glass crescent
            UIColor.white.withAlphaComponent(0.24).setFill()
            cg.fillEllipse(in: CGRect(x: 136, y: 98, width: 240, height: 102))
            cg.restoreGState()

            UIColor.black.withAlphaComponent(0.18).setStroke()
            cg.setLineWidth(4.5)
            cg.strokeEllipse(in: colorRect)

            // 4. Crisp 3-peak Ludo Star Royal Crown with subtle embossed drop shadow
            let crown = UIBezierPath()
            let cx = dim * 0.5
            let cy = dim * 0.525
            crown.move(to: CGPoint(x: cx - 74, y: cy + 44))
            crown.addLine(to: CGPoint(x: cx - 90, y: cy - 36))
            crown.addLine(to: CGPoint(x: cx - 36, y: cy + 4))
            crown.addLine(to: CGPoint(x: cx, y: cy - 54))
            crown.addLine(to: CGPoint(x: cx + 36, y: cy + 4))
            crown.addLine(to: CGPoint(x: cx + 90, y: cy - 36))
            crown.addLine(to: CGPoint(x: cx + 74, y: cy + 44))
            crown.close()

            cg.saveGState()
            cg.translateBy(x: 0, y: 5)
            UIColor.black.withAlphaComponent(0.28).setFill()
            crown.fill()
            cg.restoreGState()

            UIColor.white.setFill()
            crown.fill()

            // Crown base jewel band
            let band = UIBezierPath(roundedRect: CGRect(x: cx - 70, y: cy + 48, width: 140, height: 14), cornerRadius: 7)
            UIColor.white.setFill()
            band.fill()
        }

        guard let cgImg = img.cgImage,
              let tex = try? TextureResource(image: cgImg, options: .init(semantic: .color)) else {
            return nil
        }
        topCapTextureCache[key] = tex
        return tex
    }

    /// Primary bright white segmented selection halo for pawns movable by `selectedRollIndex`.
    static func makeSelectionHaloMaterial() -> UnlitMaterial {
        makeHaloMaterial(
            ringColor: .white,
            glowAlpha: 0.42,
            lineWidth: 14,
            segments: 8,
            opacity: 0.96
        )
    }

    /// Subtle secondary gold ring for pawns movable by another queued die in `pendingRolls` (e.g. Base pawn when `[4]` is selected in `[6, 4]`).
    static func makeSecondaryHaloMaterial() -> UnlitMaterial {
        makeHaloMaterial(
            ringColor: UIColor(red: 1.0, green: 0.86, blue: 0.36, alpha: 1.0),
            glowAlpha: 0.22,
            lineWidth: 9,
            segments: 12,
            opacity: 0.76
        )
    }

    private static func makeHaloMaterial(
        ringColor: UIColor,
        glowAlpha: CGFloat,
        lineWidth: CGFloat,
        segments: Int,
        opacity: Float
    ) -> UnlitMaterial {
        let dim: CGFloat = 256
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1.0
        format.opaque = false

        let img = UIGraphicsImageRenderer(size: CGSize(width: dim, height: dim), format: format).image { ctx in
            let cg = ctx.cgContext
            let center = CGPoint(x: dim * 0.5, y: dim * 0.5)

            ringColor.withAlphaComponent(glowAlpha).setStroke()
            cg.setLineWidth(22)
            cg.strokeEllipse(in: CGRect(x: 22, y: 22, width: dim - 44, height: dim - 44))

            ringColor.setStroke()
            cg.setLineWidth(lineWidth)
            cg.setLineCap(.round)
            let radius = (dim - 44) * 0.5
            for i in 0..<segments {
                let startA = (CGFloat(i) / CGFloat(segments)) * (.pi * 2.0) + 0.08
                let endA = ((CGFloat(i) + 0.66) / CGFloat(segments)) * (.pi * 2.0)
                cg.addArc(center: center, radius: radius, startAngle: startA, endAngle: endA, clockwise: false)
                cg.strokePath()
            }
        }

        var mat = UnlitMaterial()
        if let cgImg = img.cgImage,
           let tex = try? TextureResource(image: cgImg, options: .init(semantic: .color)) {
            mat.color = .init(tint: .white, texture: .init(tex))
        } else {
            mat.color = .init(tint: ringColor)
        }
        mat.blending = .transparent(opacity: .init(floatLiteral: opacity))
        return mat
    }
}
