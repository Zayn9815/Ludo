import Foundation
import UIKit
import RealityKit
import simd
import LudoCore

/// Builds all 6 sculpted 3D soldier silhouettes purely on-device using `MeshDescriptor`
/// (smooth lathe-revolved profiles + beveled crests, crowns, shields, crystals, and crosses)
/// with dual material slots: Slot 0 = jewel team enamel/crystal, Slot 1 = burnished metallic gold/silver trim.
@MainActor
enum SoldierMeshFactory {
    struct SoldierMeshBundle {
        let primaryMesh: MeshResource
        let trimMesh: MeshResource
    }

    private struct RawGeometry {
        var positions: [SIMD3<Float>] = []
        var normals: [SIMD3<Float>] = []
        var indices: [UInt32] = []

        mutating func addLathe(profile: [(r: Float, y: Float)], radialSegments: Int = 24, yOffset: Float = 0) {
            guard profile.count >= 2 else { return }
            let startIdx = UInt32(positions.count)
            let cols = radialSegments + 1

            for pIdx in 0..<profile.count {
                let cur = profile[pIdx]
                let prev = profile[max(0, pIdx - 1)]
                let next = profile[min(profile.count - 1, pIdx + 1)]
                let dr = next.r - prev.r
                let dy = next.y - prev.y
                // Outward profile normal in (r, y) plane is (dy, -dr)
                let slopeNormal = simd_normalize(SIMD2<Float>(dy, -dr))

                for seg in 0...radialSegments {
                    let theta = (Float(seg) / Float(radialSegments)) * (.pi * 2.0)
                    let c = cos(theta)
                    let s = sin(theta)
                    positions.append(SIMD3(cur.r * c, cur.y + yOffset, cur.r * s))
                    let n = SIMD3(slopeNormal.x * c, slopeNormal.y, slopeNormal.x * s)
                    normals.append(simd_length(n) > 1e-5 ? simd_normalize(n) : SIMD3(0, 1, 0))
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
                }
                indices.append(contentsOf: [base, base + 1, base + 2, base, base + 2, base + 3])
            }
        }

        mutating func addTorusRing(centerY: Float, majorRadius: Float, minorRadius: Float, majorSegs: Int = 24, minorSegs: Int = 10, tiltX: Float = 0, tiltZ: Float = 0) {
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
            let midY = centerY
            let midRing: [SIMD3<Float>] = (0..<sides).map { i in
                let a = Float(i) / Float(sides) * .pi * 2
                return SIMD3(cos(a) * radius, midY, sin(a) * radius)
            }
            for i in 0..<sides {
                let p0 = midRing[i]
                let p1 = midRing[(i + 1) % sides]
                // Upper facet (outward winding)
                addFlatTriangle(p0, p1, apexTop)
                // Lower facet
                addFlatTriangle(p1, p0, apexBottom)
            }
        }

        mutating func addFlatTriangle(_ a: SIMD3<Float>, _ b: SIMD3<Float>, _ c: SIMD3<Float>) {
            let n = simd_normalize(simd_cross(b - a, c - a))
            let base = UInt32(positions.count)
            positions.append(contentsOf: [a, b, c])
            normals.append(contentsOf: [n, n, n])
            indices.append(contentsOf: [base, base + 1, base + 2])
        }

        @MainActor
        func buildMesh(name: String) -> MeshResource? {
            guard !positions.isEmpty, !indices.isEmpty else { return nil }
            var desc = MeshDescriptor(name: name)
            desc.positions = MeshBuffers.Positions(positions)
            desc.normals = MeshBuffers.Normals(normals)
            desc.primitives = .triangles(indices)
            return try? MeshResource.generate(from: [desc])
        }
    }

    private static var cache: [SoldierTheme: SoldierMeshBundle] = [:]

    static func clearCache() {
        cache.removeAll()
    }

