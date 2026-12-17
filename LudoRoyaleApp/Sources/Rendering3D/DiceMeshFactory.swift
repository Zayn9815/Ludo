import Foundation
import RealityKit
import simd

/// Builds a smooth, rounded-bevel physical 3D die mesh purely on-device via `MeshDescriptor`.
/// Western counter-clockwise face chirality (opposite faces sum to 7):
/// `+Y = 1`, `+Z = 2`, `+X = 3`, `-X = 4`, `-Z = 5`, `-Y = 6`.
enum DiceMeshFactory {
    /// Generates a watertight beveled cube mesh (`halfExtent = size / 2`) with smooth edge normals
    /// and exact per-face UV coordinates mapped onto the 3x2 atlas built by `DiceTextureAtlasBuilder`.
    @MainActor
    static func makeBeveledDieMesh(size: Float = 0.16, cornerRadius: Float = 0.026, subdivisions: Int = 10) -> MeshResource? {
        let half = size * 0.5
        let r = min(cornerRadius, half * 0.45)
        let inner = half - r

        var positions: [SIMD3<Float>] = []
        var normals: [SIMD3<Float>] = []
        var uvs: [SIMD2<Float>] = []
        var indices: [UInt32] = []

        // 6 faces: (faceNumber, normalAxis, tangentU, tangentV, atlasCol, atlasRowTopDown)
        // Tangent U points right on the face; tangent V points UP on the face (matching CGImage top->bottom flip).
        let faceDefs: [(SIMD3<Float>, SIMD3<Float>, SIMD3<Float>, Int, Int)] = [
            // Face 1 (+Y): col 0, top row (row 0)
            (SIMD3(0, 1, 0), SIMD3(1, 0, 0), SIMD3(0, 0, -1), 0, 0),
            // Face 2 (+Z): col 1, top row
            (SIMD3(0, 0, 1), SIMD3(1, 0, 0), SIMD3(0, 1, 0), 1, 0),
            // Face 3 (+X): col 2, top row
            (SIMD3(1, 0, 0), SIMD3(0, 0, -1), SIMD3(0, 1, 0), 2, 0),
            // Face 4 (-X): col 0, bottom row (row 1)
            (SIMD3(-1, 0, 0), SIMD3(0, 0, 1), SIMD3(0, 1, 0), 0, 1),
            // Face 5 (-Z): col 1, bottom row
            (SIMD3(0, 0, -1), SIMD3(-1, 0, 0), SIMD3(0, 1, 0), 1, 1),
            // Face 6 (-Y): col 2, bottom row
            (SIMD3(0, -1, 0), SIMD3(1, 0, 0), SIMD3(0, 0, 1), 2, 1)
        ]

        let cols: Float = 3.0
        let rows: Float = 2.0
        let uvInset: Float = 0.004

        for (faceNormal, rightAxis, upAxis, atlasCol, atlasRow) in faceDefs {
            let baseVertex = UInt32(positions.count)

            // Atlas UV bounds in RealityKit bottom-left texture space
            let uMin = (Float(atlasCol) / cols) + uvInset
            let uMax = (Float(atlasCol + 1) / cols) - uvInset
            // Row 0 in CGImage is top half (v in [0.5, 1.0]); Row 1 is bottom half (v in [0.0, 0.5]).
            let vMax = (Float(2 - atlasRow) / rows) - uvInset
            let vMin = (Float(1 - atlasRow) / rows) + uvInset

            for iy in 0...subdivisions {
                let fy = Float(iy) / Float(subdivisions) // 0 (bottom) -> 1 (top)
                let sy = (fy * 2.0 - 1.0) * half
                for ix in 0...subdivisions {
                    let fx = Float(ix) / Float(subdivisions) // 0 (left) -> 1 (right)
                    let sx = (fx * 2.0 - 1.0) * half

                    // Point on raw cube surface
                    let cubePt = faceNormal * half + rightAxis * sx + upAxis * sy
                    // Project onto smooth rounded-box surface via inner-box clamping
                    let clamped = SIMD3<Float>(
                        max(-inner, min(inner, cubePt.x)),
                        max(-inner, min(inner, cubePt.y)),
                        max(-inner, min(inner, cubePt.z))
                    )
                    let delta = cubePt - clamped
                    let len = simd_length(delta)
                    let smoothNormal = (len > 1e-6) ? (delta / len) : faceNormal
                    let roundedPt = clamped + smoothNormal * r

                    positions.append(roundedPt)
                    normals.append(smoothNormal)
                    uvs.append(SIMD2<Float>(
                        uMin + fx * (uMax - uMin),
                        vMin + fy * (vMax - vMin)
                    ))
                }
            }

            let stride = UInt32(subdivisions + 1)
            for iy in 0..<UInt32(subdivisions) {
                for ix in 0..<UInt32(subdivisions) {
                    let v00 = baseVertex + iy * stride + ix
                    let v10 = v00 + 1
                    let v01 = v00 + stride
                    let v11 = v01 + 1
                    // Counter-clockwise winding viewed from outside along `faceNormal`
                    indices.append(contentsOf: [v00, v10, v11, v00, v11, v01])
                }
            }
        }

        var descriptor = MeshDescriptor(name: "BeveledRoyalDie")
        descriptor.positions = MeshBuffers.Positions(positions)
        descriptor.normals = MeshBuffers.Normals(normals)
        descriptor.textureCoordinates = MeshBuffers.TextureCoordinates(uvs)
        descriptor.primitives = .triangles(indices)
        return try? MeshResource.generate(from: [descriptor])
    }

