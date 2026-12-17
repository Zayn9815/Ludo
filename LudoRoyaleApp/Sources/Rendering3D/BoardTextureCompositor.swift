import Foundation
import UIKit
import CoreGraphics
import RealityKit
import LudoCore

/// Load-time 2048x2048 board texture compositor matching Ludo Star's crisp, high-contrast board design
/// (`IMG_1406`, `IMG_1409`–`IMG_1412`) while supporting all 6 Vault Board skins and zero parallax drift.
@MainActor
enum BoardTextureCompositor {
    static let textureSize: CGFloat = 2048

    static func makeBoardTexture(for theme: BoardTheme) -> TextureResource? {
        guard let cgImage = composeBoardCGImage(for: theme) else { return nil }
        return try? TextureResource(image: cgImage, options: .init(semantic: .color))
    }

    static func composeBoardCGImage(for theme: BoardTheme) -> CGImage? {
        let size = CGSize(width: textureSize, height: textureSize)
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1.0
        format.opaque = true

        let renderer = UIGraphicsImageRenderer(size: size, format: format)
        let image = renderer.image { ctx in
            let cg = ctx.cgContext
            let rect = CGRect(origin: .zero, size: size)
            let tile = textureSize / CGFloat(BoardMath.gridDimension)

            // 1. Base surface fill
            let isClassicLudoStar = (theme == .royalClassic)
            let baseArtwork = UIImage(named: theme.assetName)

            if isClassicLudoStar {
                UIColor(red: 0.97, green: 0.98, blue: 0.99, alpha: 1.0).setFill()
                cg.fill(rect)
            } else if let baseArtwork {
                baseArtwork.draw(in: rect)
            } else {
                UIColor(red: 0.96, green: 0.96, blue: 0.97, alpha: 1.0).setFill()
                cg.fill(rect)
            }

            // Theme-calibrated crisp track colors (keeping razor-sharp readability across all 6 boards)
            let trackTileFill: UIColor
            let gridLineColor: UIColor
            let starSquareFill: UIColor
            let starGlyphColor: UIColor

            switch theme {
            case .royalClassic:
                // Exact Ludo Star crisp white track, charcoal grid lines, and warm dove-grey Star squares
                trackTileFill = UIColor(red: 0.975, green: 0.98, blue: 0.988, alpha: 1.0)
                gridLineColor = UIColor(red: 0.11, green: 0.11, blue: 0.13, alpha: 1.0)
                starSquareFill = UIColor(red: 0.78, green: 0.72, blue: 0.70, alpha: 1.0)
                starGlyphColor = UIColor(red: 0.44, green: 0.39, blue: 0.38, alpha: 1.0)
            case .obsidianNeon:
                trackTileFill = UIColor(red: 0.16, green: 0.18, blue: 0.23, alpha: 0.86)
                gridLineColor = UIColor(red: 0.88, green: 0.73, blue: 0.32, alpha: 0.85)
                starSquareFill = UIColor(red: 0.25, green: 0.27, blue: 0.35, alpha: 0.92)
                starGlyphColor = UIColor(red: 0.95, green: 0.80, blue: 0.36, alpha: 1.0)
            default:
                // Marble, Mahogany, Jade, Sandstone: crisp bright ivory overlay letting 16% natural stone/wood grain through
                trackTileFill = UIColor(red: 0.98, green: 0.97, blue: 0.94, alpha: 0.84)
                gridLineColor = UIColor(red: 0.16, green: 0.13, blue: 0.10, alpha: 0.92)
                starSquareFill = UIColor(red: 0.80, green: 0.74, blue: 0.68, alpha: 0.90)
                starGlyphColor = UIColor(red: 0.42, green: 0.34, blue: 0.24, alpha: 0.95)
            }

            // 2. Draw all 52 Outer-Loop Squares
            for (globalIdx, coord) in BoardMath.outerTrackCoords.enumerated() {
                let tileRect = CGRect(
                    x: CGFloat(coord.col) * tile,
                    y: CGFloat(coord.row) * tile,
                    width: tile,
                    height: tile
                )

                trackTileFill.setFill()
                cg.fill(tileRect)

                // Colored Start Squares (0, 13, 26, 39) with Ludo Star Globe emblem
                if let startSeat = Seat.allCases.first(where: { $0.startOffset == globalIdx }) {
                    let seatCol = RoyalTokens.uiColor(for: startSeat)
                    seatCol.withAlphaComponent(isClassicLudoStar ? 1.0 : 0.90).setFill()
                    cg.fill(tileRect)
                    drawLudoStarGlobeIcon(in: tileRect, context: cg)
                }

                // Star Safe Squares (8, 21, 34, 47) with warm grey fill + 5-point Star
                if BoardMath.isStarGlobalIndex(globalIdx) {
                    starSquareFill.setFill()
                    cg.fill(tileRect)
                    drawLudoStarSafeStar(in: tileRect, color: starGlyphColor, context: cg)
                }

                gridLineColor.setStroke()
                cg.setLineWidth(3.5)
                cg.stroke(tileRect)
            }

            // 3. Draw the 4 Colored Home Stretch Lanes (step 51...55)
            for seat in Seat.allCases {
                let seatCol = RoyalTokens.uiColor(for: seat)
                for coord in BoardMath.homeStretchCoords(for: seat) {
                    let tileRect = CGRect(
                        x: CGFloat(coord.col) * tile,
                        y: CGFloat(coord.row) * tile,
                        width: tile,
                        height: tile
                    )
                    seatCol.withAlphaComponent(isClassicLudoStar ? 1.0 : 0.90).setFill()
                    cg.fill(tileRect)

                    gridLineColor.setStroke()
                    cg.setLineWidth(3.5)
                    cg.stroke(tileRect)
                }
            }

            // 4. Draw the 4 Iconic Ludo Star 6x6 Corner Base Yards (rounded darker inner box + 4 dark recessed wells)
            let yardAlpha: CGFloat = isClassicLudoStar ? 1.0 : 0.88
            drawLudoStarCornerYard(seat: .green, originCol: 0, originRow: 0, tile: tile, alpha: yardAlpha, gridLine: gridLineColor, context: cg)
            drawLudoStarCornerYard(seat: .yellow, originCol: 9, originRow: 0, tile: tile, alpha: yardAlpha, gridLine: gridLineColor, context: cg)
            drawLudoStarCornerYard(seat: .red, originCol: 0, originRow: 9, tile: tile, alpha: yardAlpha, gridLine: gridLineColor, context: cg)
            drawLudoStarCornerYard(seat: .blue, originCol: 9, originRow: 9, tile: tile, alpha: yardAlpha, gridLine: gridLineColor, context: cg)

            // 5. Draw the 3x3 Center Home Pinwheel (Green left, Yellow top, Blue right, Red bottom)
            drawLudoStarCenterHome(tile: tile, isClassic: isClassicLudoStar, gridLine: gridLineColor, context: cg)
        }

        return image.cgImage
    }

