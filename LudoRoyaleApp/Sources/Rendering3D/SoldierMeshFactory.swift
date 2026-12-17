import Foundation
import UIKit
import CoreGraphics
import RealityKit
import simd
import LudoCore

/// Builds all 6 3D soldier silhouettes on-device via `MeshDescriptor`.
/// - `classicPin` (default) renders the authentic **Ludo Star 3D Gold-Rimmed Royal Crown Medallion Puck**
///   (`IMG_1406`, `IMG_1409`–`IMG_1412`): thick 3D beveled metallic gold outer casing + crisp white ring +
///   vibrant colored glossy dome + crisp white Crown emblem on top (`diameter ~84%` of a board square!).
/// - The other 5 Vault Soldier themes mount bold, top-readable 3D sculpted crests atop the royal gold medallion base.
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

        mutating func addLathe(profile: [(r: Float, y: Float)], radialSegments: Int = 28, yOffset: Float = 0) {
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

        mutating func addTopCapDisc(radius: Float, y: Float, segments: Int = 32) {
            let centerIdx = UInt32(positions.count)
            positions.append(SIMD3(0, y, 0))
            normals.append(SIMD3(0, 1, 0))
            uvs.append(SIMD2(0.5, 0.5))

            for i in 0...segments {
                let theta = (Float(i) / Float(segments)) * (.pi * 2.0)
                let c = cos(theta)
                let s = sin(theta)
                positions.append(SIMD3(radius * c, y, radius * s))
                normals.append(SIMD3(0, 1, 0))
                // Map (-Z = top of board -> v=1, +Z = bottom of board -> v=0)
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

        mutating func addTorusRing(centerY: Float, majorRadius: Float, minorRadius: Float, majorSegs: Int = 28, minorSegs: Int = 10, tiltX: Float = 0, tiltZ: Float = 0) {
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

        // Every Ludo Star token starts with a bold 3D beveled gold medallion base (diameter 0.056m = 84% of a 0.0667m square!)
        gold.addLathe(profile: [
            (0.001, 0.000), (0.0275, 0.000), (0.0285, 0.004), (0.0280, 0.012),
            (0.0255, 0.0165), (0.0220, 0.0175)
        ], radialSegments: 32)

        switch theme {
        case .classicPin:
            // Authentic Ludo Star 3D Royal Crown Puck (IMG_1409–IMG_1412):
            // Gold beveled outer casing + crisp white ring + vibrant glossy enamel disc + crisp white crown cap!
            white.addTorusRing(centerY: 0.0178, majorRadius: 0.0212, minorRadius: 0.0028)
            team.addLathe(profile: [
                (0.020, 0.0170), (0.0185, 0.0205), (0.001, 0.0215)
            ], radialSegments: 32)
            topCap.addTopCapDisc(radius: 0.0245, y: 0.0218, segments: 32)

        case .armoredKnight:
            white.addTorusRing(centerY: 0.0175, majorRadius: 0.0215, minorRadius: 0.0024)
            team.addLathe(profile: [
                (0.020, 0.017), (0.018, 0.030), (0.014, 0.045), (0.016, 0.058), (0.010, 0.068), (0.001, 0.071)
            ], radialSegments: 26)
            gold.addBeveledBox(center: SIMD3(0, 0.054, 0.011), halfExtents: SIMD3(0.011, 0.0035, 0.005))
            for step in 0..<4 {
                let t = Float(step) / 3.0
                gold.addBeveledBox(center: SIMD3(0, 0.072 - t * 0.008, 0.006 - t * 0.018), halfExtents: SIMD3(0.0035, 0.006, 0.005))
            }

        case .royalCrownJewel:
            white.addTorusRing(centerY: 0.0175, majorRadius: 0.0215, minorRadius: 0.0024)
            team.addLathe(profile: [
                (0.020, 0.017), (0.017, 0.032), (0.021, 0.046), (0.015, 0.051), (0.001, 0.053)
            ], radialSegments: 26)
            team.addFacetedPrism(centerY: 0.062, radius: 0.011, halfHeight: 0.012, sides: 8)
            for i in 0..<6 {
                let a = Float(i) / 6.0 * .pi * 2
                gold.addBeveledBox(center: SIMD3(cos(a) * 0.019, 0.054, sin(a) * 0.019), halfExtents: SIMD3(0.0036, 0.009, 0.0036), yaw: -a)
            }

        case .goldenLion:
            white.addTorusRing(centerY: 0.0175, majorRadius: 0.0215, minorRadius: 0.0024)
            team.addLathe(profile: [
                (0.020, 0.017), (0.018, 0.035), (0.015, 0.052), (0.012, 0.064), (0.001, 0.067)
            ], radialSegments: 24)
            for i in 0..<10 {
                let a = Float(i) / 10.0 * .pi * 2
                gold.addBeveledBox(center: SIMD3(cos(a) * 0.017, 0.052, sin(a) * 0.017), halfExtents: SIMD3(0.0034, 0.010, 0.0045), yaw: -a)
            }

        case .crystalPrism:
            white.addTorusRing(centerY: 0.0175, majorRadius: 0.0215, minorRadius: 0.0022)
            team.addFacetedPrism(centerY: 0.048, radius: 0.018, halfHeight: 0.026, sides: 6)
            gold.addTorusRing(centerY: 0.048, majorRadius: 0.023, minorRadius: 0.0018, tiltX: 0.45, tiltZ: 0.25)
            gold.addTorusRing(centerY: 0.048, majorRadius: 0.021, minorRadius: 0.0017, tiltX: -0.45, tiltZ: -0.30)

        case .chessKing:
            white.addTorusRing(centerY: 0.0175, majorRadius: 0.0215, minorRadius: 0.0024)
            team.addLathe(profile: [
                (0.020, 0.017), (0.014, 0.028), (0.011, 0.044), (0.018, 0.056), (0.014, 0.064), (0.001, 0.066)
            ], radialSegments: 26)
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

    /// Creates an interactive RealityKit 3D soldier entity with `InputTargetComponent` + `CollisionComponent`.
    static func makeSoldierEntity(
        theme: SoldierTheme,
        seat: Seat,
        name: String,
        interactive: Bool = true
    ) -> Entity {
        let root = Entity()
        root.name = name

        guard let bundle = meshBundle(for: theme) else { return root }

        // Subtle dark ground contact drop-shadow disc so every token pops off white and colored squares
        let shadowMesh = MeshResource.generateCylinder(height: 0.001, radius: 0.0305)
        var shadowMat = UnlitMaterial(color: UIColor.black.withAlphaComponent(0.32))
        shadowMat.blending = .transparent(opacity: .init(floatLiteral: 0.32))
        let shadowEntity = ModelEntity(mesh: shadowMesh, materials: [shadowMat])
        shadowEntity.position = SIMD3(0, 0.0006, 0)
        root.addChild(shadowEntity)

        // 24K Metallic Gold outer medallion rim
        var goldMat = PhysicallyBasedMaterial()
        goldMat.baseColor = .init(tint: UIColor(red: 0.98, green: 0.78, blue: 0.22, alpha: 1.0))
        goldMat.roughness = .init(floatLiteral: 0.22)
        goldMat.metallic = .init(floatLiteral: 0.88)
        root.addChild(ModelEntity(mesh: bundle.goldBaseMesh, materials: [goldMat]))

        // Crisp porcelain white inner ring
        let whiteMat = UnlitMaterial(color: .white)
        root.addChild(ModelEntity(mesh: bundle.whiteAccentMesh, materials: [whiteMat]))

        // Vibrant jewel team core
        var teamMat = PhysicallyBasedMaterial()
        teamMat.baseColor = .init(tint: RoyalTokens.uiColor(for: seat))
        teamMat.roughness = .init(floatLiteral: 0.16)
        teamMat.metallic = .init(floatLiteral: 0.08)
        teamMat.clearcoat = .init(floatLiteral: 0.90)
        root.addChild(ModelEntity(mesh: bundle.teamCoreMesh, materials: [teamMat]))

        // High-DPI Ludo Star Crown Emblem Top Cap (for Classic Ludo Star token — exact match to IMG_1409!)
        if let capMesh = bundle.topCapMesh {
            var capMat = UnlitMaterial()
            if let tex = crownMedallionTexture(for: seat) {
                capMat.color = .init(tint: .white, texture: .init(tex))
            } else {
                capMat.color = .init(tint: RoyalTokens.uiColor(for: seat))
            }
            let capEntity = ModelEntity(mesh: capMesh, materials: [capMat])
            root.addChild(capEntity)
        }

        if interactive {
            let shape = ShapeResource.generateCylinder(height: 0.09, radius: 0.036)
                .offsetBy(translation: SIMD3<Float>(0, 0.042, 0))
            root.components.set(CollisionComponent(shapes: [shape]))
            root.components.set(InputTargetComponent(allowedInputTypes: .all))
        }
        return root
    }

    /// Generates a razor-sharp 256x256 top-cap medallion texture (Gold bezel -> White ring -> Seat color -> White Crown)
    /// so the default Ludo Star puck looks 100% crisp and authentic from top-down (`IMG_1409`–`IMG_1412`).
    private static func crownMedallionTexture(for seat: Seat) -> TextureResource? {
        let key = "crown_cap_\(seat.rawValue)"
        if let cached = topCapTextureCache[key] { return cached }

        let dim: CGFloat = 256
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1.0
        format.opaque = true

        let img = UIGraphicsImageRenderer(size: CGSize(width: dim, height: dim), format: format).image { ctx in
            let cg = ctx.cgContext
            let full = CGRect(x: 0, y: 0, width: dim, height: dim)

            // Outer gold fill
            UIColor(red: 0.96, green: 0.76, blue: 0.20, alpha: 1.0).setFill()
            cg.fill(full)

            // Crisp white ring
            let whiteRect = full.insetBy(dx: 16, dy: 16)
            UIColor.white.setFill()
            cg.fillEllipse(in: whiteRect)

            // Vibrant colored enamel center
            let colorRect = full.insetBy(dx: 42, dy: 42)
            RoyalTokens.uiColor(for: seat).setFill()
            cg.fillEllipse(in: colorRect)

            // Subtle upper glossy highlight crescent
            UIColor.white.withAlphaComponent(0.18).setFill()
            cg.fillEllipse(in: CGRect(x: 68, y: 50, width: 120, height: 54))

            // Crisp white 3-peak Ludo Star Crown centered inside the colored disc
            let crown = UIBezierPath()
            let cx = dim * 0.5
            let cy = dim * 0.52
            crown.move(to: CGPoint(x: cx - 36, y: cy + 22))
            crown.addLine(to: CGPoint(x: cx - 44, y: cy - 18))
            crown.addLine(to: CGPoint(x: cx - 18, y: cy + 2))
            crown.addLine(to: CGPoint(x: cx, y: cy - 26))
            crown.addLine(to: CGPoint(x: cx + 18, y: cy + 2))
            crown.addLine(to: CGPoint(x: cx + 44, y: cy - 18))
            crown.addLine(to: CGPoint(x: cx + 36, y: cy + 22))
            crown.close()

            UIColor.white.setFill()
            crown.fill()
        }

        guard let cgImg = img.cgImage,
              let tex = try? TextureResource(image: cgImg, options: .init(semantic: .color)) else {
            return nil
        }
        topCapTextureCache[key] = tex
        return tex
    }

    /// Generates Ludo Star's bright glowing white segmented selection halo texture (`IMG_1411.png`).
    static func makeSelectionHaloMaterial() -> UnlitMaterial {
        let dim: CGFloat = 256
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1.0
        format.opaque = false

        let img = UIGraphicsImageRenderer(size: CGSize(width: dim, height: dim), format: format).image { ctx in
            let cg = ctx.cgContext
            let center = CGPoint(x: dim * 0.5, y: dim * 0.5)

            // Soft white outer glow ring
            UIColor.white.withAlphaComponent(0.38).setStroke()
            cg.setLineWidth(24)
            cg.strokeEllipse(in: CGRect(x: 22, y: 22, width: dim - 44, height: dim - 44))

            // 8 bright crisp white segmented arcs matching IMG_1411
            UIColor.white.setStroke()
            cg.setLineWidth(13)
            cg.setLineCap(.round)
            let radius = (dim - 44) * 0.5
            let segments = 8
            for i in 0..<segments {
                let startA = (CGFloat(i) / CGFloat(segments)) * (.pi * 2.0) + 0.08
                let endA = ((CGFloat(i) + 0.68) / CGFloat(segments)) * (.pi * 2.0)
                cg.addArc(center: center, radius: radius, startAngle: startA, endAngle: endA, clockwise: false)
                cg.strokePath()
            }
        }

        var mat = UnlitMaterial()
        if let cgImg = img.cgImage,
           let tex = try? TextureResource(image: cgImg, options: .init(semantic: .color)) {
            mat.color = .init(tint: .white, texture: .init(tex))
        } else {
            mat.color = .init(tint: .white)
        }
        mat.blending = .transparent(opacity: .init(floatLiteral: 0.96))
        return mat
    }
}
