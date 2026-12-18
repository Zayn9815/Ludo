import Foundation
import UIKit
import CoreGraphics
import RealityKit
import LudoCore

struct BoardRenderSignature: Equatable {
    let theme: BoardTheme
    let variant: RuleVariant
    let captureGateActive: Bool
    let unlockedGateSeats: Set<Seat>
}

/// High-DPI 2048x2048 load-time board texture compositor delivering authentic Ludo Star proportions & tabletop polish:
/// - Inner bevel highlights & ambient cell borders on all 52 outer-track tiles
/// - Rich glossy gradients on Home Stretch lanes and 6x6 Corner Base Yards
/// - Deep 3D recessed circular base wells with upper shadow crescent & bottom rim highlight
/// - Multi-meridian vector Globe Start icons & faceted 3D 5-point Safe Stars
/// - Directional Home-Turn entry arrows + live Capture-Gate Padlock / Crossed-Swords badges
/// - Cross-arm Arrow Mode shortcut bridges (`6->16`, `19->29`, `32->42`, `45->3`)
/// - 3D-beveled Center Home Pinwheel with burnished gold dividers.
@MainActor
enum BoardTextureCompositor {
    static let textureSize: CGFloat = 2048

    static func makeBoardTexture(
        for theme: BoardTheme,
        variant: RuleVariant = .classic,
        captureGateActive: Bool = false,
        unlockedGateSeats: Set<Seat> = []
    ) -> TextureResource? {
        guard let cgImage = composeBoardCGImage(
            for: theme,
            variant: variant,
            captureGateActive: captureGateActive,
            unlockedGateSeats: unlockedGateSeats
        ) else { return nil }
        return try? TextureResource(image: cgImage, options: .init(semantic: .color))
    }

