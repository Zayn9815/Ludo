import SwiftUI

/// SDK-safe iOS 26+ Liquid Glass compatibility layer with `.ultraThinMaterial` fallbacks on iOS 18.
/// Strictly reserved for Control Layer elements (floating HUD clusters, action pills, toolbars) —
/// NEVER used inside scrolling List or LazyVGrid rows.
struct RoyalGlassContainer<Content: View>: View {
    let spacing: CGFloat
    @ViewBuilder let content: () -> Content

    init(spacing: CGFloat = 12, @ViewBuilder content: @escaping () -> Content) {
        self.spacing = spacing
        self.content = content
    }

    var body: some View {
        if #available(iOS 26, *) {
            GlassEffectContainer(spacing: spacing) {
                content()
            }
        } else {
            content()
        }
    }
}

extension View {
    /// Applies interactive Liquid Glass capsule styling on iOS 26+ or `.ultraThinMaterial` capsule on iOS 18.
    /// Call AFTER typography, padding, and frame modifiers per HIG modifier ordering.
    @ViewBuilder
    func royalGlassCapsule(tint: Color? = nil, interactive: Bool = true) -> some View {
        if #available(iOS 26, *) {
            if let tint {
                if interactive {
                    self.glassEffect(.regular.tint(tint.opacity(0.28)).interactive(), in: .capsule)
                } else {
                    self.glassEffect(.regular.tint(tint.opacity(0.24)), in: .capsule)
                }
            } else {
                if interactive {
                    self.glassEffect(.regular.interactive(), in: .capsule)
                } else {
                    self.glassEffect(.regular, in: .capsule)
                }
            }
        } else {
            self
                .background(.ultraThinMaterial, in: Capsule())
                .overlay(
                    Capsule()
                        .strokeBorder((tint ?? RoyalTokens.burnishedGold).opacity(0.35), lineWidth: 1)
                )
        }
    }

    /// Applies floating Liquid Glass rounded-rect HUD control styling on iOS 26+ or `.ultraThinMaterial` on iOS 18.
    @ViewBuilder
    func royalGlassSurface(cornerRadius: CGFloat = RoyalTokens.Radius.card, tint: Color? = nil, interactive: Bool = false) -> some View {
        let shape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
        if #available(iOS 26, *) {
            if let tint {
                if interactive {
                    self.glassEffect(.regular.tint(tint.opacity(0.26)).interactive(), in: shape)
                } else {
                    self.glassEffect(.regular.tint(tint.opacity(0.22)), in: shape)
                }
            } else {
                if interactive {
                    self.glassEffect(.regular.interactive(), in: shape)
                } else {
                    self.glassEffect(.regular, in: shape)
                }
            }
        } else {
            self
                .background(.ultraThinMaterial, in: shape)
                .overlay(
                    shape
                        .strokeBorder((tint ?? RoyalTokens.burnishedGold).opacity(0.30), lineWidth: 1)
                )
        }
    }

    /// Primary CTA button adopting native `.glassProminent` on iOS 26+ and rich burnished gold fill on iOS 18.
    @ViewBuilder
    func royalPrimaryButtonStyle(tint: Color = RoyalTokens.burnishedGold) -> some View {
        if #available(iOS 26, *) {
            self
                .buttonStyle(.glassProminent)
                .tint(tint)
        } else {
            self
                .buttonStyle(.borderedProminent)
                .tint(tint)
        }
    }

    /// Secondary glass pill button adopting native `.glass` on iOS 26+ and `.bordered` on iOS 18.
    @ViewBuilder
    func royalSecondaryButtonStyle() -> some View {
        if #available(iOS 26, *) {
            self.buttonStyle(.glass)
        } else {
            self.buttonStyle(.bordered)
        }
    }
}
