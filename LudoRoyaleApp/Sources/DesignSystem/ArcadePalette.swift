import SwiftUI
import UIKit
import LudoCore

/// Brand-new Royal Plum-Magenta & Molten-Gold Arcade design language matching the revamp reference atlases
/// (`lobby_revamp_hud_9slice`, `mutb_bet_card_gold`, `cta_9slice`, `lobby2`, `lobby3`).
/// Replaces the old dark-navy color palette completely while preserving clean symbol ergonomics.
enum ArcadePalette {
    // MARK: - Royal Plum / Magenta Velvet Canvas
    static let plumDeepest   = Color(red: 0.17, green: 0.03, blue: 0.20) // #2B0833
    static let plumBase      = Color(red: 0.28, green: 0.06, blue: 0.30) // #470F4D
    static let plumMid       = Color(red: 0.43, green: 0.10, blue: 0.37) // #6E1A5E
    static let plumMagenta   = Color(red: 0.58, green: 0.13, blue: 0.43) // #94216E
    static let plumCard      = Color(red: 0.24, green: 0.05, blue: 0.27) // #3D0D45
    static let plumElevated  = Color(red: 0.34, green: 0.08, blue: 0.35) // #571459
    static let plumHudBar    = Color(red: 0.31, green: 0.05, blue: 0.26) // #4F0D42
    static let plumHudEdge   = Color(red: 0.67, green: 0.24, blue: 0.61) // #AB3D9C

    // MARK: - Molten Gold & Royal Highlights
    static let goldLight     = Color(red: 1.00, green: 0.94, blue: 0.56) // #FFF08F
    static let goldBright    = Color(red: 1.00, green: 0.83, blue: 0.20) // #FFD433
    static let goldRich      = Color(red: 0.95, green: 0.66, blue: 0.09) // #F2A817
    static let goldDeep      = Color(red: 0.68, green: 0.37, blue: 0.03) // #AD5E08
    static let champagneText = Color(red: 1.00, green: 0.96, blue: 0.88)
    static let subtleRim     = Color(red: 0.84, green: 0.55, blue: 0.86).opacity(0.35)

    // MARK: - 3D Extruded Arcade Button Palettes (`cta_9slice`)
    struct ButtonRamp: Sendable {
        let top: Color
        let bottom: Color
        let lip: Color
        let border: Color
        let text: Color
    }

    static let emeraldButton = ButtonRamp(
        top: Color(red: 0.29, green: 0.87, blue: 0.34),
        bottom: Color(red: 0.13, green: 0.67, blue: 0.21),
        lip: Color(red: 0.06, green: 0.41, blue: 0.10),
        border: Color(red: 0.66, green: 0.98, blue: 0.62),
        text: .white
    )

    static let skyButton = ButtonRamp(
        top: Color(red: 0.16, green: 0.78, blue: 0.98),
        bottom: Color(red: 0.06, green: 0.48, blue: 0.84),
        lip: Color(red: 0.03, green: 0.27, blue: 0.54),
        border: Color(red: 0.60, green: 0.91, blue: 1.00),
        text: .white
    )

    static let rubyButton = ButtonRamp(
        top: Color(red: 0.95, green: 0.24, blue: 0.43),
        bottom: Color(red: 0.74, green: 0.08, blue: 0.28),
        lip: Color(red: 0.44, green: 0.03, blue: 0.16),
        border: Color(red: 1.00, green: 0.62, blue: 0.72),
        text: .white
    )

    static let amethystButton = ButtonRamp(
        top: Color(red: 0.72, green: 0.39, blue: 0.96),
        bottom: Color(red: 0.47, green: 0.17, blue: 0.74),
        lip: Color(red: 0.28, green: 0.08, blue: 0.47),
        border: Color(red: 0.88, green: 0.72, blue: 1.00),
        text: .white
    )

    static let goldButton = ButtonRamp(
        top: Color(red: 1.00, green: 0.89, blue: 0.28),
        bottom: Color(red: 0.95, green: 0.62, blue: 0.06),
        lip: Color(red: 0.62, green: 0.34, blue: 0.02),
        border: Color(red: 1.00, green: 0.97, blue: 0.72),
        text: Color(red: 0.24, green: 0.10, blue: 0.01)
    )

    static let plumGlassButton = ButtonRamp(
        top: Color(red: 0.44, green: 0.13, blue: 0.43),
        bottom: Color(red: 0.27, green: 0.06, blue: 0.28),
        lip: Color(red: 0.15, green: 0.02, blue: 0.17),
        border: goldBright.opacity(0.75),
        text: .white
    )

    // MARK: - Canonical High-Saturation Seat Colors
    static func seatColor(_ seat: Seat) -> Color {
        switch seat {
        case .red:    return Color(red: 0.95, green: 0.22, blue: 0.20)
        case .green:  return Color(red: 0.15, green: 0.74, blue: 0.31)
        case .yellow: return Color(red: 1.00, green: 0.81, blue: 0.12)
        case .blue:   return Color(red: 0.10, green: 0.56, blue: 0.96)
        }
    }

    static func seatDarkColor(_ seat: Seat) -> Color {
        switch seat {
        case .red:    return Color(red: 0.52, green: 0.06, blue: 0.07)
        case .green:  return Color(red: 0.06, green: 0.37, blue: 0.14)
        case .yellow: return Color(red: 0.62, green: 0.42, blue: 0.02)
        case .blue:   return Color(red: 0.05, green: 0.25, blue: 0.56)
        }
    }

    static func seatUIColor(_ seat: Seat) -> UIColor {
        switch seat {
        case .red:    return UIColor(red: 0.95, green: 0.22, blue: 0.20, alpha: 1.0)
        case .green:  return UIColor(red: 0.15, green: 0.74, blue: 0.31, alpha: 1.0)
        case .yellow: return UIColor(red: 1.00, green: 0.81, blue: 0.12, alpha: 1.0)
        case .blue:   return UIColor(red: 0.10, green: 0.56, blue: 0.96, alpha: 1.0)
        }
    }

    static let goldBorderGradient = LinearGradient(
        colors: [goldLight, goldBright, goldRich, goldDeep, goldBright],
        startPoint: .topLeading,
        endPoint: .bottomTrailing
    )

    static let velvetHeaderGradient = LinearGradient(
        colors: [plumMagenta, plumMid, plumHudBar],
        startPoint: .top,
        endPoint: .bottom
    )
}

/// Bundled open-license arcade typography (`LuckiestGuy-Regular` + `Montserrat` family).
enum ArcadeFont {
    static func display(_ size: CGFloat) -> Font {
        .custom("LuckiestGuy-Regular", size: size)
    }

    static func extraBold(_ size: CGFloat) -> Font {
        .custom("Montserrat-ExtraBold", size: size)
    }

    static func bold(_ size: CGFloat) -> Font {
        .custom("Montserrat-Bold", size: size)
    }

    static func semiBold(_ size: CGFloat) -> Font {
        .custom("Montserrat-SemiBold", size: size)
    }
}
