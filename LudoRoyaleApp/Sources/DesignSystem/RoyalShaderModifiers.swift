import SwiftUI

/// SwiftUI view modifiers wrapping the native iOS 18 Metal shaders in `RoyalShaders.metal`.
/// Automatically respect `@Environment(\.accessibilityReduceMotion)` so users with Reduce Motion stay comfortable.
private struct DiagonalShineSweepModifier: ViewModifier {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let enabled: Bool
    let intensity: Float
    let phaseOffset: Double

    func body(content: Content) -> some View {
        if enabled && !reduceMotion {
            TimelineView(.animation(minimumInterval: 1.0 / 60.0)) { context in
                let elapsed = Float(context.date.timeIntervalSinceReferenceDate + phaseOffset)
                content.visualEffect { view, proxy in
                    view.colorEffect(
                        ShaderLibrary.diagonalShineSweep(
                            .float2(proxy.size),
                            .float(elapsed),
                            .float(intensity)
                        )
                    )
                }
            }
        } else {
            content
        }
    }
}

private struct MetallicGlintModifier: ViewModifier {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let enabled: Bool
    let strength: Float

    func body(content: Content) -> some View {
        if enabled && !reduceMotion {
            TimelineView(.animation(minimumInterval: 1.0 / 30.0)) { context in
                let elapsed = Float(context.date.timeIntervalSinceReferenceDate)
                content.visualEffect { view, proxy in
                    view.colorEffect(
                        ShaderLibrary.metallicGlint(
                            .float2(proxy.size),
                            .float(elapsed),
                            .float(strength)
                        )
                    )
                }
            }
        } else {
            content
        }
    }
}

private struct HitFlashDesaturateModifier: ViewModifier {
    let flashAmount: Float
    let desaturateAmount: Float

    func body(content: Content) -> some View {
        if flashAmount > 0.001 || desaturateAmount > 0.001 {
            content.colorEffect(
                ShaderLibrary.hitFlashDesaturate(
                    .float(flashAmount),
                    .float(desaturateAmount)
                )
            )
        } else {
            content
        }
    }
}

extension View {
    /// Sweeps a crisp diagonal specular highlight across buttons, passes, and legendary cards every ~3.8s.
    func arcadeShineSweep(enabled: Bool = true, intensity: Float = 0.42, phaseOffset: Double = 0) -> some View {
        modifier(DiagonalShineSweepModifier(enabled: enabled, intensity: intensity, phaseOffset: phaseOffset))
    }

    /// Subtle animated gold shimmer for frames, crests, and high-rarity cards.
    func arcadeMetallicGlint(enabled: Bool = true, strength: Float = 0.28) -> some View {
        modifier(MetallicGlintModifier(enabled: enabled, strength: strength))
    }

    /// Smooth grayscale dim (`token_disable`) or white hit-flash shader.
    func arcadeHitFlash(flash: Float = 0, desaturate: Float = 0) -> some View {
        modifier(HitFlashDesaturateModifier(flashAmount: flash, desaturateAmount: desaturate))
    }
}