    static func composeBoardCGImage(
        for theme: BoardTheme,
        variant: RuleVariant = .classic,
        captureGateActive: Bool = false,
        unlockedGateSeats: Set<Seat> = []
    ) -> CGImage? {
        let size = CGSize(width: textureSize, height: textureSize)
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1.0
        format.opaque = true

        let renderer = UIGraphicsImageRenderer(size: size, format: format)
        let image = renderer.image { ctx in
            let cg = ctx.cgContext
            let rect = CGRect(origin: .zero, size: size)
            let tile = textureSize / CGFloat(BoardMath.gridDimension)
            let colorSpace = CGColorSpaceCreateDeviceRGB()

            // 1. Base material surface fill
            let isClassicLudoStar = (theme == .royalClassic)
            let baseArtwork = UIImage(named: theme.assetName)

            if isClassicLudoStar {
                UIColor(red: 0.965, green: 0.972, blue: 0.985, alpha: 1.0).setFill()
                cg.fill(rect)
            } else if let baseArtwork {
                baseArtwork.draw(in: rect)
            } else {
                UIColor(red: 0.96, green: 0.96, blue: 0.97, alpha: 1.0).setFill()
                cg.fill(rect)
            }

            let trackTopColor: UIColor
            let trackBottomColor: UIColor
            let bevelHighlight: UIColor
            let gridLineColor: UIColor
            let starTileTop: UIColor
            let starTileBottom: UIColor
            let starLightFacet: UIColor
            let starDarkFacet: UIColor

            switch theme {
            case .royalClassic:
                trackTopColor = UIColor(red: 0.992, green: 0.994, blue: 0.998, alpha: 1.0)
                trackBottomColor = UIColor(red: 0.945, green: 0.952, blue: 0.968, alpha: 1.0)
                bevelHighlight = UIColor.white.withAlphaComponent(0.92)
                gridLineColor = UIColor(red: 0.13, green: 0.14, blue: 0.18, alpha: 1.0)
                starTileTop = UIColor(red: 0.85, green: 0.81, blue: 0.79, alpha: 1.0)
                starTileBottom = UIColor(red: 0.74, green: 0.69, blue: 0.67, alpha: 1.0)
                starLightFacet = UIColor(red: 0.56, green: 0.50, blue: 0.48, alpha: 1.0)
                starDarkFacet = UIColor(red: 0.36, green: 0.31, blue: 0.30, alpha: 1.0)
            case .obsidianNeon:
                trackTopColor = UIColor(red: 0.20, green: 0.22, blue: 0.29, alpha: 0.88)
                trackBottomColor = UIColor(red: 0.13, green: 0.15, blue: 0.20, alpha: 0.90)
                bevelHighlight = UIColor(red: 0.98, green: 0.86, blue: 0.46, alpha: 0.22)
                gridLineColor = UIColor(red: 0.90, green: 0.75, blue: 0.34, alpha: 0.88)
                starTileTop = UIColor(red: 0.29, green: 0.31, blue: 0.40, alpha: 0.92)
                starTileBottom = UIColor(red: 0.20, green: 0.22, blue: 0.30, alpha: 0.94)
                starLightFacet = UIColor(red: 1.0, green: 0.88, blue: 0.44, alpha: 1.0)
                starDarkFacet = UIColor(red: 0.76, green: 0.56, blue: 0.16, alpha: 1.0)
            default:
                trackTopColor = UIColor(red: 0.99, green: 0.98, blue: 0.96, alpha: 0.86)
                trackBottomColor = UIColor(red: 0.93, green: 0.91, blue: 0.87, alpha: 0.88)
                bevelHighlight = UIColor.white.withAlphaComponent(0.65)
                gridLineColor = UIColor(red: 0.18, green: 0.14, blue: 0.11, alpha: 0.92)
                starTileTop = UIColor(red: 0.86, green: 0.80, blue: 0.74, alpha: 0.90)
                starTileBottom = UIColor(red: 0.75, green: 0.68, blue: 0.61, alpha: 0.92)
                starLightFacet = UIColor(red: 0.56, green: 0.46, blue: 0.34, alpha: 0.96)
                starDarkFacet = UIColor(red: 0.36, green: 0.28, blue: 0.19, alpha: 0.98)
            }

            // 2. Draw all 52 Outer-Loop Squares with subtle beveled depth
            for (globalIdx, coord) in BoardMath.outerTrackCoords.enumerated() {
                let tileRect = CGRect(
                    x: CGFloat(coord.col) * tile,
                    y: CGFloat(coord.row) * tile,
                    width: tile,
                    height: tile
                )

                drawBeveledTile(
                    in: tileRect,
                    topColor: trackTopColor,
                    bottomColor: trackBottomColor,
                    bevelHighlight: bevelHighlight,
                    colorSpace: colorSpace,
                    context: cg
                )

                // Colored Start Squares (0, 13, 26, 39) with multi-meridian vector Globe emblem
                if let startSeat = Seat.allCases.first(where: { $0.startOffset == globalIdx }) {
                    let (topC, botC) = glossySeatGradientColors(for: startSeat, alpha: isClassicLudoStar ? 1.0 : 0.92)
                    drawBeveledTile(
                        in: tileRect,
                        topColor: topC,
                        bottomColor: botC,
                        bevelHighlight: UIColor.white.withAlphaComponent(0.38),
                        colorSpace: colorSpace,
                        context: cg
                    )
                    drawMultiMeridianGlobeIcon(in: tileRect, context: cg)
                }

                // Star Safe Squares (8, 21, 34, 47) with faceted two-tone 3D 5-point Star
                if BoardMath.isStarGlobalIndex(globalIdx) {
                    drawBeveledTile(
                        in: tileRect,
                        topColor: starTileTop,
                        bottomColor: starTileBottom,
                        bevelHighlight: bevelHighlight,
                        colorSpace: colorSpace,
                        context: cg
                    )
                    drawFacetedSafeStar(
                        in: tileRect,
                        lightColor: starLightFacet,
                        darkColor: starDarkFacet,
                        context: cg
                    )
                }

                // Directional Home-Turn entry arrow on each seat's turning square (offset == 50)
                if let turnSeat = Seat.allCases.first(where: { BoardMath.homeTurnGlobalIndex(for: $0) == globalIdx }) {
                    drawHomeTurnEntryArrow(for: turnSeat, in: tileRect, context: cg)
                }

                gridLineColor.setStroke()
                cg.setLineWidth(3.2)
                cg.stroke(tileRect)
            }

            // 3. Draw the 4 Colored Home Stretch Lanes (step 51...55) + Capture-Gate Badges
            for seat in Seat.allCases {
                let (topC, botC) = glossySeatGradientColors(for: seat, alpha: isClassicLudoStar ? 1.0 : 0.92)
                let coords = BoardMath.homeStretchCoords(for: seat)
                for (laneIdx, coord) in coords.enumerated() {
                    let tileRect = CGRect(
                        x: CGFloat(coord.col) * tile,
                        y: CGFloat(coord.row) * tile,
                        width: tile,
                        height: tile
                    )
                    drawBeveledTile(
                        in: tileRect,
                        topColor: topC,
                        bottomColor: botC,
                        bevelHighlight: UIColor.white.withAlphaComponent(0.36),
                        colorSpace: colorSpace,
                        context: cg
                    )

                    if captureGateActive && laneIdx == 0 {
                        drawCaptureGateBadge(
                            unlocked: unlockedGateSeats.contains(seat),
                            in: tileRect,
                            context: cg
                        )
                    }

                    gridLineColor.setStroke()
                    cg.setLineWidth(3.2)
                    cg.stroke(tileRect)
                }
            }

            // 4. Draw Cross-Arm Arrow Mode Shortcut Bridges when `variant.usesArrowShortcuts` (Arrow & Blitz)
            if variant.usesArrowShortcuts {
                drawArrowModeShortcuts(tile: tile, context: cg)
            }

            // 5. Draw the 4 Glossy 6x6 Corner Base Yards with 3D recessed circular wells
            let yardAlpha: CGFloat = isClassicLudoStar ? 1.0 : 0.90
            drawLudoStarCornerYard(seat: .green, originCol: 0, originRow: 0, tile: tile, alpha: yardAlpha, gridLine: gridLineColor, colorSpace: colorSpace, context: cg)
            drawLudoStarCornerYard(seat: .yellow, originCol: 9, originRow: 0, tile: tile, alpha: yardAlpha, gridLine: gridLineColor, colorSpace: colorSpace, context: cg)
            drawLudoStarCornerYard(seat: .red, originCol: 0, originRow: 9, tile: tile, alpha: yardAlpha, gridLine: gridLineColor, colorSpace: colorSpace, context: cg)
            drawLudoStarCornerYard(seat: .blue, originCol: 9, originRow: 9, tile: tile, alpha: yardAlpha, gridLine: gridLineColor, colorSpace: colorSpace, context: cg)

            // 6. Draw the 3D-Beveled 3x3 Center Home Pinwheel with gold dividers
            drawLudoStarCenterHome(tile: tile, isClassic: isClassicLudoStar, gridLine: gridLineColor, colorSpace: colorSpace, context: cg)
        }

        return image.cgImage
    }