    /// Exact local-to-world upright quaternion that aligns `face` (`1...6`) pointing straight up (`+Y`).
    static func uprightQuaternion(for face: Int) -> simd_quatf {
        switch face {
        case 1:
            // +Y is already up
            return simd_quatf(angle: 0, axis: SIMD3(0, 1, 0))
        case 2:
            // +Z -> +Y: rotate -90 deg around X
            return simd_quatf(angle: -.pi / 2, axis: SIMD3(1, 0, 0))
        case 3:
            // +X -> +Y: rotate +90 deg around Z
            return simd_quatf(angle: .pi / 2, axis: SIMD3(0, 0, 1))
        case 4:
            // -X -> +Y: rotate -90 deg around Z
            return simd_quatf(angle: -.pi / 2, axis: SIMD3(0, 0, 1))
        case 5:
            // -Z -> +Y: rotate +90 deg around X
            return simd_quatf(angle: .pi / 2, axis: SIMD3(1, 0, 0))
        default:
            // 6 (-Y -> +Y): rotate 180 deg around X
            return simd_quatf(angle: .pi, axis: SIMD3(1, 0, 0))
        }
    }

    /// Builds a beveled square board plane (`1.0 x 1.0`) with explicit UV alignment to `BoardTextureCompositor`.
    @MainActor
    static func makeExactBoardPlaneMesh(size: Float = 1.0) -> MeshResource? {
        let h = size * 0.5
        let positions: [SIMD3<Float>] = [
            SIMD3(-h, 0,  h), // 0: Bottom-Left (Red Yard, row 14 col 0) -> UV (0, 0)
            SIMD3( h, 0,  h), // 1: Bottom-Right (Blue Yard, row 14 col 14) -> UV (1, 0)
            SIMD3( h, 0, -h), // 2: Top-Right (Yellow Yard, row 0 col 14) -> UV (1, 1)
            SIMD3(-h, 0, -h)  // 3: Top-Left (Green Yard, row 0 col 0) -> UV (0, 1)
        ]
        let normals: [SIMD3<Float>] = Array(repeating: SIMD3(0, 1, 0), count: 4)
        let uvs: [SIMD2<Float>] = [
            SIMD2(0, 0),
            SIMD2(1, 0),
            SIMD2(1, 1),
            SIMD2(0, 1)
        ]
        let indices: [UInt32] = [0, 1, 2, 0, 2, 3]

        var descriptor = MeshDescriptor(name: "ExactLudoBoardPlane")
        descriptor.positions = MeshBuffers.Positions(positions)
        descriptor.normals = MeshBuffers.Normals(normals)
        descriptor.textureCoordinates = MeshBuffers.TextureCoordinates(uvs)
        descriptor.primitives = .triangles(indices)
        return try? MeshResource.generate(from: [descriptor])
    }
}