    private static func drawLudoStarCornerYard(
        seat: Seat,
        originCol: Int,
        originRow: Int,
        tile: CGFloat,
        alpha: CGFloat,
        gridLine: UIColor,
        context cg: CGContext
    ) {
        let yardRect = CGRect(
            x: CGFloat(originCol) * tile,
            y: CGFloat(originRow) * tile,
            width: 6.0 * tile,
            height: 6.0 * tile
        )

        // Bright outer 6x6 square
        RoyalTokens.uiColor(for: seat).withAlphaComponent(alpha).setFill()
        cg.fill(yardRect)

        // Rounded darker inner courtyard panel (exact Ludo Star proportion from IMG_1409)
        let innerInset = tile * 0.68
        let innerRect = yardRect.insetBy(dx: innerInset, dy: innerInset)
        let innerPath = UIBezierPath(roundedRect: innerRect, cornerRadius: tile * 0.52)
        RoyalTokens.yardInnerUIColor(for: seat).withAlphaComponent(min(1.0, alpha + 0.05)).setFill()
        innerPath.fill()

        // 4 Deep recessed circular token wells at exact BoardMath.baseSlotNormalized positions
        let wellColor = RoyalTokens.yardWellUIColor(for: seat)
        let wellRadius = tile * 0.49

        for slotIdx in 0..<4 {
            let norm = BoardMath.baseSlotNormalized(for: seat, slotIndex: slotIdx)
            let center = CGPoint(x: norm.u * textureSize, y: norm.v * textureSize)
            let circleRect = CGRect(
                x: center.x - wellRadius,
                y: center.y - wellRadius,
                width: wellRadius * 2,
                height: wellRadius * 2
            )

            // Subtle bottom rim highlight
            UIColor.white.withAlphaComponent(0.10).setFill()
            cg.fillEllipse(in: circleRect.offsetBy(dx: 0, dy: 2.5))

            // Main recessed well
            wellColor.setFill()
            cg.fillEllipse(in: circleRect)

            // Subtle top inner shadow crescent
            UIColor.black.withAlphaComponent(0.18).setStroke()
            cg.setLineWidth(4.0)
            cg.strokeEllipse(in: circleRect.insetBy(dx: 2, dy: 2))
        }

        // Crisp dark border around the 6x6 yard
        gridLine.setStroke()
        cg.setLineWidth(4.0)
        cg.stroke(yardRect)
    }

