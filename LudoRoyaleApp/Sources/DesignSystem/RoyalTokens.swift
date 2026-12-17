import SwiftUI
import LudoCore

/// Centralized Royal Navy & Burnished Gold design tokens (4/8pt grid, concentric radii, accessible contrast).
enum RoyalTokens {
    // MARK: - Surface Palette
    static let midnightBackdrop = Color(red: 0.04, green: 0.07, blue: 0.14)
    static let navyElevated = Color(red: 0.08, green: 0.13, blue: 0.24)
    static let navyCard = Color(red: 0.11, green: 0.17, blue: 0.30)
    static let navyCardSecondary = Color(red: 0.09, green: 0.14, blue: 0.25)
    static let burnishedGold = Color(red: 0.90, green: 0.72, blue: 0.30)
    static let softGold = Color(red: 0.96, green: 0.85, blue: 0.56)
    static let champagneText = Color(red: 0.97, green: 0.95, blue: 0.90)
    static let subtleRim = Color(red: 0.90, green: 0.72, blue: 0.30).opacity(0.28)
    static let warningAmber = Color(red: 0.98, green: 0.70, blue: 0.22)
    static let dangerCrimson = Color(red: 0.90, green: 0.28, blue: 0.30)
    static let successEmerald = Color(red: 0.24, green: 0.78, blue: 0.48)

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
        static let card: CGFloat = 20
        static let hero: CGFloat = 24
    }

    // MARK: - Jewel Team Colors
    static func color(for seat: Seat) -> Color {
        switch seat {
        case .red: return Color(red: 0.86, green: 0.18, blue: 0.24)
        case .green: return Color(red: 0.15, green: 0.68, blue: 0.36)
        case .yellow: return Color(red: 0.92, green: 0.72, blue: 0.14)
        case .blue: return Color(red: 0.16, green: 0.48, blue: 0.88)
        }
    }

    static func uiColor(for seat: Seat) -> UIColor {
        switch seat {
        case .red: return UIColor(red: 0.84, green: 0.16, blue: 0.22, alpha: 1.0)
        case .green: return UIColor(red: 0.14, green: 0.64, blue: 0.34, alpha: 1.0)
        case .yellow: return UIColor(red: 0.90, green: 0.68, blue: 0.12, alpha: 1.0)
        case .blue: return UIColor(red: 0.14, green: 0.45, blue: 0.86, alpha: 1.0)
        }
    }

    static func symbolName(for seat: Seat) -> String {
        switch seat {
        case .red: return "flame.fill"
        case .green: return "leaf.fill"
        case .yellow: return "sun.max.fill"
        case .blue: return "drop.fill"
        }
    }
}
