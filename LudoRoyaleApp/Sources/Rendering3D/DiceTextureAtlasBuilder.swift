import Foundation
import UIKit
import CoreGraphics
import RealityKit
import LudoCore

/// Generates crisp 1536x1024 (3x2 grid of 512x512 faces) CoreGraphics texture atlases + PBR material parameters
/// on-device for all 6 luxury physical 3D dices with recessed dimple shading and exact pip coloration.
@MainActor
enum DiceTextureAtlasBuilder {
    static let cellSize: CGFloat = 512
    static let atlasWidth: CGFloat = 1536
    static let atlasHeight: CGFloat = 1024

    private static var cachedTheme: DiceTheme?
    private static var cachedMaterial: PhysicallyBasedMaterial?
    private static var sharedDieMesh: MeshResource?

    static func sharedBeveledMesh() -> MeshResource? {
        if let sharedDieMesh { return sharedDieMesh }
        let built = DiceMeshFactory.makeBeveledDieMesh(size: 0.16, cornerRadius: 0.026, subdivisions: 10)
        sharedDieMesh = built
        return built
    }

    static func makeDiceMaterial(for theme: DiceTheme) -> PhysicallyBasedMaterial {
        if cachedTheme == theme, let cachedMaterial {
            return cachedMaterial
        }
        // Release previous dice theme texture immediately before building new one
        cachedMaterial = nil
        cachedTheme = nil

        var mat = PhysicallyBasedMaterial()

        if let cgImage = buildAlbedoAtlas(for: theme),
           let tex = try? TextureResource(image: cgImage, options: .init(semantic: .color)) {
            mat.baseColor = .init(tint: .white, texture: .init(tex))
        } else {
            mat.baseColor = .init(tint: fallbackTint(for: theme))
        }

        switch theme {
        case .ivoryPearl:
            mat.roughness = .init(floatLiteral: 0.16)
            mat.metallic = .init(floatLiteral: 0.04)
            mat.clearcoat = .init(floatLiteral: 0.85)
            mat.clearcoatRoughness = .init(floatLiteral: 0.08)
        case .royalGold24K:
            mat.roughness = .init(floatLiteral: 0.20)
            mat.metallic = .init(floatLiteral: 0.94)
            mat.clearcoat = .init(floatLiteral: 0.45)
        case .moltenObsidian:
            mat.roughness = .init(floatLiteral: 0.24)
            mat.metallic = .init(floatLiteral: 0.35)
            mat.clearcoat = .init(floatLiteral: 0.65)
        case .sapphireCrystal:
            mat.roughness = .init(floatLiteral: 0.08)
            mat.metallic = .init(floatLiteral: 0.12)
            mat.clearcoat = .init(floatLiteral: 1.0)
            mat.clearcoatRoughness = .init(floatLiteral: 0.04)
        case .damascusSteel:
            mat.roughness = .init(floatLiteral: 0.28)
            mat.metallic = .init(floatLiteral: 0.92)
            mat.clearcoat = .init(floatLiteral: 0.25)
        case .emeraldCasino:
            mat.roughness = .init(floatLiteral: 0.10)
            mat.metallic = .init(floatLiteral: 0.06)
            mat.clearcoat = .init(floatLiteral: 0.95)
            mat.clearcoatRoughness = .init(floatLiteral: 0.05)
        }
        cachedTheme = theme
        cachedMaterial = mat
        return mat
    }

    private static func fallbackTint(for theme: DiceTheme) -> UIColor {
        switch theme {
        case .ivoryPearl: return UIColor(red: 0.97, green: 0.95, blue: 0.90, alpha: 1)
        case .royalGold24K: return UIColor(red: 0.92, green: 0.74, blue: 0.24, alpha: 1)
        case .moltenObsidian: return UIColor(red: 0.10, green: 0.10, blue: 0.12, alpha: 1)
        case .sapphireCrystal: return UIColor(red: 0.12, green: 0.32, blue: 0.78, alpha: 1)
        case .damascusSteel: return UIColor(red: 0.64, green: 0.68, blue: 0.74, alpha: 1)
        case .emeraldCasino: return UIColor(red: 0.07, green: 0.50, blue: 0.28, alpha: 1)
        }
    }

    /// Atlas layout (3 columns x 2 rows):
    /// Row 0 (top): Faces 1, 2, 3
    /// Row 1 (bottom): Faces 4, 5, 6
    private static func buildAlbedoAtlas(for theme: DiceTheme) -> CGImage? {
        let size = CGSize(width: atlasWidth, height: atlasHeight)
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1.0
        format.opaque = true

        let renderer = UIGraphicsImageRenderer(size: size, format: format)
        let image = renderer.image { ctx in
            let cg = ctx.cgContext

            for face in 1...6 {
                let col = (face - 1) % 3
                let row = (face - 1) / 3
                let cellRect = CGRect(
                    x: CGFloat(col) * cellSize,
                    y: CGFloat(row) * cellSize,
                    width: cellSize,
                    height: cellSize
                )
                drawFace(face, theme: theme, in: cellRect, context: cg)
            }
        }
        return image.cgImage
    }

