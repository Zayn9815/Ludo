import SwiftUI
import LudoCore

/// Full-bleed Royal Plum-Magenta Velvet Damask backdrop with subtle radial spotlight and ambient golden dust.
/// Replaces the old dark-navy damask backdrop everywhere (`LudoStarDamaskBackground` aliases directly to it).
struct ArcadeDamaskBackground: View {
    var vignetteOpacity: Double = 0.42

    var body: some View {
        ZStack {
            ArcadePalette.plumDeepest
                .ignoresSafeArea()

            Image("arcade_plum_damask_bg")
                .resizable()
                .scaledToFill()
                .ignoresSafeArea()
                .opacity(0.95)

            // Warm magenta-amethyst top radial crown spotlight
            RadialGradient(
                colors: [
                    ArcadePalette.plumMagenta.opacity(0.32),
                    Color.clear,
                    ArcadePalette.plumDeepest.opacity(vignetteOpacity)
                ],
                center: UnitPoint(x: 0.5, y: 0.24),
                startRadius: 20,
                endRadius: 520
            )
            .ignoresSafeArea()
        }
        .allowsHitTesting(false)
    }
}

/// Drop-in compatibility alias so every existing view automatically renders the new Royal Plum Velvet backdrop.
typealias LudoStarDamaskBackground = ArcadeDamaskBackground

/// Ornate Arcade Top Square Action Button (Settings, Inbox, Emotes, Audio, Logs, Exit).
struct LudoStarTopSquareButton: View {
    let systemName: String
    var badgeAlert: Bool = false
    var badgeCount: Int = 0
    var tint: Color = ArcadePalette.goldLight
    let accessibilityTitle: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            ZStack(alignment: .topTrailing) {
                ZStack {
                    RoundedRectangle(cornerRadius: 11, style: .continuous)
                        .fill(ArcadePalette.plumDeepest)
                        .offset(y: 2.5)
                    RoundedRectangle(cornerRadius: 11, style: .continuous)
                        .fill(
                            LinearGradient(
                                colors: [ArcadePalette.plumElevated, ArcadePalette.plumHudBar],
                                startPoint: .top,
                                endPoint: .bottom
                            )
                        )
                        .overlay {
                            RoundedRectangle(cornerRadius: 11, style: .continuous)
                                .strokeBorder(ArcadePalette.goldBright.opacity(0.72), lineWidth: 1.4)
                        }
                    Image(systemName: systemName)
                        .font(.system(size: 16, weight: .heavy))
                        .foregroundStyle(tint)
                        .shadow(color: .black.opacity(0.45), radius: 1, x: 0, y: 1)
                }
                .frame(width: 40, height: 40)

                if badgeCount > 0 {
                    Text(badgeCount > 9 ? "9+" : "\(badgeCount)")
                        .font(ArcadeFont.extraBold(9))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 4.5)
                        .padding(.vertical, 1.5)
                        .background(ArcadePalette.rubyButton.top, in: Capsule())
                        .overlay(Capsule().strokeBorder(.white, lineWidth: 1))
                        .offset(x: 5, y: -5)
                } else if badgeAlert {
                    Circle()
                        .fill(ArcadePalette.rubyButton.top)
                        .frame(width: 11, height: 11)
                        .overlay(Circle().stroke(Color.white, lineWidth: 1.5))
                        .offset(x: 3, y: -3)
                }
            }
        }
        .buttonStyle(ArcadePressStyle())
        .accessibilityLabel(accessibilityTitle)
    }
}

/// Glossy 3D circular crown token badge matching `mode_two_player` / `tokens_atlas` discs.
struct LudoStarCrownTokenBadge: View {
    let seat: Seat
    var size: CGFloat = 24
    var showKingCrown: Bool = false

    var body: some View {
        ZStack {
            Circle()
                .fill(ArcadePalette.seatDarkColor(seat))
                .offset(y: size * 0.08)

            Circle()
                .fill(
                    RadialGradient(
                        colors: [
                            ArcadePalette.seatColor(seat).opacity(0.95),
                            ArcadePalette.seatColor(seat),
                            ArcadePalette.seatDarkColor(seat)
                        ],
                        center: UnitPoint(x: 0.35, y: 0.25),
                        startRadius: 1,
                        endRadius: size * 0.6
                    )
                )
                .overlay {
                    Circle()
                        .strokeBorder(
                            showKingCrown ? ArcadePalette.goldBright : Color.white.opacity(0.55),
                            lineWidth: showKingCrown ? 2.2 : 1.4
                        )
                }

            Circle()
                .fill(Color.white.opacity(0.24))
                .padding(size * 0.16)

            Image(systemName: "crown.fill")
                .font(.system(size: size * 0.44, weight: .black))
                .foregroundStyle(showKingCrown ? ArcadePalette.goldBright : Color.white)
                .shadow(color: .black.opacity(0.45), radius: 1, x: 0, y: 1)
        }
        .frame(width: size, height: size)
    }
}

/// Ornate gold-framed Royal Arcade Popup Card container with floating magenta-gold ribbon header and glossy red Close button.
struct ArcadeModalShell<Content: View>: View {
    let title: String
    var subtitle: String? = nil
    var ribbonColors: [Color] = [ArcadePalette.rubyButton.top, ArcadePalette.plumMagenta]
    let onClose: () -> Void
    @ViewBuilder let content: () -> Content