    // MARK: - Beveled Tile & Gradient Helpers

    private static func glossySeatGradientColors(for seat: Seat, alpha: CGFloat) -> (top: UIColor, bottom: UIColor) {
        switch seat {
        case .red:
            return (
                UIColor(red: 0.98, green: 0.29, blue: 0.22, alpha: alpha),
                UIColor(red: 0.84, green: 0.14, blue: 0.11, alpha: alpha)
            )
        case .green:
            return (
                UIColor(red: 0.20, green: 0.78, blue: 0.36, alpha: alpha),
                UIColor(red: 0.09, green: 0.58, blue: 0.23, alpha: alpha)
            )
        case .yellow:
            return (
                UIColor(red: 1.00, green: 0.88, blue: 0.22, alpha: alpha),
                UIColor(red: 0.91, green: 0.70, blue: 0.06, alpha: alpha)
            )
        case .blue:
            return (
                UIColor(red: 0.18, green: 0.61, blue: 0.98, alpha: alpha),
                UIColor(red: 0.06, green: 0.42, blue: 0.83, alpha: alpha)
            )
        }
    }

    private static func drawBeveledTile(
        in rect: CGRect,
        topColor: UIColor,
        bottomColor: UIColor,
        bevelHighlight: UIColor,
        colorSpace: CGColorSpace,
        context cg: CGContext
    ) {
        cg.saveGState()
        cg.clip(to: rect)
        if let grad = CGGradient(
            colorsSpace: colorSpace,
            colors: [topColor.cgColor, bottomColor.cgColor] as CFArray,
            locations: [0.0, 1.0]
        ) {
            cg.drawLinearGradient(
                grad,
                start: CGPoint(x: rect.midX, y: rect.minY),
                end: CGPoint(x: rect.midX, y: rect.maxY),
                options: []
            )
        } else {
            topColor.setFill()
            cg.fill(rect)
        }

        // Inner top/left specular bevel highlight + bottom/right ambient inset
        let inset = rect.insetBy(dx: 3.0, dy: 3.0)
        bevelHighlight.setStroke()
        cg.setLineWidth(2.2)
        cg.move(to: CGPoint(x: inset.minX, y: inset.maxY))
        cg.addLine(to: CGPoint(x: inset.minX, y: inset.minY))
        cg.addLine(to: CGPoint(x: inset.maxX, y: inset.minY))
        cg.strokePath()

        UIColor.black.withAlphaComponent(0.10).setStroke()
        cg.move(to: CGPoint(x: inset.maxX, y: inset.minY))
        cg.addLine(to: CGPoint(x: inset.maxX, y: inset.maxY))
        cg.addLine(to: CGPoint(x: inset.minX, y: inset.maxY))
        cg.strokePath()
        cg.restoreGState()
    }

