import SwiftUI
import LudoCore

/// Private tabletop layout diagram shown ONLY inside the hidden Director Panel,
/// illustrating the exact active Stealth Zone region relative to the 3D board, Dice Pod, and Home Indicator.
struct StealthZonePreviewCard: View {
    let placement: StealthZonePlacement
    let disguised: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: RoyalTokens.Spacing.sm) {
            HStack {
                Text(disguised ? "Sensor Strip Geometry" : "Private Stealth Zone Map")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(RoyalTokens.softGold)
                Spacer()
                Text(placement.title)
                    .font(.caption2.weight(.medium))
                    .foregroundStyle(RoyalTokens.champagneText.opacity(0.75))
            }

            // Mini portrait iPhone diagram
            ZStack {
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .fill(RoyalTokens.midnightBackdrop)
                    .overlay(
                        RoundedRectangle(cornerRadius: 18, style: .continuous)
                            .strokeBorder(RoyalTokens.subtleRim, lineWidth: 1.2)
                    )

                VStack(spacing: 5) {
                    // Dynamic Island bar
                    Capsule()
                        .fill(Color.white.opacity(0.16))
                        .frame(width: 34, height: 5)
                        .padding(.top, 7)

                    // Top corner avatars & speech pods
                    HStack {
                        HStack(spacing: 3) {
                            Circle().fill(RoyalTokens.color(for: .green).opacity(0.6)).frame(width: 12, height: 12)
                            RoundedRectangle(cornerRadius: 3).fill(RoyalTokens.color(for: .green).opacity(0.35)).frame(width: 14, height: 12)
                        }
                        Spacer()
                        HStack(spacing: 3) {
                            RoundedRectangle(cornerRadius: 3).fill(RoyalTokens.color(for: .yellow).opacity(0.35)).frame(width: 14, height: 12)
                            Circle().fill(RoyalTokens.color(for: .yellow).opacity(0.6)).frame(width: 12, height: 12)
                        }
                    }
                    .padding(.horizontal, 12)

                    // 15x15 Board silhouette
                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                        .fill(RoyalTokens.navyCard)
                        .overlay(
                            RoundedRectangle(cornerRadius: 6, style: .continuous)
                                .strokeBorder(Color.white.opacity(0.18), lineWidth: 1)
                        )
                        .frame(width: 108, height: 104)

                    // Bottom corner avatars & speech pods
                    HStack {
                        HStack(spacing: 3) {
                            Circle().fill(RoyalTokens.color(for: .red).opacity(0.75)).frame(width: 12, height: 12)
                            RoundedRectangle(cornerRadius: 3).fill(RoyalTokens.color(for: .red).opacity(0.65)).frame(width: 14, height: 12)
                        }
                        Spacer()
                        HStack(spacing: 3) {
                            RoundedRectangle(cornerRadius: 3).fill(RoyalTokens.color(for: .blue).opacity(0.35)).frame(width: 14, height: 12)
                            Circle().fill(RoyalTokens.color(for: .blue).opacity(0.6)).frame(width: 12, height: 12)
                        }
                    }
                    .padding(.horizontal, 12)

                    Spacer(minLength: 10)

                    // Home Indicator bar
                    Capsule()
                        .fill(Color.white.opacity(0.28))
                        .frame(width: 42, height: 3)
                        .padding(.bottom, 5)
                }

                // Active Stealth Zone highlight overlay (private preview ONLY)
                zoneHighlightOverlay
            }
            .frame(width: 132, height: 214)
            .frame(maxWidth: .infinity)

            Text(disguised
                 ? "Active capture region stays clear of the corner pods and home bar, listening only during Stage 1."
                 : "Invisible strip sits clear of all 4 corner Dice Pods and the iOS Home Indicator, active only during Stage 1.")
                .font(.caption2)
                .foregroundStyle(.secondary)
        }
        .padding(.vertical, RoyalTokens.Spacing.xs)
        .accessibilityElement(children: .combine)
        .accessibilityLabel("Stealth zone preview: \(placement.title)")
    }

    @ViewBuilder
    private var zoneHighlightOverlay: some View {
        switch placement {
        case .lowerBottomStrip:
            VStack {
                Spacer()
                RoundedRectangle(cornerRadius: 5, style: .continuous)
                    .fill(RoyalTokens.burnishedGold.opacity(0.42))
                    .overlay(
                        RoundedRectangle(cornerRadius: 5, style: .continuous)
                            .strokeBorder(RoyalTokens.burnishedGold, lineWidth: 1.5)
                    )
                    .frame(height: 18)
                    .padding(.horizontal, 6)
                    .padding(.bottom, 11)
            }
        case .bottomLeftRail:
            HStack {
                RoundedRectangle(cornerRadius: 5, style: .continuous)
                    .fill(RoyalTokens.burnishedGold.opacity(0.42))
                    .overlay(
                        RoundedRectangle(cornerRadius: 5, style: .continuous)
                            .strokeBorder(RoyalTokens.burnishedGold, lineWidth: 1.5)
                    )
                    .frame(width: 16, height: 74)
                    .padding(.leading, 3)
                Spacer()
            }
        case .bottomRightRail:
            HStack {
                Spacer()
                RoundedRectangle(cornerRadius: 5, style: .continuous)
                    .fill(RoyalTokens.burnishedGold.opacity(0.42))
                    .overlay(
                        RoundedRectangle(cornerRadius: 5, style: .continuous)
                            .strokeBorder(RoyalTokens.burnishedGold, lineWidth: 1.5)
                    )
                    .frame(width: 16, height: 74)
                    .padding(.trailing, 3)
            }
        case .bothSideLowerRails:
            HStack {
                RoundedRectangle(cornerRadius: 5, style: .continuous)
                    .fill(RoyalTokens.burnishedGold.opacity(0.42))
                    .overlay(
                        RoundedRectangle(cornerRadius: 5, style: .continuous)
                            .strokeBorder(RoyalTokens.burnishedGold, lineWidth: 1.5)
                    )
                    .frame(width: 15, height: 74)
                    .padding(.leading, 3)
                Spacer()
                RoundedRectangle(cornerRadius: 5, style: .continuous)
                    .fill(RoyalTokens.burnishedGold.opacity(0.42))
                    .overlay(
                        RoundedRectangle(cornerRadius: 5, style: .continuous)
                            .strokeBorder(RoyalTokens.burnishedGold, lineWidth: 1.5)
                    )
                    .frame(width: 15, height: 74)
                    .padding(.trailing, 3)
            }
        }
    }
}
