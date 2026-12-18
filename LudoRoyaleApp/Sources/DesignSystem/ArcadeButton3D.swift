import SwiftUI

/// Tactile 3D-extruded glossy arcade button matching `cta_9slice` with exact measured press curve
/// (`1.0 -> 0.94 in 0.06s -> 1.0 in 0.12s backOut`), glossy top highlight curve, and optional Metal shine sweep.
struct ArcadePressStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.94 : 1.0)
            .offset(y: configuration.isPressed ? 2.5 : 0)
            .animation(
                configuration.isPressed
                    ? .easeOut(duration: AnimationTimingSpec.buttonPressDown)
                    : AnimationTimingSpec.backOut(duration: AnimationTimingSpec.buttonPressUp),
                value: configuration.isPressed
            )
    }
}

struct ArcadeButton3D: View {
    let title: String
    var subtitle: String? = nil
    var iconSystemName: String? = nil
    var ramp: ArcadePalette.ButtonRamp = ArcadePalette.emeraldButton
    var height: CGFloat = 52
    var cornerRadius: CGFloat = 18
    var shineEnabled: Bool = true
    var fontSize: CGFloat = 18
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            ZStack {
                // Bottom 3D extruded lip
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .fill(ramp.lip)
                    .offset(y: 4)

                // Glossy main face
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .fill(
                        LinearGradient(
                            colors: [ramp.top, ramp.bottom],
                            startPoint: .top,
                            endPoint: .bottom
                        )
                    )
                    .overlay(alignment: .top) {
                        // Curved glossy arcade top sheen
                        RoundedRectangle(cornerRadius: cornerRadius - 3, style: .continuous)
                            .fill(
                                LinearGradient(
                                    colors: [Color.white.opacity(0.42), Color.white.opacity(0.02)],
                                    startPoint: .top,
                                    endPoint: .bottom
                                )
                            )
                            .frame(height: height * 0.44)
                            .padding(.horizontal, 4)
                            .padding(.top, 2.5)
                    }
                    .overlay {
                        RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                            .strokeBorder(ramp.border.opacity(0.85), lineWidth: 1.8)
                    }
                    .arcadeShineSweep(enabled: shineEnabled, intensity: 0.38)

                // Label stack with crisp dark arcade drop shadow
                HStack(spacing: 8) {
                    if let iconSystemName {
                        Image(systemName: iconSystemName)
                            .font(.system(size: fontSize * 0.88, weight: .black))
                            .foregroundStyle(ramp.text)
                            .shadow(color: .black.opacity(0.45), radius: 1, x: 0, y: 1.5)
                    }

                    VStack(spacing: 0) {
                        Text(title)
                            .font(ArcadeFont.display(fontSize))
                            .foregroundStyle(ramp.text)
                            .tracking(0.6)
                            .shadow(color: .black.opacity(0.55), radius: 1, x: 0, y: 2)
                            .lineLimit(1)
                            .minimumScaleFactor(0.75)

                        if let subtitle {
                            Text(subtitle)
                                .font(ArcadeFont.bold(10))
                                .foregroundStyle(ramp.text.opacity(0.92))
                                .lineLimit(1)
                        }
                    }
                }
                .padding(.horizontal, 14)
            }
            .frame(maxWidth: .infinity)
            .frame(height: height)
            .padding(.bottom, 4)
            .shadow(color: .black.opacity(0.38), radius: 6, x: 0, y: 5)
        }
        .buttonStyle(ArcadePressStyle())
    }
}
