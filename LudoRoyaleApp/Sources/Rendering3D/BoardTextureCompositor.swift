import Foundation
import UIKit
import CoreGraphics
import RealityKit
import LudoCore

/// Load-time 2048x2048 board texture compositor combining each theme's Nano Banana 3 surface artwork
/// with the mathematically exact CoreGraphics 15x15 Ludo grid derived directly from `BoardMath`.
/// Applied onto the 3D RealityKit board plane for guaranteed dead-center pawn landings and zero parallax drift.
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

            // 1. Draw Nano Banana 3 luxury material base surface
            if let baseImage = UIImage(named: theme.assetName) {
                baseImage.draw(in: rect)
            } else {
                UIColor(red: 0.08, green: 0.14, blue: 0.28, alpha: 1.0).setFill()
                cg.fill(rect)
            }

            let tile = textureSize / CGFloat(BoardMath.gridDimension)
            let isDarkSurface = (theme == .royalClassic || theme == .mahoganyClub || theme == .obsidianNeon)
            let tileFill = isDarkSurface
                ? UIColor(red: 0.96, green: 0.94, blue: 0.89, alpha: 0.82)
                : UIColor(red: 0.99, green: 0.98, blue: 0.95, alpha: 0.72)
            let gridStroke = isDarkSurface
                ? UIColor(red: 0.24, green: 0.19, blue: 0.12, alpha: 0.55)
                : UIColor(red: 0.30, green: 0.24, blue: 0.16, alpha: 0.50)
            let goldTrim = UIColor(red: 0.88, green: 0.70, blue: 0.28, alpha: 0.95)

            // 2. Draw the 52 outer-track tiles with exact 0-based BoardMath coordinates
            for (globalIdx, coord) in BoardMath.outerTrackCoords.enumerated() {
                let tileRect = CGRect(
                    x: CGFloat(coord.col) * tile,
                    y: CGFloat(coord.row) * tile,
                    width: tile,
                    height: tile
                )

                // Base luminous tile
                tileFill.setFill()
                cg.fill(tileRect)

                // Colored Start squares (0, 13, 26, 39)
                if let startSeat = Seat.allCases.first(where: { $0.startOffset == globalIdx }) {
                    RoyalTokens.uiColor(for: startSeat).withAlphaComponent(0.90).setFill()
                    cg.fill(tileRect.insetBy(dx: 3, dy: 3))
                    drawStartArrow(in: tileRect, for: startSeat, context: cg)
                }

                // Safe Star squares (8, 21, 34, 47)
                if BoardMath.isStarGlobalIndex(globalIdx) {
                    UIColor(red: 0.93, green: 0.84, blue: 0.58, alpha: 0.42).setFill()
                    cg.fill(tileRect.insetBy(dx: 3, dy: 3))
                    drawSafeStar(in: tileRect, strokeColor: UIColor(red: 0.56, green: 0.40, blue: 0.10, alpha: 0.92), fillColor: goldTrim, context: cg)
                }

                gridStroke.setStroke()
                cg.setLineWidth(3.0)
                cg.stroke(tileRect)
            }

            // 3. Draw the 4 Colored Home Stretch lanes (step 51...55)
            for seat in Seat.allCases {
                let seatColor = RoyalTokens.uiColor(for: seat)
                for coord in BoardMath.homeStretchCoords(for: seat) {
                    let tileRect = CGRect(
                        x: CGFloat(coord.col) * tile,
                        y: CGFloat(coord.row) * tile,
                        width: tile,
                        height: tile
                    )
                    seatColor.withAlphaComponent(0.88).setFill()
                    cg.fill(tileRect)

                    UIColor.white.withAlphaComponent(0.18).setStroke()
                    cg.setLineWidth(4.0)
                    cg.stroke(tileRect.insetBy(dx: 5, dy: 5))

                    gridStroke.setStroke()
                    cg.setLineWidth(3.0)
                    cg.stroke(tileRect)
                }
            }

            // 4. Draw the 4 ornate 6x6 Corner Base Yards with exact BoardMath pawn slots
            drawCornerYard(seat: .red, originCol: 0, originRow: 9, tile: tile, goldTrim: goldTrim, context: cg)
            drawCornerYard(seat: .green, originCol: 0, originRow: 0, tile: tile, goldTrim: goldTrim, context: cg)
            drawCornerYard(seat: .yellow, originCol: 9, originRow: 0, tile: tile, goldTrim: goldTrim, context: cg)
            drawCornerYard(seat: .blue, originCol: 9, originRow: 9, tile: tile, goldTrim: goldTrim, context: cg)

            // 5. Draw the 3x3 Center Home Crown Triangles + transparent Nano Banana 3 crown_emblem.png
            drawCenterHomeCrown(tile: tile, goldTrim: goldTrim, context: cg)

            // 6. Subtle outer burnished gold hairline frame
            goldTrim.setStroke()
            cg.setLineWidth(10.0)
            cg.stroke(rect.insetBy(dx: 5, dy: 5))
        }

        return image.cgImage
    }

    private static func drawCornerYard(
        seat: Seat,
        originCol: Int,
        originRow: Int,
        tile: CGFloat,
        goldTrim: UIColor,
        context cg: CGContext
    ) {
        let yardRect = CGRect(
            x: CGFloat(originCol) * tile,
            y: CGFloat(originRow) * tile,
            width: 6.0 * tile,
            height: 6.0 * tile
        )
        let teamColor = RoyalTokens.uiColor(for: seat)

        // Semi-translucent jewel bezel so the underlying luxury material subtly enriches the yard
        teamColor.withAlphaComponent(0.84).setFill()
        cg.fill(yardRect)

        // Gold outer yard border
        goldTrim.setStroke()
        cg.setLineWidth(8.0)
        cg.stroke(yardRect.insetBy(dx: 6, dy: 6))

        // Inner ivory recessed courtyard panel
        let innerPanel = yardRect.insetBy(dx: tile * 0.78, dy: tile * 0.78)
        let innerPath = UIBezierPath(roundedRect: innerPanel, cornerRadius: tile * 0.42)
        UIColor(red: 0.98, green: 0.96, blue: 0.92, alpha: 0.92).setFill()
        innerPath.fill()
        goldTrim.withAlphaComponent(0.85).setStroke()
        innerPath.lineWidth = 6.0
        innerPath.stroke()

        // 4 circular recessed pawn slots at the EXACT normalized coordinates from BoardMath
        let slotRadius = tile * 0.62
        for slotIdx in 0..<4 {
            let norm = BoardMath.baseSlotNormalized(for: seat, slotIndex: slotIdx)
            let center = CGPoint(x: norm.u * textureSize, y: norm.v * textureSize)
            let circleRect = CGRect(
                x: center.x - slotRadius,
                y: center.y - slotRadius,
                width: slotRadius * 2,
                height: slotRadius * 2
            )

            // Outer jewel ring
            teamColor.withAlphaComponent(0.22).setFill()
            cg.fillEllipse(in: circleRect)

            // Crisp colored inner bezel
            teamColor.withAlphaComponent(0.92).setStroke()
            cg.setLineWidth(8.0)
            cg.strokeEllipse(in: circleRect.insetBy(dx: 6, dy: 6))

            // Subtle inner gold highlight
            goldTrim.withAlphaComponent(0.65).setStroke()
            cg.setLineWidth(3.0)
            cg.strokeEllipse(in: circleRect.insetBy(dx: 16, dy: 16))
        }
    }

    private static func drawCenterHomeCrown(tile: CGFloat, goldTrim: UIColor, context cg: CGContext) {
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
            RoyalTokens.uiColor(for: seat).withAlphaComponent(0.92).setFill()
            cg.fillPath()
        }

        // Diagonal golden dividers & frame
        goldTrim.setStroke()
        cg.setLineWidth(6.0)
        cg.move(to: CGPoint(x: x0, y: y0))
        cg.addLine(to: CGPoint(x: x1, y: y1))
        cg.move(to: CGPoint(x: x1, y: y0))
        cg.addLine(to: CGPoint(x: x0, y: y1))
        cg.strokePath()

        let centerBox = CGRect(x: x0, y: y0, width: 3.0 * tile, height: 3.0 * tile)
        cg.setLineWidth(8.0)
        cg.stroke(centerBox)

        // Subtle dark navy medallion behind the transparent Crown emblem for crisp contrast
        let medRadius = tile * 0.72
        let medRect = CGRect(x: cx - medRadius, y: cy - medRadius, width: medRadius * 2, height: medRadius * 2)
        UIColor(red: 0.06, green: 0.10, blue: 0.20, alpha: 0.90).setFill()
        cg.fillEllipse(in: medRect)
        goldTrim.setStroke()
        cg.setLineWidth(6.0)
        cg.strokeEllipse(in: medRect)

        // Overlay verified transparent Nano Banana 3 Crown Emblem
        if let crown = UIImage(named: "crown_emblem") {
            let emblemSize = tile * 1.12
            let emblemRect = CGRect(
                x: cx - emblemSize * 0.5,
                y: cy - emblemSize * 0.5,
                width: emblemSize,
                height: emblemSize
            )
            crown.draw(in: emblemRect)
        }
    }

    private static func drawSafeStar(
        in tileRect: CGRect,
        strokeColor: UIColor,
        fillColor: UIColor,
        context cg: CGContext
    ) {
        let cx = tileRect.midX
        let cy = tileRect.midY
        let outerR = tileRect.width * 0.36
        let innerR = tileRect.width * 0.16
        let points = 5

        let path = UIBezierPath()
        for i in 0..<(points * 2) {
            let angle = (CGFloat(i) * .pi / CGFloat(points)) - (.pi / 2.0)
            let r = (i % 2 == 0) ? outerR : innerR
            let pt = CGPoint(x: cx + cos(angle) * r, y: cy + sin(angle) * r)
            if i == 0 {
                path.move(to: pt)
            } else {
                path.addLine(to: pt)
            }
        }
        path.close()

        cg.saveGState()
        fillColor.setFill()
        path.fill()
        strokeColor.setStroke()
        path.lineWidth = 4.0
        path.stroke()
        cg.restoreGState()
    }

    private static func drawStartArrow(in tileRect: CGRect, for seat: Seat, context cg: CGContext) {
        let cx = tileRect.midX
        let cy = tileRect.midY
        let r = tileRect.width * 0.28

        let angle: CGFloat
        switch seat {
        case .red: angle = -.pi / 2.0     // Up
        case .green: angle = 0.0          // Right
        case .yellow: angle = .pi / 2.0   // Down
        case .blue: angle = .pi           // Left
        }

        cg.saveGState()
        cg.translateBy(x: cx, y: cy)
        cg.rotate(by: angle)

        let path = UIBezierPath()
        path.move(to: CGPoint(x: r, y: 0))
        path.addLine(to: CGPoint(x: -r * 0.65, y: -r * 0.72))
        path.addLine(to: CGPoint(x: -r * 0.25, y: 0))
        path.addLine(to: CGPoint(x: -r * 0.65, y: r * 0.72))
        path.close()

        UIColor.white.withAlphaComponent(0.92).setFill()
        path.fill()
        cg.restoreGState()
    }
}
