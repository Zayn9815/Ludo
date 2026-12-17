import SwiftUI
import UIKit
import LudoCore

/// Authentic Ludo Star color palette, plum damask tabletop tokens, and 4/8pt layout constants.
enum RoyalTokens {
    // MARK: - Ludo Star In-Game Plum Damask Palette (IMG_1406, IMG_1409–IMG_1412)
    static let plumCenter = Color(red: 0.24, green: 0.12, blue: 0.25)
    static let plumMid = Color(red: 0.17, green: 0.08, blue: 0.18)
    static let plumEdge = Color(red: 0.10, green: 0.04, blue: 0.11)

    // Retained semantic tokens used across Vault, Settings, Logs, and Director Panel
    static let midnightBackdrop = Color(red: 0.13, green: 0.06, blue: 0.14)
    static let navyElevated = Color(red: 0.19, green: 0.10, blue: 0.21)
    static let navyCard = Color(red: 0.24, green: 0.13, blue: 0.26)
    static let navyCardSecondary = Color(red: 0.18, green: 0.09, blue: 0.20)
    static let burnishedGold = Color(red: 0.96, green: 0.78, blue: 0.24)
    static let softGold = Color(red: 0.99, green: 0.88, blue: 0.52)
    static let champagneText = Color(red: 0.99, green: 0.98, blue: 0.96)
    static let subtleRim = Color(red: 0.96, green: 0.78, blue: 0.24).opacity(0.32)
    static let warningAmber = Color(red: 0.98, green: 0.72, blue: 0.20)
    static let dangerCrimson = Color(red: 0.94, green: 0.24, blue: 0.22)
    static let successEmerald = Color(red: 0.18, green: 0.80, blue: 0.36)

    // MARK: - Ludo Star "PLAY OFFLINE" Olive-Emerald Setup Palette (IMG_1407, IMG_1408)
    static let offlineBgTop = Color(red: 0.52, green: 0.73, blue: 0.22)
    static let offlineBgBottom = Color(red: 0.22, green: 0.52, blue: 0.22)
    static let offlineHeaderPlaque = Color(red: 0.42, green: 0.58, blue: 0.18)
    static let offlineCardFill = Color(red: 0.26, green: 0.47, blue: 0.20)
    static let offlineInputFill = Color(red: 0.19, green: 0.35, blue: 0.14)
    static let offlineCheckboxFill = Color(red: 0.38, green: 0.05, blue: 0.44)
    static let startButtonTop = Color(red: 0.18, green: 0.92, blue: 0.14)
    static let startButtonBottom = Color(red: 0.04, green: 0.68, blue: 0.08)

    // MARK: - Board Wood Bezel
    static let boardWoodOuter = Color(red: 0.50, green: 0.31, blue: 0.18)
    static let boardWoodShadow = Color(red: 0.30, green: 0.17, blue: 0.09)

    // MARK: - 4/8pt Spacing Grid
    enum Spacing {
        static let xs: CGFloat = 4
        static let sm: CGFloat = 8
        static let md: CGFloat = 12
        static let lg: CGFloat = 16
        static let xl: CGFloat = 20
        static let xxl: CGFloat = 24
        static let section: CGFloat = 32
    }

    // MARK: - Concentric Corner Radii
    enum Radius {
        static let chip: CGFloat = 10
        static let inner: CGFloat = 14
        static let card: CGFloat = 18
        static let hero: CGFloat = 24
    }

    // MARK: - Authentic Ludo Star Vibrant Seat Colors
    static func color(for seat: Seat) -> Color {
        switch seat {
        case .red: return Color(red: 0.94, green: 0.21, blue: 0.16)    // #F03629
        case .green: return Color(red: 0.13, green: 0.70, blue: 0.30)  // #21B24C
        case .yellow: return Color(red: 1.00, green: 0.82, blue: 0.10) // #FFD11A
        case .blue: return Color(red: 0.08, green: 0.52, blue: 0.93)   // #1485EE
        }
    }

    static func uiColor(for seat: Seat) -> UIColor {
        switch seat {
        case .red: return UIColor(red: 0.94, green: 0.21, blue: 0.16, alpha: 1.0)
        case .green: return UIColor(red: 0.13, green: 0.70, blue: 0.30, alpha: 1.0)
        case .yellow: return UIColor(red: 1.00, green: 0.82, blue: 0.10, alpha: 1.0)
        case .blue: return UIColor(red: 0.08, green: 0.52, blue: 0.93, alpha: 1.0)
        }
    }

    /// Inner darker rounded-square yard color matching IMG_1409.
    static func yardInnerUIColor(for seat: Seat) -> UIColor {
        switch seat {
        case .red: return UIColor(red: 0.72, green: 0.20, blue: 0.15, alpha: 1.0)
        case .green: return UIColor(red: 0.12, green: 0.55, blue: 0.26, alpha: 1.0)
        case .yellow: return UIColor(red: 0.77, green: 0.61, blue: 0.09, alpha: 1.0)
        case .blue: return UIColor(red: 0.11, green: 0.41, blue: 0.73, alpha: 1.0)
        }
    }