    // MARK: - 6x6 Glossy Corner Yards & Deep 3D Recessed Circular Wells

    private static func drawLudoStarCornerYard(
        seat: Seat,
        originCol: Int,
        originRow: Int,
        tile: CGFloat,
        alpha: CGFloat,
        gridLine: UIColor,
        colorSpace: CGColorSpace,
        context cg: CGContext
    ) {
        let yardRect = CGRect(
            x: CGFloat(originCol) * tile,
            y: CGFloat(originRow) * tile,
            width: 6.0 * tile,
            height: 6.0 * tile
        )

        // Rich axial gradient across the 6x6 corner yard
        cg.saveGState()
        cg.clip(to: yardRect)
        let (topC, botC) = glossySeatGradientColors(for: seat, alpha: alpha)
        if let grad = CGGradient(
            colorsSpace: colorSpace,
            colors: [topC.cgColor, botC.cgColor] as CFArray,
            locations: [0.0, 1.0]
        ) {
            cg.drawLinearGradient(
                grad,
                start: CGPoint(x: yardRect.minX, y: yardRect.minY),
                end: CGPoint(x: yardRect.maxX, y: yardRect.maxY),
                options: []
            )
        }
        // Subtle outer yard bevel frame
        UIColor.white.withAlphaComponent(0.26).setStroke()
        cg.setLineWidth(5.0)
        cg.stroke(yardRect.insetBy(dx: 4, dy: 4))
        cg.restoreGState()

        // Rounded darker inner courtyard panel with recessed lip
        let innerInset = tile * 0.66
        let innerRect = yardRect.insetBy(dx: innerInset, dy: innerInset)
        let cornerR = tile * 0.54
        let innerPath = UIBezierPath(roundedRect: innerRect, cornerRadius: cornerR)

        UIColor.white.withAlphaComponent(0.22).setFill()
        UIBezierPath(roundedRect: innerRect.offsetBy(dx: 0, dy: 3.5), cornerRadius: cornerR).fill()

        RoyalTokens.yardInnerUIColor(for: seat).withAlphaComponent(min(1.0, alpha + 0.05)).setFill()
        innerPath.fill()

        UIColor.black.withAlphaComponent(0.25).setStroke()
        innerPath.lineWidth = 4.5
        innerPath.stroke()

        // 4 Deep 3D recessed circular token wells at exact BoardMath.baseSlotNormalized positions
        let wellBaseColor = RoyalTokens.yardWellUIColor(for: seat)
        let wellRadius = tile * 0.50

        for slotIdx in 0..<4 {
            let norm = BoardMath.baseSlotNormalized(for: seat, slotIndex: slotIdx)
            let center = CGPoint(x: norm.u * textureSize, y: norm.v * textureSize)
            let circleRect = CGRect(
                x: center.x - wellRadius,
                y: center.y - wellRadius,
                width: wellRadius * 2,
                height: wellRadius * 2
            )

            // Bottom rim light catch
            UIColor.white.withAlphaComponent(0.28).setFill()
            cg.fillEllipse(in: circleRect.offsetBy(dx: 0, dy: 3.8))

            // Concave radial well gradient
            cg.saveGState()
            cg.addEllipse(in: circleRect)
            cg.clip()
            let darkCore = UIColor.black.withAlphaComponent(0.50)
            wellBaseColor.setFill()
            cg.fill(circleRect)
            if let wellGrad = CGGradient(
                colorsSpace: colorSpace,
                colors: [darkCore.cgColor, UIColor.clear.cgColor] as CFArray,
                locations: [0.0, 1.0]
            ) {
                cg.drawRadialGradient(
                    wellGrad,
                    startCenter: CGPoint(x: center.x, y: center.y - wellRadius * 0.35),
                    startRadius: 2,
                    endCenter: center,
                    endRadius: wellRadius * 1.1,
                    options: []
                )
            }

            // Upper inner shadow crescent
            UIColor.black.withAlphaComponent(0.38).setStroke()
            cg.setLineWidth(7.0)
            cg.strokeEllipse(in: circleRect.offsetBy(dx: 0, dy: 3.5))
            cg.restoreGState()

            // Crisp metallic gold-tinted inner socket hairline
            UIColor(red: 1.0, green: 0.88, blue: 0.52, alpha: 0.26).setStroke()
            cg.setLineWidth(2.4)
            cg.strokeEllipse(in: circleRect.insetBy(dx: 1.5, dy: 1.5))
        }

        gridLine.setStroke()
        cg.setLineWidth(4.2)
        cg.stroke(yardRect)
    }

