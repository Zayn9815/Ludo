import SwiftUI
import LudoCore

enum DiceAuraPhase: Equatable {
    case idle
    case rollingNormal
    case rolledSix
}

/// 3-Layer Spine-style Dice Aura (`slb_dice_aura_1..4`) wrapping the persistent `DiceTrayRealityView`.
/// - Layer 1 (Back): continuous `diceIdleBack` glow/fire aura (`1.0 s` loop)
/// - Layer 2 (Front Roll): `diceRollFront` (`0.600 s`, `0.75x` scale) during normal 1-5 rolls
/// - Layer 3 (Front Six Burst): `diceRollSixFront` (`1.400 s`, `1.0x` scale) + `extraDicerollFx` (`0.433 s`) on rolled 6.
/// Strictly `.allowsHitTesting(false)` so it NEVER affects FastTap timing (`T_total = T_lock + 260 ms`).
struct DiceAuraBackLayerView: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let theme: DiceAuraTheme
    let seat: Seat
    let phase: DiceAuraPhase

    private var colors: (core: Color, edge: Color) {
        switch theme {
        case .goldenHalo:     return (ArcadePalette.goldLight, ArcadePalette.goldRich)
        case .moltenEmber:    return (Color(red: 1.0, green: 0.72, blue: 0.16), Color(red: 0.94, green: 0.16, blue: 0.08))
        case .frostPrism:     return (Color(red: 0.72, green: 0.97, blue: 1.0), Color(red: 0.12, green: 0.56, blue: 0.98))
        case .royalLightning: return (Color(red: 0.85, green: 0.98, blue: 1.0), Color(red: 0.44, green: 0.20, blue: 0.96))
        case .cosmicNova:     return (Color(red: 1.0, green: 0.65, blue: 0.96), Color(red: 0.55, green: 0.12, blue: 0.86))
        case .none:           return (ArcadePalette.seatColor(seat).opacity(0.6), ArcadePalette.goldBright.opacity(0.4))
        }
    }

    var body: some View {
        if theme == .none && phase == .idle {
            EmptyView()
        } else if reduceMotion {
            Circle()
                .fill(
                    RadialGradient(
                        colors: [colors.core.opacity(0.45), colors.edge.opacity(0.18), .clear],
                        center: .center,
                        startRadius: 8,
                        endRadius: 52
                    )
                )
                .frame(width: 108, height: 108)
                .allowsHitTesting(false)
        } else {
            TimelineView(.animation(minimumInterval: 1.0 / 60.0)) { context in
                let t = Float(context.date.timeIntervalSinceReferenceDate)
                let boost: CGFloat = (phase == .rolledSix) ? 1.24 : (phase == .rollingNormal ? 1.08 : 1.0)
                let pulse: CGFloat = 1.0 + 0.06 * CGFloat(sin(Double(t) * .pi * 2.0 / AnimationTimingSpec.diceAuraIdleCycle))
                let shaderTime = t * (phase == .rolledSix ? 1.65 : 1.0)
                let coreColor = colors.core
                let edgeColor = colors.edge

                Rectangle()
                    .fill(Color.white)
                    .frame(width: 112, height: 112)
                    .visualEffect { view, proxy in
                        view.colorEffect(
                            ShaderLibrary.dualFireNoise(
                                .float2(proxy.size),
                                .float(shaderTime),
                                .color(coreColor),
                                .color(edgeColor)
                            )
                        )
                    }
                    .scaleEffect(boost * pulse)
                    .opacity(phase == .rolledSix ? 0.96 : 0.72)
                    .animation(AnimationTimingSpec.backOut(duration: 0.22), value: phase)
            }
            .allowsHitTesting(false)
        }
    }
}

struct DiceAuraFrontBurstView: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let theme: DiceAuraTheme
    let phase: DiceAuraPhase
    let triggerId: Int

    @State private var ringProgress: CGFloat = 0
    @State private var ringOpacity: Double = 0

    private var accent: Color {
        switch theme {
        case .moltenEmber:    return Color(red: 1.0, green: 0.45, blue: 0.12)
        case .frostPrism:     return Color(red: 0.45, green: 0.92, blue: 1.0)
        case .royalLightning: return Color(red: 0.75, green: 0.56, blue: 1.0)
        case .cosmicNova:     return Color(red: 1.0, green: 0.46, blue: 0.88)
        default:              return ArcadePalette.goldBright
        }
    }

    var body: some View {
        ZStack {
            if !reduceMotion && ringOpacity > 0.01 {
                let isSix = (phase == .rolledSix)
                let targetScale: CGFloat = isSix ? 1.0 : 0.75

                // Expanding shockwave ring (`diceRollFront` 0.600s @ 0.75x / `diceRollSixFront` 1.400s @ 1.0x)
                Circle()
                    .strokeBorder(
                        AngularGradient(
                            colors: [accent, .white, ArcadePalette.goldBright, accent],
                            center: .center
                        ),
                        lineWidth: isSix ? 4.5 : 2.8
                    )
                    .frame(width: 96, height: 96)
                    .scaleEffect((0.35 + ringProgress * 0.92) * targetScale)
                    .opacity(ringOpacity)

                // Mirrored left/right `extraDicerollFx` flare sparks on 6
                if isSix {
                    ForEach(0..<8, id: \.self) { idx in
                        let angle = Double(idx) * (.pi / 4.0)
                        let dist = 16.0 + Double(ringProgress) * 42.0
                        Image(systemName: idx % 2 == 0 ? "sparkle" : "star.fill")
                            .font(.system(size: idx % 2 == 0 ? 12 : 8, weight: .black))
                            .foregroundStyle(idx % 2 == 0 ? ArcadePalette.goldLight : accent)
                            .offset(x: cos(angle) * dist, y: sin(angle) * dist)
                            .opacity(ringOpacity)
                    }
                }
            }
        }
        .frame(width: 112, height: 112)
        .allowsHitTesting(false)
        .onChange(of: triggerId) { _, _ in
            guard phase != .idle else { return }
            let duration = (phase == .rolledSix)
                ? AnimationTimingSpec.diceAuraRollSixFront
                : AnimationTimingSpec.diceAuraRollFront
            ringProgress = 0
            ringOpacity = 1.0
            withAnimation(AnimationTimingSpec.quadOut(duration: duration)) {
                ringProgress = 1.0
            }
            withAnimation(.easeIn(duration: duration * 0.78).delay(duration * 0.22)) {
                ringOpacity = 0.0
            }
        }
    }
}