    /// Deep recessed circular well color inside each Base Yard matching IMG_1406 & IMG_1410.
    static func yardWellUIColor(for seat: Seat) -> UIColor {
        switch seat {
        case .red: return UIColor(red: 0.49, green: 0.12, blue: 0.09, alpha: 1.0)
        case .green: return UIColor(red: 0.07, green: 0.37, blue: 0.17, alpha: 1.0)
        case .yellow: return UIColor(red: 0.56, green: 0.43, blue: 0.05, alpha: 1.0)
        case .blue: return UIColor(red: 0.06, green: 0.28, blue: 0.51, alpha: 1.0)
        }
    }

    static func symbolName(for seat: Seat) -> String {
        switch seat {
        case .red: return "crown.fill"
        case .green: return "crown.fill"
        case .yellow: return "crown.fill"
        case .blue: return "crown.fill"
        }
    }
}

// MARK: - Reusable Ludo Star Visual Components

/// Authentic Ludo Star repeating royal plum damask wallpaper background (IMG_1406, IMG_1409–IMG_1412).
struct LudoStarDamaskBackground: View {
    var body: some View {
        ZStack {
            RadialGradient(
                colors: [RoyalTokens.plumCenter, RoyalTokens.plumMid, RoyalTokens.plumEdge],
                center: .center,
                startRadius: 40,
                endRadius: 520
            )
            .ignoresSafeArea()

            Canvas { context, size in
                let step: CGFloat = 54
                let cols = Int(ceil(size.width / step)) + 1
                let rows = Int(ceil(size.height / step)) + 1
                let strokeStyle = StrokeStyle(lineWidth: 1.1, lineCap: .round)

                for r in 0..<rows {
                    for c in 0..<cols {
                        let stagger: CGFloat = (r % 2 == 0) ? 0 : (step * 0.5)
                        let cx = CGFloat(c) * step + stagger
                        let cy = CGFloat(r) * step

                        // Subtle Ludo Star circular crown medallion motif
                        let ringRect = CGRect(x: cx - 15, y: cy - 15, width: 30, height: 30)
                        context.stroke(
                            Path(ellipseIn: ringRect),
                            with: .color(Color.white.opacity(0.032)),
                            style: strokeStyle
                        )

                        var crown = Path()
                        crown.move(to: CGPoint(x: cx - 7, y: cy + 4))
                        crown.addLine(to: CGPoint(x: cx - 8, y: cy - 4))
                        crown.addLine(to: CGPoint(x: cx - 3, y: cy + 0.5))
                        crown.addLine(to: CGPoint(x: cx, y: cy - 6))
                        crown.addLine(to: CGPoint(x: cx + 3, y: cy + 0.5))
                        crown.addLine(to: CGPoint(x: cx + 8, y: cy - 4))
                        crown.addLine(to: CGPoint(x: cx + 7, y: cy + 4))
                        crown.closeSubpath()
                        context.fill(crown, with: .color(Color.white.opacity(0.028)))
                    }
                }
            }
            .ignoresSafeArea()
            .allowsHitTesting(false)
        }
    }
}

/// Iconic Ludo Star glossy gold-rimmed circular crown token badge (used in Play Offline rows, Vault, & Victory).
struct LudoStarCrownTokenBadge: View {
    let seat: Seat
    var size: CGFloat = 36

    var body: some View {
        ZStack {
            // Outer 3D metallic gold rim
            Circle()
                .fill(
                    LinearGradient(
                        colors: [
                            Color(red: 1.0, green: 0.90, blue: 0.44),
                            Color(red: 0.82, green: 0.56, blue: 0.10)
                        ],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                )

            // Crisp white inner ring
            Circle()
                .fill(Color.white)
                .padding(size * 0.12)

            // Vibrant colored enamel center
            Circle()
                .fill(RoyalTokens.color(for: seat))
                .padding(size * 0.21)

            // White crown emblem
            Image(systemName: "crown.fill")
                .font(.system(size: size * 0.30, weight: .bold))
                .foregroundStyle(.white)
        }
        .frame(width: size, height: size)
        .shadow(color: .black.opacity(0.35), radius: 2, x: 0, y: 2)
    }
}

/// Ludo Star rounded-square 3D beveled top-left HUD icon button (Exit door, Settings gear, Logs).
struct LudoStarTopSquareButton: View {
    let systemName: String
    var badgeAlert: Bool = false
    let accessibilityTitle: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            ZStack(alignment: .topTrailing) {
                ZStack {
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .fill(
                            LinearGradient(
                                colors: [
                                    Color(red: 0.38, green: 0.32, blue: 0.39),
                                    Color(red: 0.26, green: 0.21, blue: 0.27)
                                ],
                                startPoint: .top,
                                endPoint: .bottom
                            )
                        )
                        .overlay(
                            RoundedRectangle(cornerRadius: 10, style: .continuous)
                                .strokeBorder(Color.white.opacity(0.18), lineWidth: 1)
                        )
                        .shadow(color: .black.opacity(0.45), radius: 2, x: 0, y: 2)

                    Image(systemName: systemName)
                        .font(.system(size: 20, weight: .bold))
                        .foregroundStyle(.white)
                }
                .frame(width: 44, height: 44)

                if badgeAlert {
                    Circle()
                        .fill(RoyalTokens.dangerCrimson)
                        .frame(width: 12, height: 12)
                        .overlay(Circle().stroke(Color.white, lineWidth: 1.5))
                        .offset(x: 3, y: -3)
                }
            }
        }
        .buttonStyle(.plain)
        .accessibilityLabel(accessibilityTitle)
    }
}