    // MARK: - 3D-Beveled Center Home Pinwheel with Gold Dividers

    private static func drawLudoStarCenterHome(
        tile: CGFloat,
        isClassic: Bool,
        gridLine: UIColor,
        colorSpace: CGColorSpace,
        context cg: CGContext
    ) {
        let x0 = 6.0 * tile
        let y0 = 6.0 * tile
        let x1 = 9.0 * tile
        let y1 = 9.0 * tile
        let cx = 7.5 * tile
        let cy = 7.5 * tile
        let apex = CGPoint(x: cx, y: cy)

        let triangles: [(Seat, CGPoint, CGPoint)] = [
            (.red, CGPoint(x: x0, y: y1), CGPoint(x: x1, y: y1)),    // Bottom
            (.green, CGPoint(x: x0, y: y0), CGPoint(x: x0, y: y1)),  // Left
            (.yellow, CGPoint(x: x0, y: y0), CGPoint(x: x1, y: y0)), // Top
            (.blue, CGPoint(x: x1, y: y0), CGPoint(x: x1, y: y1))    // Right
        ]

        for (seat, p1, p2) in triangles {
            let midBase = CGPoint(x: (p1.x + p2.x) * 0.5, y: (p1.y + p2.y) * 0.5)
            let (lightC, darkC) = glossySeatGradientColors(for: seat, alpha: 1.0)

            // Two-facet 3D pyramid shading per Home triangle
            cg.saveGState()
            cg.beginPath()
            cg.move(to: p1)
            cg.addLine(to: midBase)
            cg.addLine(to: apex)
            cg.closePath()
            lightC.setFill()
            cg.fillPath()

            cg.beginPath()
            cg.move(to: midBase)
            cg.addLine(to: p2)
            cg.addLine(to: apex)
            cg.closePath()
            darkC.setFill()
            cg.fillPath()

            // Subtle facet ridge highlight from base midpoint to apex
            UIColor.white.withAlphaComponent(0.22).setStroke()
            cg.setLineWidth(2.0)
            cg.move(to: midBase)
            cg.addLine(to: apex)
            cg.strokePath()
            cg.restoreGState()
        }

        // Burnished gold diagonal dividers & beveled pinwheel border
        let goldOuter = UIColor(red: 0.52, green: 0.34, blue: 0.08, alpha: 0.92)
        let goldHighlight = UIColor(red: 0.99, green: 0.85, blue: 0.36, alpha: 0.96)

        for (width, strokeColor) in [(7.0 as CGFloat, goldOuter), (3.2 as CGFloat, goldHighlight)] {
            strokeColor.setStroke()
            cg.setLineWidth(width)
            cg.setLineCap(.round)
            cg.move(to: CGPoint(x: x0, y: y0))
            cg.addLine(to: CGPoint(x: x1, y: y1))
            cg.move(to: CGPoint(x: x1, y: y0))
            cg.addLine(to: CGPoint(x: x0, y: y1))
            cg.strokePath()
        }

        gridLine.setStroke()
        cg.setLineWidth(4.5)
        cg.stroke(CGRect(x: x0, y: y0, width: 3.0 * tile, height: 3.0 * tile))
        goldHighlight.withAlphaComponent(0.75).setStroke()
        cg.setLineWidth(2.2)
        cg.stroke(CGRect(x: x0, y: y0, width: 3.0 * tile, height: 3.0 * tile).insetBy(dx: 3, dy: 3))

        // Center apex crown medallion
        if let crown = UIImage(named: "crown_emblem") {
            let emblemSize = isClassic ? tile * 0.68 : tile * 0.88
            let emblemRect = CGRect(
                x: cx - emblemSize * 0.5,
                y: cy - emblemSize * 0.5,
                width: emblemSize,
                height: emblemSize
            )
            crown.draw(in: emblemRect, blendMode: .normal, alpha: isClassic ? 0.92 : 0.96)
        }
    }

