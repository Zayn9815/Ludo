import SwiftUI
import UIKit
import LudoCore

/// Thin compatibility bridge mapping legacy `RoyalTokens` references in Settings/Diagnostics/3D
/// straight onto the brand-new Royal Plum-Magenta & Molten-Gold `ArcadePalette`.
enum RoyalTokens {
    static let plumCenter = ArcadePalette.plumMagenta
    static let plumMid = ArcadePalette.plumMid
    static let plumEdge = ArcadePalette.plumDeepest

    static let midnightBackdrop = ArcadePalette.plumDeepest
    static let navyElevated = ArcadePalette.plumElevated
    static let navyCard = ArcadePalette.plumCard
    static let navyCardSecondary = ArcadePalette.plumHudBar
    static let burnishedGold = ArcadePalette.goldBright
    static let softGold = ArcadePalette.goldLight
    static let champagneText = ArcadePalette.champagneText
    static let subtleRim = ArcadePalette.subtleRim
    static let warningAmber = ArcadePalette.goldRich
    static let dangerCrimson = ArcadePalette.rubyButton.top
    static let successEmerald = ArcadePalette.emeraldButton.top

    static let offlineBgTop = Color(red: 0.48, green: 0.14, blue: 0.44)
    static let offlineBgBottom = ArcadePalette.plumDeepest
    static let offlineHeaderPlaque = ArcadePalette.plumElevated
    static let offlineCardFill = ArcadePalette.plumCard
    static let offlineInputFill = ArcadePalette.plumDeepest
    static let offlineCheckboxFill = ArcadePalette.plumMagenta
    static let startButtonTop = ArcadePalette.emeraldButton.top
    static let startButtonBottom = ArcadePalette.emeraldButton.bottom

    // Warm carved honey-teak wood frame matching reference `_boards_atlas.png`
    static let boardWoodOuter = Color(red: 0.68, green: 0.42, blue: 0.21)
    static let boardWoodShadow = Color(red: 0.36, green: 0.19, blue: 0.08)

    enum Spacing {
        static let xs: CGFloat = 4
        static let sm: CGFloat = 8
        static let md: CGFloat = 12
        static let lg: CGFloat = 16
        static let xl: CGFloat = 20
        static let xxl: CGFloat = 24
        static let section: CGFloat = 32
    }

    enum Radius {
        static let chip: CGFloat = 10
        static let inner: CGFloat = 14
        static let card: CGFloat = 18
        static let hero: CGFloat = 24
    }

    static func color(for seat: Seat) -> Color {
        ArcadePalette.seatColor(seat)
    }

    static func uiColor(for seat: Seat) -> UIColor {
        ArcadePalette.seatUIColor(seat)
    }

    static func yardInnerUIColor(for seat: Seat) -> UIColor {
        switch seat {
        case .red:    return UIColor(red: 0.72, green: 0.16, blue: 0.14, alpha: 1.0)
        case .green:  return UIColor(red: 0.10, green: 0.54, blue: 0.22, alpha: 1.0)
        case .yellow: return UIColor(red: 0.80, green: 0.61, blue: 0.07, alpha: 1.0)
        case .blue:   return UIColor(red: 0.08, green: 0.39, blue: 0.74, alpha: 1.0)
        }
    }

    static func yardWellUIColor(for seat: Seat) -> UIColor {
        switch seat {
        case .red:    return UIColor(red: 0.48, green: 0.09, blue: 0.08, alpha: 1.0)
        case .green:  return UIColor(red: 0.05, green: 0.35, blue: 0.14, alpha: 1.0)
        case .yellow: return UIColor(red: 0.58, green: 0.41, blue: 0.03, alpha: 1.0)
        case .blue:   return UIColor(red: 0.04, green: 0.24, blue: 0.50, alpha: 1.0)
        }
    }

    static func symbolName(for seat: Seat) -> String {
        "crown.fill"
    }
}
