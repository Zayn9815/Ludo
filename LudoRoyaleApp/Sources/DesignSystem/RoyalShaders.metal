#include <metal_stdlib>
#include <SwiftUI/SwiftUI_Metal.h>
using namespace metal;

namespace {
inline float hash21(float2 p) {
    p = fract(p * float2(123.34, 456.21));
    p += dot(p, p + 45.32);
    return fract(p.x * p.y);
}

inline float valueNoise(float2 p) {
    float2 i = floor(p);
    float2 f = fract(p);
    float2 u = f * f * (3.0 - 2.0 * f);
    float a = hash21(i);
    float b = hash21(i + float2(1.0, 0.0));
    float c = hash21(i + float2(0.0, 1.0));
    float d = hash21(i + float2(1.0, 1.0));
    return mix(mix(a, b, u.x), mix(c, d, u.x), u.y);
}
}

/// Diagonal specular shine sweep matching the reference 0.6s sweep every ~3.5s.
/// Respects premultiplied alpha so transparent corners stay crisp.
[[ stitchable ]] half4 diagonalShineSweep(
    float2 position,
    half4 color,
    float2 size,
    float time,
    float intensity
) {
    if (color.a <= half(0.001) || size.x <= 1.0 || size.y <= 1.0) {
        return color;
    }

    float2 uv = position / size;
    // Periodic 3.8s cycle: 0.65s diagonal sweep, remainder quiet
    float cycle = fmod(max(0.0, time), 3.8);
    float sweepPhase = clamp(cycle / 0.65, 0.0, 1.0);
    float activeMask = step(cycle, 0.65);

    // Diagonal projection from bottom-left (-0.4) to top-right (+1.6)
    float diag = uv.x * 0.85 + uv.y * 0.45;
    float center = mix(-0.35, 1.55, sweepPhase);
    float dist = abs(diag - center);

    float coreBand = smoothstep(0.14, 0.0, dist);
    float softBand = smoothstep(0.26, 0.0, dist) * 0.35;
    float shine = (coreBand + softBand) * activeMask * intensity;

    half3 rgb = color.rgb + half3(half(shine)) * color.a;
    return half4(min(rgb, half3(color.a)), color.a);
}

/// Slow gold/jewel metallic shimmer for borders, crowns, and legendary Vault cards.
[[ stitchable ]] half4 metallicGlint(
    float2 position,
    half4 color,
    float2 size,
    float time,
    float strength
) {
    if (color.a <= half(0.001) || size.x <= 1.0 || size.y <= 1.0) {
        return color;
    }

    float2 uv = position / size;
    float waveA = sin((uv.x * 6.5 - uv.y * 4.2) + time * 2.1);
    float waveB = sin((uv.x * 11.0 + uv.y * 7.0) - time * 1.4);
    float glint = pow(max(0.0, (waveA * 0.6 + waveB * 0.4) * 0.5 + 0.5), 5.0) * strength;

    half3 warmGold = half3(1.0h, 0.94h, 0.72h);
    half3 rgb = color.rgb + warmGold * half(glint) * color.a;
    return half4(min(rgb, half3(color.a)), color.a);
}

/// Dual-channel UV-scrolling fire/energy noise for 3-layer Dice Auras and Six-Burst flares.
[[ stitchable ]] half4 dualFireNoise(
    float2 position,
    half4 color,
    float2 size,
    float time,
    half4 coreColor,
    half4 edgeColor
) {
    if (size.x <= 1.0 || size.y <= 1.0) {
        return color;
    }

    float2 uv = (position / size) * 2.0 - 1.0;
    float radius = length(uv);
    float angle = atan2(uv.y, uv.x);

    float n1 = valueNoise(float2(angle * 2.6 + time * 1.1, radius * 5.2 - time * 2.8));
    float n2 = valueNoise(float2(angle * 4.4 - time * 1.7, radius * 7.8 - time * 3.6));
    float flame = (n1 * 0.62 + n2 * 0.38);

    float ring = smoothstep(0.98, 0.38, radius + (flame - 0.5) * 0.32)
               * smoothstep(0.18, 0.46, radius);
    float alpha = clamp(ring * (0.65 + flame * 0.55), 0.0, 1.0) * float(color.a);

    half3 tint = mix(edgeColor.rgb, coreColor.rgb, half(clamp(flame * 1.25, 0.0, 1.0)));
    return half4(tint * half(alpha), half(alpha));
}

/// Smooth hit-flash / grayscale desaturation for non-movable token_disable dimming and capture hits.
[[ stitchable ]] half4 hitFlashDesaturate(
    float2 position,
    half4 color,
    float flashAmount,
    float desaturateAmount
) {
    if (color.a <= half(0.001)) {
        return color;
    }
    half3 unpremul = color.rgb / color.a;
    half luma = dot(unpremul, half3(0.299h, 0.587h, 0.114h));
    half3 gray = half3(luma * 0.72h);
    half3 mixed = mix(unpremul, gray, half(clamp(desaturateAmount, 0.0, 1.0)));
    half3 flashed = mix(mixed, half3(1.0h), half(clamp(flashAmount, 0.0, 1.0)));
    return half4(flashed * color.a, color.a);
}