    // MARK: - Faceted 5-Point Safe Stars, Multi-Meridian Globes, Entry Arrows & Capture-Gate Badges

    private static func drawFacetedSafeStar(
        in tileRect: CGRect,
        lightColor: UIColor,
        darkColor: UIColor,
        context cg: CGContext
    ) {
        let cx = tileRect.midX
        let cy = tileRect.midY
        let center = CGPoint(x: cx, y: cy)
        let outerR = tileRect.width * 0.33
        let innerR = tileRect.width * 0.145
        let points = 5

        var vertices: [CGPoint] = []
        for i in 0..<(points * 2) {
            let angle = (CGFloat(i) * .pi / CGFloat(points)) - (.pi / 2.0)
            let r = (i % 2 == 0) ? outerR : innerR
            vertices.append(CGPoint(x: cx + cos(angle) * r, y: cy + sin(angle) * r))
        }

        cg.saveGState()
        for i in 0..<(points * 2) {
            let pA = vertices[i]
            let pB = vertices[(i + 1) % (points * 2)]
            cg.beginPath()
            cg.move(to: center)
            cg.addLine(to: pA)
            cg.addLine(to: pB)
            cg.closePath()
            ((i % 2 == 0) ? lightColor : darkColor).setFill()
            cg.fillPath()
        }

        UIColor.white.withAlphaComponent(0.32).setStroke()
        cg.setLineWidth(1.6)
        let outline = UIBezierPath()
        for (idx, pt) in vertices.enumerated() {
            if idx == 0 { outline.move(to: pt) } else { outline.addLine(to: pt) }
        }
        outline.close()
        outline.stroke()
        cg.restoreGState()
    }

    private static func drawMultiMeridianGlobeIcon(in tileRect: CGRect, context cg: CGContext) {
        let cx = tileRect.midX
        let cy = tileRect.midY
        let r = tileRect.width * 0.30
        let circle = CGRect(x: cx - r, y: cy - r, width: r * 2, height: r * 2)

        cg.saveGState()
        // Soft inner white halo + dark crisp vector globe grid
        UIColor.white.withAlphaComponent(0.18).setFill()
        cg.fillEllipse(in: circle)

        let strokeTint = UIColor.black.withAlphaComponent(0.34)
        strokeTint.setStroke()
        cg.setLineWidth(3.0)
        cg.strokeEllipse(in: circle)

        // Two longitude meridians + prime meridian
        cg.strokeEllipse(in: CGRect(x: cx - r * 0.62, y: cy - r, width: r * 1.24, height: r * 2))
        cg.strokeEllipse(in: CGRect(x: cx - r * 0.28, y: cy - r, width: r * 0.56, height: r * 2))
        cg.move(to: CGPoint(x: cx, y: cy - r))
        cg.addLine(to: CGPoint(x: cx, y: cy + r))

        // Equator + tropics latitude parallels
        cg.move(to: CGPoint(x: cx - r, y: cy))
        cg.addLine(to: CGPoint(x: cx + r, y: cy))
        let latOffset = r * 0.48
        let latHalfChord = sqrt(max(0, r * r - latOffset * latOffset))
        cg.move(to: CGPoint(x: cx - latHalfChord, y: cy - latOffset))
        cg.addLine(to: CGPoint(x: cx + latHalfChord, y: cy - latOffset))
        cg.move(to: CGPoint(x: cx - latHalfChord, y: cy + latOffset))
        cg.addLine(to: CGPoint(x: cx + latHalfChord, y: cy + latOffset))
        cg.strokePath()

        UIColor.white.withAlphaComponent(0.38).setStroke()
        cg.setLineWidth(1.6)
        cg.strokeEllipse(in: circle.insetBy(dx: -1.5, dy: -1.5))
        cg.restoreGState()
    }