    static func meshBundle(for theme: SoldierTheme) -> SoldierMeshBundle? {
        if let existing = cache[theme] { return existing }

        var primary = RawGeometry()
        var trim = RawGeometry()

        switch theme {
        case .classicPin:
            // Smooth lathe-revolved luxury Ludo pin with stepped base, swept waist, and glossy finial head
            primary.addLathe(profile: [
                (0.001, 0.000), (0.025, 0.000), (0.026, 0.005), (0.022, 0.011),
                (0.018, 0.015), (0.014, 0.026), (0.010, 0.044), (0.009, 0.054),
                (0.013, 0.058), (0.016, 0.065), (0.016, 0.072), (0.013, 0.079),
                (0.007, 0.083), (0.001, 0.084)
            ], radialSegments: 26)
            trim.addTorusRing(centerY: 0.008, majorRadius: 0.0245, minorRadius: 0.0024)
            trim.addTorusRing(centerY: 0.055, majorRadius: 0.0118, minorRadius: 0.0022)

        case .armoredKnight:
            // Stepped heraldic plinth + armored torso + swept medieval visored helm + curved dorsal plume crest
            primary.addLathe(profile: [
                (0.001, 0.000), (0.025, 0.000), (0.025, 0.008), (0.020, 0.014),
                (0.019, 0.032), (0.015, 0.044), (0.013, 0.052), (0.016, 0.062),
                (0.015, 0.074), (0.010, 0.082), (0.001, 0.085)
            ], radialSegments: 22)
            // Gold plinth rim, armored pauldrons, visor slit band & arched dorsal plume crest
            trim.addTorusRing(centerY: 0.008, majorRadius: 0.024, minorRadius: 0.0024)
            trim.addBeveledBox(center: SIMD3(0, 0.043, 0), halfExtents: SIMD3(0.020, 0.0045, 0.012))
            trim.addBeveledBox(center: SIMD3(0, 0.064, 0.012), halfExtents: SIMD3(0.011, 0.0032, 0.005))
            // Dorsal crest plume arch along Z
            for step in 0..<5 {
                let t = Float(step) / 4.0
                let z = 0.008 - t * 0.024
                let y = 0.086 + sin(t * .pi) * 0.009 - t * 0.014
                trim.addBeveledBox(center: SIMD3(0, y, z), halfExtents: SIMD3(0.0032, 0.0065, 0.0055))
            }

        case .royalCrownJewel:
            // Ornate pedestal + 6-point flared royal gold crown circlet + central faceted gemstone finial
            primary.addLathe(profile: [
                (0.001, 0.000), (0.026, 0.000), (0.025, 0.009), (0.018, 0.016),
                (0.015, 0.034), (0.019, 0.048), (0.021, 0.057), (0.016, 0.062),
                (0.001, 0.064)
            ], radialSegments: 24)
            // Central faceted jewel sitting atop the velvet cushion
            primary.addFacetedPrism(centerY: 0.076, radius: 0.010, halfHeight: 0.013, sides: 8)
            // Golden circlet band + 6 beveled royal crown spires
            trim.addTorusRing(centerY: 0.010, majorRadius: 0.024, minorRadius: 0.0024)
            trim.addTorusRing(centerY: 0.052, majorRadius: 0.020, minorRadius: 0.0028)
            for i in 0..<6 {
                let angle = Float(i) / 6.0 * .pi * 2
                let cx = cos(angle) * 0.0185
                let cz = sin(angle) * 0.0185
                trim.addBeveledBox(center: SIMD3(cx, 0.064, cz), halfExtents: SIMD3(0.0036, 0.0095, 0.0036), yaw: -angle)
            }

        case .goldenLion:
            // Fluted shield pedestal + noble lion torso + multi-ray radial heraldic mane + royal brow crown
            primary.addLathe(profile: [
                (0.001, 0.000), (0.026, 0.000), (0.025, 0.008), (0.021, 0.016),
                (0.018, 0.038), (0.015, 0.054), (0.014, 0.068), (0.011, 0.078),
                (0.001, 0.082)
            ], radialSegments: 22)
            // Radial sculpted golden mane rays + heraldic front shield
            trim.addTorusRing(centerY: 0.008, majorRadius: 0.0245, minorRadius: 0.0024)
            trim.addBeveledBox(center: SIMD3(0, 0.032, 0.015), halfExtents: SIMD3(0.011, 0.014, 0.004))
            for i in 0..<10 {
                let angle = Float(i) / 10.0 * .pi * 2
                let mx = cos(angle) * 0.0165
                let mz = sin(angle) * 0.0165
                trim.addBeveledBox(center: SIMD3(mx, 0.063, mz), halfExtents: SIMD3(0.0032, 0.011, 0.0045), yaw: -angle)
            }
            trim.addTorusRing(centerY: 0.080, majorRadius: 0.0095, minorRadius: 0.0022)

        case .crystalPrism:
            // Stepped metallic socket base + floating faceted hexagonal crystal prism + twin tilted orbital rings
            primary.addFacetedPrism(centerY: 0.056, radius: 0.0165, halfHeight: 0.032, sides: 6)
            trim.addLathe(profile: [
                (0.001, 0.000), (0.024, 0.000), (0.024, 0.006), (0.019, 0.012),
                (0.012, 0.016), (0.001, 0.017)
            ], radialSegments: 24)
            trim.addTorusRing(centerY: 0.056, majorRadius: 0.022, minorRadius: 0.0017, tiltX: 0.45, tiltZ: 0.25)
            trim.addTorusRing(centerY: 0.056, majorRadius: 0.020, minorRadius: 0.0016, tiltX: -0.45, tiltZ: -0.30)

        case .chessKing:
            // Authentic Staunton turned Chess King profile + beveled 3D Maltese cross finial
            primary.addLathe(profile: [
                (0.001, 0.000), (0.026, 0.000), (0.026, 0.006), (0.023, 0.011),
                (0.017, 0.016), (0.019, 0.021), (0.014, 0.027), (0.011, 0.044),
                (0.010, 0.056), (0.016, 0.062), (0.018, 0.071), (0.014, 0.076),
                (0.001, 0.077)
            ], radialSegments: 26)
            // Gold collar rings + beveled 3D royal cross finial
            trim.addTorusRing(centerY: 0.008, majorRadius: 0.0245, minorRadius: 0.0022)
            trim.addTorusRing(centerY: 0.059, majorRadius: 0.0155, minorRadius: 0.0023)
            trim.addBeveledBox(center: SIMD3(0, 0.086, 0), halfExtents: SIMD3(0.0032, 0.0105, 0.0032))
            trim.addBeveledBox(center: SIMD3(0, 0.089, 0), halfExtents: SIMD3(0.0092, 0.0030, 0.0032))
        }

        guard let primaryMesh = primary.buildMesh(name: "SoldierPrimary_\(theme.rawValue)"),
              let trimMesh = trim.buildMesh(name: "SoldierTrim_\(theme.rawValue)") else {
            return nil
        }

        let bundle = SoldierMeshBundle(primaryMesh: primaryMesh, trimMesh: trimMesh)
        // Only keep the currently active soldier mesh cached (free previous when switching themes)
        cache.removeAll()
        cache[theme] = bundle
        return bundle
    }

