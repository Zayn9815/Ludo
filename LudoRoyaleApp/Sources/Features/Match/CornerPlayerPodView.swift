import SwiftUI
import LudoCore

/// Corner player avatar & live countdown ring HUD pod.
/// Observes `TurnTimerModel` locally so timer ticks re-render ONLY the active corner ring (60/120fps).
struct CornerPlayerPodView: View {
    let seatConfig: PlayerSeatConfig?
    let seat: Seat
    let isActiveTurn: Bool
    let finishedCount: Int
    let requiredToWin: Int
    let is2v2: Bool
    let timerModel: TurnTimerModel
    /// Optional opt-in micro-tell (~10% corner-dot brightness shift) when Risk-Gated Fast-Tap is armed.
    let showRiskMicroDot: Bool

    var body: some View {
        let teamColor = RoyalTokens.color(for: seat)
        let active = isActiveTurn && seatConfig != nil

        HStack(spacing: RoyalTokens.Spacing.sm) {
            // Avatar + smooth countdown progress ring
            ZStack {
                Circle()
                    .fill(RoyalTokens.navyCard)
                    .frame(width: 40, height: 40)

                Circle()
                    .stroke(teamColor.opacity(0.28), lineWidth: 3.5)
                    .frame(width: 40, height: 40)

                if active && timerModel.isActive && timerModel.activeSeat == seat {
                    Circle()
                        .trim(from: 0, to: CGFloat(timerModel.progress))
                        .stroke(
                            timerModel.progress < 0.25 ? RoyalTokens.dangerCrimson : teamColor,
                            style: StrokeStyle(lineWidth: 3.5, lineCap: .round)
                        )
                        .rotationEffect(.degrees(-90))
                        .frame(width: 40, height: 40)
                } else if active {
                    Circle()
                        .stroke(teamColor, lineWidth: 3.5)
                        .frame(width: 40, height: 40)
                }

                Image(systemName: seatConfig?.controller == .bot ? "cpu.fill" : RoyalTokens.symbolName(for: seat))
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(seatConfig == nil ? Color.white.opacity(0.25) : teamColor)
                    .accessibilityHidden(true)
            }

            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 4) {
                    Text(seatConfig?.name ?? "Empty")
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(seatConfig == nil ? RoyalTokens.champagneText.opacity(0.35) : RoyalTokens.champagneText)
                        .lineLimit(1)

                    // Tiny decorative seat status dot (off-by-default Risk-Armed micro-tell shifts brightness ~10%)
                    if seatConfig != nil {
                        Circle()
                            .fill(RoyalTokens.burnishedGold.opacity(showRiskMicroDot ? 0.56 : 0.44))
                            .frame(width: 5, height: 5)
                            .accessibilityHidden(true)
                    }
                }

                HStack(spacing: 6) {
                    if seatConfig != nil {
                        Label("\(finishedCount)/\(requiredToWin)", systemImage: "crown.fill")
                            .font(.caption2.weight(.medium))
                            .foregroundStyle(RoyalTokens.softGold.opacity(0.88))
                            .monospacedDigit()

                        if active && timerModel.isActive && timerModel.activeSeat == seat {
                            Text("\(timerModel.remainingSeconds)s")
                                .font(.caption2.weight(.semibold))
                                .foregroundStyle(timerModel.remainingSeconds <= 5 ? RoyalTokens.dangerCrimson : RoyalTokens.champagneText.opacity(0.75))
                                .monospacedDigit()
                        } else if is2v2 {
                            Text(seat.teamIndex == 0 ? "T1" : "T2")
                                .font(.caption2.weight(.bold))
                                .foregroundStyle(teamColor.opacity(0.9))
                        }
                    } else {
                        Text("Inactive")
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                    }
                }
            }
            .frame(minWidth: 0, maxWidth: .infinity, alignment: .leading)
        }
        .padding(.horizontal, RoyalTokens.Spacing.sm)
        .padding(.vertical, RoyalTokens.Spacing.sm)
        .background(
            RoundedRectangle(cornerRadius: RoyalTokens.Radius.inner, style: .continuous)
                .fill(active ? RoyalTokens.navyCard : RoyalTokens.navyElevated.opacity(0.82))
        )
        .overlay(
            RoundedRectangle(cornerRadius: RoyalTokens.Radius.inner, style: .continuous)
                .strokeBorder(
                    active ? teamColor.opacity(0.88) : RoyalTokens.subtleRim.opacity(0.55),
                    lineWidth: active ? 1.8 : 1.0
                )
        )
        .opacity(seatConfig == nil ? 0.45 : 1.0)
        .accessibilityElement(children: .combine)
        .accessibilityLabel(accessibilityDescription)
    }

    private var accessibilityDescription: String {
        guard let seatConfig else { return "\(seat.defaultName) seat inactive" }
        let turn = isActiveTurn ? "Active turn." : ""
        return "\(seatConfig.name), \(finishedCount) of \(requiredToWin) soldiers home. \(turn)"
    }
}