    private static func drawHomeTurnEntryArrow(for seat: Seat, in tileRect: CGRect, context cg: CGContext) {
        let cx = tileRect.midX
        let cy = tileRect.midY
        let arm = tileRect.width * 0.23
        let angle: CGFloat = switch seat {
        case .red: -.pi * 0.5    // Up into col 7
        case .green: 0.0         // Right into row 7
        case .yellow: .pi * 0.5  // Down into col 7
        case .blue: .pi          // Left into row 7
        }

        cg.saveGState()
        cg.translateBy(x: cx, y: cy)
        cg.rotate(by: angle)

        let arrow = UIBezierPath()
        arrow.move(to: CGPoint(x: arm, y: 0))
        arrow.addLine(to: CGPoint(x: -arm * 0.2, y: -arm * 0.78))
        arrow.addLine(to: CGPoint(x: -arm * 0.2, y: -arm * 0.32))
        arrow.addLine(to: CGPoint(x: -arm * 0.95, y: -arm * 0.32))
        arrow.addLine(to: CGPoint(x: -arm * 0.95, y: arm * 0.32))
        arrow.addLine(to: CGPoint(x: -arm * 0.2, y: arm * 0.32))
        arrow.addLine(to: CGPoint(x: -arm * 0.2, y: arm * 0.78))
        arrow.close()

        RoyalTokens.uiColor(for: seat).setFill()
        arrow.fill()
        UIColor.black.withAlphaComponent(0.35).setStroke()
        arrow.lineWidth = 2.2
        arrow.stroke()
        cg.restoreGState()
    }

    private static func drawCaptureGateBadge(unlocked: Bool, in tileRect: CGRect, context cg: CGContext) {
        let cx = tileRect.midX
        let cy = tileRect.midY
        let r = tileRect.width * 0.26
        let badgeRect = CGRect(x: cx - r, y: cy - r, width: r * 2, height: r * 2)

        cg.saveGState()
        let bgColor = unlocked
            ? UIColor(red: 0.10, green: 0.42, blue: 0.18, alpha: 0.88)
            : UIColor(red: 0.16, green: 0.12, blue: 0.18, alpha: 0.86)
        bgColor.setFill()
        cg.fillEllipse(in: badgeRect)

        let rimColor = unlocked
            ? UIColor(red: 0.56, green: 0.98, blue: 0.62, alpha: 0.95)
            : UIColor(red: 0.98, green: 0.78, blue: 0.26, alpha: 0.95)
        rimColor.setStroke()
        cg.setLineWidth(2.6)
        cg.strokeEllipse(in: badgeRect)

        if unlocked {
            // Crisp vector Crossed Swords icon (Gate Unlocked)
            UIColor.white.setStroke()
            cg.setLineWidth(3.2)
            cg.setLineCap(.round)
            let s = r * 0.52
            cg.move(to: CGPoint(x: cx - s, y: cy + s))
            cg.addLine(to: CGPoint(x: cx + s, y: cy - s))
            cg.move(to: CGPoint(x: cx + s, y: cy + s))
            cg.addLine(to: CGPoint(x: cx - s, y: cy - s))
            // Crossguards
            cg.move(to: CGPoint(x: cx - s * 0.75, y: cy + s * 0.18))
            cg.addLine(to: CGPoint(x: cx - s * 0.18, y: cy + s * 0.75))
            cg.move(to: CGPoint(x: cx + s * 0.75, y: cy + s * 0.18))
            cg.addLine(to: CGPoint(x: cx + s * 0.18, y: cy + s * 0.75))
            cg.strokePath()
        } else {
            // Crisp vector Padlock icon (Gate Locked: requires >= 1 capture)
            let bodyW = r * 0.86
            let bodyH = r * 0.68
            let bodyRect = CGRect(x: cx - bodyW * 0.5, y: cy - bodyH * 0.18, width: bodyW, height: bodyH)
            let shackleR = bodyW * 0.30

            UIColor(red: 0.98, green: 0.82, blue: 0.30, alpha: 1.0).setStroke()
            cg.setLineWidth(3.2)
            cg.addArc(
                center: CGPoint(x: cx, y: bodyRect.minY),
                radius: shackleR,
                startAngle: .pi,
                endAngle: 0,
                clockwise: false
            )
            cg.strokePath()

            UIColor(red: 0.98, green: 0.80, blue: 0.24, alpha: 1.0).setFill()
            UIBezierPath(roundedRect: bodyRect, cornerRadius: 4).fill()
            UIColor.black.withAlphaComponent(0.65).setFill()
            cg.fillEllipse(in: CGRect(x: cx - 2.6, y: bodyRect.midY - 2.6, width: 5.2, height: 5.2))
        }
        cg.restoreGState()
    }