    /// Creates an interactive RealityKit 3D entity for a sculpted soldier with BOTH
    /// `InputTargetComponent` and `CollisionComponent` attached so `SpatialTapGesture` works reliably.
    static func makeSoldierEntity(
        theme: SoldierTheme,
        seat: Seat,
        name: String,
        interactive: Bool = true
    ) -> Entity {
        let root = Entity()
        root.name = name

        guard let bundle = meshBundle(for: theme) else { return root }

        var primaryMat = PhysicallyBasedMaterial()
        primaryMat.baseColor = .init(tint: RoyalTokens.uiColor(for: seat))
        if theme == .crystalPrism {
            primaryMat.roughness = .init(floatLiteral: 0.06)
            primaryMat.metallic = .init(floatLiteral: 0.18)
            primaryMat.clearcoat = .init(floatLiteral: 1.0)
        } else {
            primaryMat.roughness = .init(floatLiteral: 0.14)
            primaryMat.metallic = .init(floatLiteral: 0.12)
            primaryMat.clearcoat = .init(floatLiteral: 0.90)
            primaryMat.clearcoatRoughness = .init(floatLiteral: 0.08)
        }

        var trimMat = PhysicallyBasedMaterial()
        trimMat.baseColor = .init(tint: UIColor(red: 0.94, green: 0.78, blue: 0.34, alpha: 1.0))
        trimMat.roughness = .init(floatLiteral: 0.20)
        trimMat.metallic = .init(floatLiteral: 0.92)

        let primaryEntity = ModelEntity(mesh: bundle.primaryMesh, materials: [primaryMat])
        primaryEntity.name = "\(name)_primary"
        let trimEntity = ModelEntity(mesh: bundle.trimMesh, materials: [trimMat])
        trimEntity.name = "\(name)_trim"

        root.addChild(primaryEntity)
        root.addChild(trimEntity)

        if interactive {
            // Generous capsule collider centered over the pawn body (y = 0...0.09m) + InputTargetComponent
            let shape = ShapeResource.generateCapsule(height: 0.095, radius: 0.036)
                .offsetBy(translation: SIMD3<Float>(0, 0.045, 0))
            root.components.set(CollisionComponent(shapes: [shape]))
            root.components.set(InputTargetComponent(allowedInputTypes: .all))
        }
        return root
    }
}
