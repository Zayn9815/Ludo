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

                VStack(spacing: 6) {
                    // Dynamic Island bar
                    Capsule()
                        .fill(Color.white.opacity(0.16))
                        .frame(width: 34, height: 5)
                        .padding(.top, 8)

                    // 15x15 Board silhouette
                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                        .fill(RoyalTokens.navyCard)
                        .overlay(
                            RoundedRectangle(cornerRadius: 6, style: .continuous)
                                .strokeBorder(Color.white.opacity(0.14), lineWidth: 0.8)
                        )
                        .frame(width: 92, height: 92)

                    // Bottom corner pods + Dice Pod silhouette
                    HStack(spacing: 6) {
                        RoundedRectangle(cornerRadius: 4)
                            .fill(RoyalTokens.color(for: .red).opacity(0.35))
                            .frame(width: 28, height: 18)
                        RoundedRectangle(cornerRadius: 5)
                            .fill(RoyalTokens.burnishedGold.opacity(0.28))
                            .overlay(
                                Image(systemName: "die.face.5.fill")
                                    .font(.system(size: 10))
                                    .foregroundStyle(RoyalTokens.champagneText.opacity(0.8))
                            )
                            .frame(width: 30, height: 22)
                        RoundedRectangle(cornerRadius: 4)
                            .fill(RoyalTokens.color(for: .blue).opacity(0.35))
                            .frame(width: 28, height: 18)
                    }

                    Spacer(minLength: 8)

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
                 ? "Active capture region stays clear of the bottom system home bar and only listens during Stage 1."
                 : "Invisible strip sits clear of the iOS Home Indicator and ignores touches outside Stage 1 rolling.")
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
                RoundedRectangle(cornerRadius: 6, style: .continuous)
                    .fill(RoyalTokens.burnishedGold.opacity(0.42))
                    .overlay(
                        RoundedRectangle(cornerRadius: 6, style: .continuous)
                            .strokeBorder(RoyalTokens.burnishedGold, lineWidth: 1.5)
                    )
                    .frame(height: 22)
                    .padding(.horizontal, 6)
                    .padding(.bottom, 12)
            }
        case .bottomLeftRail:
            HStack {
                VStack {
                    Spacer()
                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                        .fill(RoyalTokens.burnishedGold.opacity(0.42))
                        .overlay(
                            RoundedRectangle(cornerRadius: 6, style: .continuous)
                                .strokeBorder(RoyalTokens.burnishedGold, lineWidth: 1.5)
                        )
                        .frame(width: 18, height: 84)
                        .padding(.leading, 4)
                        .padding(.bottom, 12)
                }
                Spacer()
            }
        case .bottomRightRail:
            HStack {
                Spacer()
                VStack {
                    Spacer()
                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                        .fill(RoyalTokens.burnishedGold.opacity(0.42))
                        .overlay(
                            RoundedRectangle(cornerRadius: 6, style: .continuous)
                                .strokeBorder(RoyalTokens.burnishedGold, lineWidth: 1.5)
                        )
                        .frame(width: 18, height: 84)
                        .padding(.trailing, 4)
                        .padding(.bottom, 12)
                }
            }
        case .bothSideLowerRails:
            HStack {
                VStack {
                    Spacer()
                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                        .fill(RoyalTokens.burnishedGold.opacity(0.42))
                        .overlay(
                            RoundedRectangle(cornerRadius: 6, style: .continuous)
                                .strokeBorder(RoyalTokens.burnishedGold, lineWidth: 1.5)
                        )
                        .frame(width: 16, height: 84)
                        .padding(.leading, 4)
                        .padding(.bottom, 12)
                }
                Spacer()
                VStack {
                    Spacer()
                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                        .fill(RoyalTokens.burnishedGold.opacity(0.42))
                        .overlay(
                            RoundedRectangle(cornerRadius: 6, style: .continuous)
                                .strokeBorder(RoyalTokens.burnishedGold, lineWidth: 1.5)
                        )
                        .frame(width: 16, height: 84)
                        .padding(.trailing, 4)
                        .padding(.bottom, 12)
                }
            }
        }
    }
}