    // MARK: - Cross-Arm Arrow Mode Bridges (`6->16`, `19->29`, `32->42`, `45->3`)

    private static func drawArrowModeShortcuts(tile: CGFloat, context cg: CGContext) {
        for shortcut in BoardMath.arrowShortcuts {
            let tailCoord = BoardMath.outerTrackCoords[shortcut.tailGlobal]
            let headCoord = BoardMath.outerTrackCoords[shortcut.headGlobal]
            let p0 = CGPoint(x: (CGFloat(tailCoord.col) + 0.5) * tile, y: (CGFloat(tailCoord.row) + 0.5) * tile)
            let p1 = CGPoint(x: (CGFloat(headCoord.col) + 0.5) * tile, y: (CGFloat(headCoord.row) + 0.5) * tile)

            let dx = p1.x - p0.x
            let dy = p1.y - p0.y
            let len = hypot(dx, dy)
            guard len > 1 else { continue }
            let ux = dx / len
            let uy = dy / len
            let angle = atan2(dy, dx)

            let startPt = CGPoint(x: p0.x + ux * tile * 0.16, y: p0.y + uy * tile * 0.16)
            let tipPt = CGPoint(x: p1.x - ux * tile * 0.14, y: p1.y - uy * tile * 0.14)
            let shaftEnd = CGPoint(x: tipPt.x - ux * tile * 0.26, y: tipPt.y - uy * tile * 0.26)

            let accent = RoyalTokens.uiColor(for: shortcut.ownerSeat)

            cg.saveGState()
            // Tail launch circle pad
            accent.withAlphaComponent(0.26).setFill()
            let padR = tile * 0.24
            cg.fillEllipse(in: CGRect(x: p0.x - padR, y: p0.y - padR, width: padR * 2, height: padR * 2))
            accent.withAlphaComponent(0.85).setStroke()
            cg.setLineWidth(3.0)
            cg.strokeEllipse(in: CGRect(x: p0.x - padR, y: p0.y - padR, width: padR * 2, height: padR * 2))

            // Outlined glowing bridge shaft across the 3-column arm
            UIColor.black.withAlphaComponent(0.42).setStroke()
            cg.setLineWidth(tile * 0.17)
            cg.setLineCap(.round)
            cg.move(to: startPt)
            cg.addLine(to: shaftEnd)
            cg.strokePath()

            accent.withAlphaComponent(0.92).setStroke()
            cg.setLineWidth(tile * 0.115)
            cg.move(to: startPt)
            cg.addLine(to: shaftEnd)
            cg.strokePath()

            UIColor(red: 1.0, green: 0.92, blue: 0.55, alpha: 0.85).setStroke()
            cg.setLineWidth(tile * 0.038)
            cg.move(to: startPt)
            cg.addLine(to: shaftEnd)
            cg.strokePath()

            // Crisp arrowhead on `headGlobal`
            cg.translateBy(x: tipPt.x, y: tipPt.y)
            cg.rotate(by: angle)
            let headW = tile * 0.30
            let headL = tile * 0.32
            let headPath = UIBezierPath()
            headPath.move(to: .zero)
            headPath.addLine(to: CGPoint(x: -headL, y: -headW * 0.55))
            headPath.addLine(to: CGPoint(x: -headL * 0.78, y: 0))
            headPath.addLine(to: CGPoint(x: -headL, y: headW * 0.55))
            headPath.close()

            accent.setFill()
            headPath.fill()
            UIColor(red: 1.0, green: 0.88, blue: 0.38, alpha: 0.95).setStroke()
            headPath.lineWidth = 2.8
            headPath.stroke()
            cg.restoreGState()
        }
    }
}