    private static func drawLudoStarCenterHome(
        tile: CGFloat,
        isClassic: Bool,
        gridLine: UIColor,
        context cg: CGContext
    ) {
        let x0 = 6.0 * tile
        let y0 = 6.0 * tile
        let x1 = 9.0 * tile
        let y1 = 9.0 * tile
        let cx = 7.5 * tile
        let cy = 7.5 * tile

        let triangles: [(Seat, CGPoint, CGPoint)] = [
            (.red, CGPoint(x: x0, y: y1), CGPoint(x: x1, y: y1)),    // Bottom
            (.green, CGPoint(x: x0, y: y0), CGPoint(x: x0, y: y1)),  // Left
            (.yellow, CGPoint(x: x0, y: y0), CGPoint(x: x1, y: y0)), // Top
            (.blue, CGPoint(x: x1, y: y0), CGPoint(x: x1, y: y1))    // Right
        ]

        for (seat, p1, p2) in triangles {
            cg.beginPath()
            cg.move(to: p1)
            cg.addLine(to: p2)
            cg.addLine(to: CGPoint(x: cx, y: cy))
            cg.closePath()
            RoyalTokens.uiColor(for: seat).setFill()
            cg.fillPath()
        }

        // Crisp diagonal & outer pinwheel lines matching IMG_1409
        gridLine.setStroke()
        cg.setLineWidth(3.5)
        cg.move(to: CGPoint(x: x0, y: y0))
        cg.addLine(to: CGPoint(x: x1, y: y1))
        cg.move(to: CGPoint(x: x1, y: y0))
        cg.addLine(to: CGPoint(x: x0, y: y1))
        cg.strokePath()

        cg.setLineWidth(4.0)
        cg.stroke(CGRect(x: x0, y: y0, width: 3.0 * tile, height: 3.0 * tile))

        // On ornate non-classic Vault skins, add a subtle royal crown crest at the pinwheel apex
        if !isClassic, let crown = UIImage(named: "crown_emblem") {
            let emblemSize = tile * 0.86
            let emblemRect = CGRect(
                x: cx - emblemSize * 0.5,
                y: cy - emblemSize * 0.5,
                width: emblemSize,
                height: emblemSize
            )
            crown.draw(in: emblemRect, blendMode: .normal, alpha: 0.85)
        }
    }

    private static func drawLudoStarSafeStar(in tileRect: CGRect, color: UIColor, context cg: CGContext) {
        let cx = tileRect.midX
        let cy = tileRect.midY
        let outerR = tileRect.width * 0.30
        let innerR = tileRect.width * 0.13
        let points = 5

        let path = UIBezierPath()
        for i in 0..<(points * 2) {
            let angle = (CGFloat(i) * .pi / CGFloat(points)) - (.pi / 2.0)
            let r = (i % 2 == 0) ? outerR : innerR
            let pt = CGPoint(x: cx + cos(angle) * r, y: cy + sin(angle) * r)
            if i == 0 { path.move(to: pt) } else { path.addLine(to: pt) }
        }
        path.close()

        cg.saveGState()
        color.setFill()
        path.fill()
        cg.restoreGState()
    }

    /// Subtle dark translucent Globe emblem inside the 4 colored Start squares (matching IMG_1409).
    private static func drawLudoStarGlobeIcon(in tileRect: CGRect, context cg: CGContext) {
        let cx = tileRect.midX
        let cy = tileRect.midY
        let r = tileRect.width * 0.28
        let circle = CGRect(x: cx - r, y: cy - r, width: r * 2, height: r * 2)

        cg.saveGState()
        let tint = UIColor.black.withAlphaComponent(0.26)
        tint.setStroke()
        tint.setFill()

        cg.setLineWidth(3.5)
        cg.strokeEllipse(in: circle)

        // Meridians & equator arcs
        cg.strokeEllipse(in: CGRect(x: cx - r * 0.48, y: cy - r, width: r * 0.96, height: r * 2))
        cg.move(to: CGPoint(x: cx - r, y: cy))
        cg.addLine(to: CGPoint(x: cx + r, y: cy))
        cg.move(to: CGPoint(x: cx, y: cy - r))
        cg.addLine(to: CGPoint(x: cx, y: cy + r))
        cg.strokePath()

        // Simple continent silhouette blobs inside globe
        cg.addPath(UIBezierPath(ovalIn: CGRect(x: cx - r * 0.52, y: cy - r * 0.48, width: r * 0.55, height: r * 0.42)).cgPath)
        cg.addPath(UIBezierPath(ovalIn: CGRect(x: cx + r * 0.05, y: cy - r * 0.15, width: r * 0.50, height: r * 0.52)).cgPath)
        cg.fillPath()
        cg.restoreGState()
    }
}