    var body: some View {
        ZStack {
            ArcadeDamaskBackground(vignetteOpacity: 0.55)

            VStack(spacing: 0) {
                // Ornate Ribbon Header Bar
                ZStack {
                    HStack {
                        Spacer()
                        VStack(spacing: 2) {
                            Text(title.uppercased())
                                .font(ArcadeFont.display(22))
                                .foregroundStyle(.white)
                                .tracking(0.8)
                                .shadow(color: .black.opacity(0.65), radius: 2, x: 0, y: 2)
                            if let subtitle {
                                Text(subtitle)
                                    .font(ArcadeFont.bold(11))
                                    .foregroundStyle(ArcadePalette.goldLight)
                            }
                        }
                        Spacer()
                    }
                    .padding(.vertical, 12)
                    .padding(.horizontal, 48)
                    .background(
                        RoundedRectangle(cornerRadius: 18, style: .continuous)
                            .fill(
                                LinearGradient(
                                    colors: ribbonColors,
                                    startPoint: .top,
                                    endPoint: .bottom
                                )
                            )
                            .overlay {
                                RoundedRectangle(cornerRadius: 18, style: .continuous)
                                    .strokeBorder(ArcadePalette.goldBorderGradient, lineWidth: 2.2)
                            }
                            .shadow(color: .black.opacity(0.45), radius: 8, x: 0, y: 4)
                    )

                    HStack {
                        Spacer()
                        Button(action: onClose) {
                            ZStack {
                                Circle()
                                    .fill(ArcadePalette.rubyButton.lip)
                                    .offset(y: 2.5)
                                Circle()
                                    .fill(
                                        LinearGradient(
                                            colors: [ArcadePalette.rubyButton.top, ArcadePalette.rubyButton.bottom],
                                            startPoint: .top,
                                            endPoint: .bottom
                                        )
                                    )
                                    .overlay(Circle().strokeBorder(ArcadePalette.goldLight, lineWidth: 2))
                                Image(systemName: "xmark")
                                    .font(.system(size: 14, weight: .black))
                                    .foregroundStyle(.white)
                            }
                            .frame(width: 36, height: 36)
                        }
                        .buttonStyle(ArcadePressStyle())
                        .padding(.trailing, 8)
                    }
                }
                .padding(.horizontal, 14)
                .padding(.top, 10)
                .padding(.bottom, 10)

                content()
            }
        }
        .preferredColorScheme(.dark)
    }
}

/// Shiny currency counter pill (`Coins +` / `Gems +`) matching Ludo Star Revamp's top HUD bar.
struct ArcadeCurrencyPill: View {
    let iconAssetName: String
    let valueText: String
    let accentColor: Color
    var showPlusButton: Bool = true
    let onTap: () -> Void

    var body: some View {
        Button(action: onTap) {
            HStack(spacing: 5) {
                Image(iconAssetName)
                    .resizable()
                    .scaledToFit()
                    .frame(width: 24, height: 24)
                    .shadow(color: .black.opacity(0.4), radius: 2, x: 0, y: 1)

                Text(valueText)
                    .font(ArcadeFont.extraBold(12))
                    .foregroundStyle(.white)
                    .monospacedDigit()
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)

                if showPlusButton {
                    ZStack {
                        Circle()
                            .fill(ArcadePalette.emeraldButton.top)
                        Image(systemName: "plus")
                            .font(.system(size: 9, weight: .black))
                            .foregroundStyle(.white)
                    }
                    .frame(width: 17, height: 17)
                    .overlay(Circle().strokeBorder(.white.opacity(0.75), lineWidth: 1))
                }
            }
            .padding(.leading, 5)
            .padding(.trailing, showPlusButton ? 4 : 9)
            .padding(.vertical, 4)
            .background(
                Capsule()
                    .fill(ArcadePalette.plumDeepest.opacity(0.82))
            )
            .overlay(
                Capsule()
                    .strokeBorder(accentColor.opacity(0.75), lineWidth: 1.5)
            )
            .shadow(color: .black.opacity(0.3), radius: 3, x: 0, y: 2)
        }
        .buttonStyle(ArcadePressStyle())
    }
}

/// Gold-bracketed velvet panel card matching `mutb_bet_card_gold` proportions.
struct ArcadeVelvetCard<Content: View>: View {
    var topColor: Color = ArcadePalette.plumMid
    var bottomColor: Color = ArcadePalette.plumCard
    var borderWidth: CGFloat = 2.2
    var cornerRadius: CGFloat = 20
    var shineEnabled: Bool = false
    @ViewBuilder let content: () -> Content

    var body: some View {
        content()
            .background(
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .fill(
                        LinearGradient(
                            colors: [topColor, bottomColor],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )
            )
            .overlay {
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .strokeBorder(ArcadePalette.goldBorderGradient, lineWidth: borderWidth)
            }
            .arcadeShineSweep(enabled: shineEnabled, intensity: 0.30)
            .shadow(color: .black.opacity(0.45), radius: 10, x: 0, y: 6)
    }
}