    private static func drawFace(_ face: Int, theme: DiceTheme, in rect: CGRect, context cg: CGContext) {
        cg.saveGState()
        cg.clip(to: rect)

        // 1. Face material background with soft bevel vignette
        let (centerColor, edgeColor, accentColor) = faceColors(for: theme)
        let colorSpace = CGColorSpaceCreateDeviceRGB()
        if let grad = CGGradient(
            colorsSpace: colorSpace,
            colors: [centerColor.cgColor, edgeColor.cgColor] as CFArray,
            locations: [0.0, 1.0]
        ) {
            let center = CGPoint(x: rect.midX, y: rect.midY)
            cg.drawRadialGradient(
                grad,
                startCenter: center,
                startRadius: rect.width * 0.08,
                endCenter: center,
                endRadius: rect.width * 0.72,
                options: [.drawsAfterEndLocation]
            )
        }

        // 2. Material-specific surface detail (Damascus wave bands, volcanic ember veins, sapphire crystal facets)
        drawMaterialPattern(theme: theme, in: rect, accent: accentColor, context: cg)

        // Subtle recessed inner square bevel hairline
        let bevelRect = rect.insetBy(dx: rect.width * 0.09, dy: rect.height * 0.09)
        let bevelPath = UIBezierPath(roundedRect: bevelRect, cornerRadius: rect.width * 0.14)
        accentColor.withAlphaComponent(0.24).setStroke()
        bevelPath.lineWidth = 4.0
        bevelPath.stroke()

        // 3. Recessed circular pips with dimple shadow + rim highlight
        let pipColor = pipFillColor(for: face, theme: theme)
        let pipRadius = (face == 1) ? rect.width * 0.115 : rect.width * 0.082
        let coords = pipNormalizedPositions(for: face)

        for (px, py) in coords {
            let c = CGPoint(x: rect.minX + px * rect.width, y: rect.minY + py * rect.height)
            let pipRect = CGRect(x: c.x - pipRadius, y: c.y - pipRadius, width: pipRadius * 2, height: pipRadius * 2)

            // Outer recessed rim highlight (lower-right light catch on concave dimple)
            UIColor.white.withAlphaComponent(theme == .moltenObsidian ? 0.18 : 0.40).setFill()
            cg.fillEllipse(in: pipRect.offsetBy(dx: 2.5, dy: 3.0))

            // Concave shadow lip (upper-left)
            UIColor.black.withAlphaComponent(0.32).setFill()
            cg.fillEllipse(in: pipRect.offsetBy(dx: -2.0, dy: -2.5))

            // Primary crisp pip fill
            pipColor.setFill()
            cg.fillEllipse(in: pipRect)

            // Inner specular jewel highlight dot
            let glossR = pipRadius * 0.34
            let glossRect = CGRect(
                x: c.x - pipRadius * 0.38,
                y: c.y - pipRadius * 0.42,
                width: glossR * 2,
                height: glossR * 1.4
            )
            UIColor.white.withAlphaComponent(0.28).setFill()
            cg.fillEllipse(in: glossRect)
        }

        cg.restoreGState()
    }

    private static func faceColors(for theme: DiceTheme) -> (center: UIColor, edge: UIColor, accent: UIColor) {
        switch theme {
        case .ivoryPearl:
            return (
                UIColor(red: 0.99, green: 0.97, blue: 0.92, alpha: 1),
                UIColor(red: 0.87, green: 0.83, blue: 0.75, alpha: 1),
                UIColor(red: 0.72, green: 0.64, blue: 0.48, alpha: 1)
            )
        case .royalGold24K:
            return (
                UIColor(red: 0.98, green: 0.84, blue: 0.38, alpha: 1),
                UIColor(red: 0.72, green: 0.52, blue: 0.14, alpha: 1),
                UIColor(red: 1.0, green: 0.94, blue: 0.68, alpha: 1)
            )
        case .moltenObsidian:
            return (
                UIColor(red: 0.14, green: 0.14, blue: 0.17, alpha: 1),
                UIColor(red: 0.05, green: 0.05, blue: 0.07, alpha: 1),
                UIColor(red: 0.96, green: 0.42, blue: 0.12, alpha: 1)
            )
        case .sapphireCrystal:
            return (
                UIColor(red: 0.16, green: 0.42, blue: 0.92, alpha: 1),
                UIColor(red: 0.06, green: 0.16, blue: 0.46, alpha: 1),
                UIColor(red: 0.75, green: 0.90, blue: 1.0, alpha: 1)
            )
        case .damascusSteel:
            return (
                UIColor(red: 0.76, green: 0.80, blue: 0.84, alpha: 1),
                UIColor(red: 0.42, green: 0.46, blue: 0.52, alpha: 1),
                UIColor(red: 0.22, green: 0.25, blue: 0.30, alpha: 1)
            )
        case .emeraldCasino:
            return (
                UIColor(red: 0.10, green: 0.64, blue: 0.36, alpha: 1),
                UIColor(red: 0.03, green: 0.32, blue: 0.17, alpha: 1),
                UIColor(red: 0.62, green: 0.96, blue: 0.76, alpha: 1)
            )
        }
    }

    private static func pipFillColor(for face: Int, theme: DiceTheme) -> UIColor {
        switch theme {
        case .ivoryPearl:
            // Classic Ivory Pearl: crisp crimson red dots on 1 and 4, obsidian black on 2, 3, 5, 6
            return (face == 1 || face == 4)
                ? UIColor(red: 0.82, green: 0.11, blue: 0.16, alpha: 1)
                : UIColor(red: 0.10, green: 0.11, blue: 0.14, alpha: 1)
        case .royalGold24K:
            return (face == 1 || face == 4)
                ? UIColor(red: 0.64, green: 0.06, blue: 0.12, alpha: 1)
                : UIColor(red: 0.12, green: 0.10, blue: 0.09, alpha: 1)
        case .moltenObsidian:
            return (face == 1 || face == 6)
                ? UIColor(red: 1.0, green: 0.52, blue: 0.12, alpha: 1)
                : UIColor(red: 0.96, green: 0.76, blue: 0.28, alpha: 1)
        case .sapphireCrystal:
            return UIColor(red: 0.94, green: 0.97, blue: 1.0, alpha: 1)
        case .damascusSteel:
            return (face == 1 || face == 4)
                ? UIColor(red: 0.76, green: 0.16, blue: 0.18, alpha: 1)
                : UIColor(red: 0.12, green: 0.14, blue: 0.18, alpha: 1)
        case .emeraldCasino:
            return UIColor(red: 0.98, green: 0.99, blue: 0.97, alpha: 1)
        }
    }

    private static func drawMaterialPattern(theme: DiceTheme, in rect: CGRect, accent: UIColor, context cg: CGContext) {
        switch theme {
        case .damascusSteel:
            // Folded Damascus steel ripples
            cg.setLineWidth(5.0)
            for idx in 0..<14 {
                let baseY = rect.minY + CGFloat(idx) * (rect.height / 13.0)
                let path = UIBezierPath()
                for step in 0...24 {
                    let t = CGFloat(step) / 24.0
                    let x = rect.minX + t * rect.width
                    let wave = sin(t * .pi * 3.5 + CGFloat(idx) * 0.7) * 14.0
                    let pt = CGPoint(x: x, y: baseY + wave)
                    if step == 0 { path.move(to: pt) } else { path.addLine(to: pt) }
                }
                accent.withAlphaComponent(0.14).setStroke()
                path.stroke()
            }
        case .moltenObsidian:
            // Subtle glowing volcanic hairline veins near edges
            cg.setLineWidth(3.0)
            accent.withAlphaComponent(0.28).setStroke()
            let path = UIBezierPath()
            path.move(to: CGPoint(x: rect.minX + 35, y: rect.minY + 90))
            path.addCurve(
                to: CGPoint(x: rect.maxX - 40, y: rect.maxY - 110),
                controlPoint1: CGPoint(x: rect.midX - 60, y: rect.midY - 140),
                controlPoint2: CGPoint(x: rect.midX + 90, y: rect.midY + 80)
            )
            path.stroke()
        case .sapphireCrystal, .emeraldCasino:
            // Diagonal facet highlight sheen
            let facet = UIBezierPath()
            facet.move(to: CGPoint(x: rect.minX, y: rect.minY))
            facet.addLine(to: CGPoint(x: rect.maxX * 0.65 + rect.minX * 0.35, y: rect.minY))
            facet.addLine(to: CGPoint(x: rect.minX, y: rect.maxY * 0.65 + rect.minY * 0.35))
            facet.close()
            UIColor.white.withAlphaComponent(0.09).setFill()
            facet.fill()
        case .ivoryPearl, .royalGold24K:
            break
        }
    }

    private static func pipNormalizedPositions(for face: Int) -> [(CGFloat, CGFloat)] {
        let a: CGFloat = 0.27
        let m: CGFloat = 0.50
        let b: CGFloat = 0.73
        switch face {
        case 1: return [(m, m)]
        case 2: return [(a, a), (b, b)]
        case 3: return [(a, a), (m, m), (b, b)]
        case 4: return [(a, a), (b, a), (a, b), (b, b)]
        case 5: return [(a, a), (b, a), (m, m), (a, b), (b, b)]
        default: return [(a, a), (b, a), (a, m), (b, m), (a, b), (b, b)]
        }
    }
}
