import SwiftUI
import LudoCore

/// Private confirm-only "Calibrate My Tap Rhythm" practice pad.
/// Measures real raw touch-down bursts (`touchesBegan`), previews cushioned `ms` suggestions
/// and resulting `T_lock`/`T_total`, and NEVER modifies active settings unless the user explicitly
/// taps "Confirm & Apply".
struct TapCalibrationSheet: View {
    @Environment(\.dismiss) private var dismiss

    @Binding var activeTiming: TapTimingConfig
    let disguised: Bool

    @State private var calibrator = TapCalibrator()
    @State private var currentBurstTapCount: Int = 0
    @State private var autoCommitTask: Task<Void, Never>?

    var body: some View {
        ScrollView {
            VStack(spacing: RoyalTokens.Spacing.xl) {
                VStack(alignment: .leading, spacing: RoyalTokens.Spacing.xs) {
                    Text(disguised ? "Input Cadence Profiler" : "Calibrate My Tap Rhythm")
                        .font(.title3.weight(.bold))
                        .foregroundStyle(RoyalTokens.champagneText)
                    Text(disguised
                         ? "Tap natural 4–6 pulse bursts on the pad below. Pause briefly between bursts. Active timings remain unchanged until you tap Confirm & Apply."
                         : "Tap a natural burst (Tap 0 + 3 to 6 quick follow-up taps), then pause briefly. Your live timing settings will NEVER change unless you tap Confirm & Apply.")
                        .font(.footnote)
                        .foregroundStyle(RoyalTokens.champagneText.opacity(0.75))
                }
                .frame(maxWidth: .infinity, alignment: .leading)

                // Practice raw touch-down pad
                ZStack {
                    RoundedRectangle(cornerRadius: RoyalTokens.Radius.hero, style: .continuous)
                        .fill(RoyalTokens.navyCard)
                        .overlay(
                            RoundedRectangle(cornerRadius: RoyalTokens.Radius.hero, style: .continuous)
                                .strokeBorder(RoyalTokens.burnishedGold.opacity(0.65), lineWidth: 1.5)
                        )

                    VStack(spacing: RoyalTokens.Spacing.sm) {
                        Image(systemName: "hand.tap.fill")
                            .font(.system(size: 36, weight: .semibold))
                            .foregroundStyle(RoyalTokens.burnishedGold)
                        Text(currentBurstTapCount == 0
                             ? "Tap Burst Here (Tap 0 + 1...6)"
                             : "Burst Taps Recorded: \(currentBurstTapCount)")
                            .font(.headline)
                            .foregroundStyle(RoyalTokens.champagneText)
                            .monospacedDigit()
                        Text("Recorded Bursts: \(calibrator.bursts.count)")
                            .font(.caption)
                            .foregroundStyle(RoyalTokens.softGold)
                            .monospacedDigit()
                    }
                    .allowsHitTesting(false)

                    RawTouchDownSurface { nowMs in
                        handlePracticeTap(atMs: nowMs)
                    }
                }
                .frame(height: 170)

                // Suggestion Preview Card (confirm-only)
                if let suggestion = calibrator.pendingSuggestion {
                    let s = suggestion.suggestedTiming
                    VStack(alignment: .leading, spacing: RoyalTokens.Spacing.md) {
                        HStack {
                            Label(disguised ? "Computed Cadence Preview" : "Suggested Timing Preview", systemImage: "slider.horizontal.3")
                                .font(.subheadline.weight(.bold))
                                .foregroundStyle(RoyalTokens.softGold)
                            Spacer()
                            Text("\(suggestion.burstCount) burst\(suggestion.burstCount == 1 ? "" : "s")")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                                .monospacedDigit()
                        }

                        VStack(spacing: RoyalTokens.Spacing.sm) {
                            metricRow(label: "Measured Peak First Gap", value: "\(suggestion.measuredMaxFirstGapMs) ms", accent: false)
                            metricRow(label: "Measured Peak Between Taps", value: "\(suggestion.measuredMaxInterGapMs) ms", accent: false)
                            Divider()
                            metricRow(label: "Suggested First Tap Max", value: "\(s.firstTapMaxMs) ms", accent: true)
                            metricRow(label: "Suggested Between Taps", value: "\(s.interTapMaxMs) ms", accent: true)
                            metricRow(label: "Suggested Post-Tap Guard", value: "\(s.postTapGuardMs) ms", accent: true)
                            Divider()
                            let secString = String(format: "%.2f s", s.totalRollDurationSeconds)
                            metricRow(
                                label: "Resulting Roll Time",
                                value: "\(s.lockDurationMs) + 260 = \(s.totalRollDurationMs) ms (\(secString))",
                                accent: true
                            )
                        }

                        if s.exceedsSlowRollWarning {
                            Label("Suggested total exceeds 1,850 ms (1.85 s) and may feel noticeably slow.", systemImage: "exclamationmark.triangle.fill")
                                .font(.caption)
                                .foregroundStyle(RoyalTokens.warningAmber)
                        }

                        HStack(spacing: RoyalTokens.Spacing.md) {
                            Button {
                                _ = calibrator.confirmAndApply(to: &activeTiming)
                                dismiss()
                            } label: {
                                Label("Confirm & Apply", systemImage: "checkmark.circle.fill")
                                    .font(.headline)
                                    .frame(maxWidth: .infinity, minHeight: 48)
                            }
                            .royalPrimaryButtonStyle(tint: RoyalTokens.burnishedGold)
                            .foregroundStyle(RoyalTokens.midnightBackdrop)

                            Button {
                                autoCommitTask?.cancel()
                                calibrator.resetPractice()
                                currentBurstTapCount = 0
                            } label: {
                                Text("Clear")
                                    .font(.subheadline.weight(.semibold))
                                    .frame(minWidth: 76, minHeight: 48)
                            }
                            .royalSecondaryButtonStyle()
                        }
                    }
                    .padding(RoyalTokens.Spacing.lg)
                    .background(
                        RoundedRectangle(cornerRadius: RoyalTokens.Radius.card, style: .continuous)
                            .fill(RoyalTokens.navyCard)
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: RoyalTokens.Radius.card, style: .continuous)
                            .strokeBorder(RoyalTokens.subtleRim, lineWidth: 1)
                    )
                } else {
                    Text("Complete at least one 3+ tap burst to preview suggested values. Leaving without tapping Confirm & Apply keeps your current settings intact.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                        .padding(.horizontal, RoyalTokens.Spacing.md)
                }
            }
            .padding(RoyalTokens.Spacing.lg)
        }
        .background(RoyalTokens.midnightBackdrop.ignoresSafeArea())
        .navigationTitle(disguised ? "Cadence Profiler" : "Tap Calibration")
        .navigationBarTitleDisplayMode(.inline)
        .onDisappear {
            autoCommitTask?.cancel()
        }
    }

    private func handlePracticeTap(atMs nowMs: Double) {
        calibrator.recordPracticeTap(atMs: nowMs)
        currentBurstTapCount += 1

        autoCommitTask?.cancel()
        autoCommitTask = Task {
            try? await Task.sleep(for: .milliseconds(620))
            guard !Task.isCancelled else { return }
            _ = calibrator.finishCurrentBurst(currentGuardMs: activeTiming.postTapGuardMs)
            currentBurstTapCount = 0
        }
    }

    private func metricRow(label: String, value: String, accent: Bool) -> some View {
        HStack {
            Text(label)
                .font(.footnote)
                .foregroundStyle(RoyalTokens.champagneText.opacity(accent ? 0.95 : 0.72))
            Spacer()
            Text(value)
                .font(.footnote.weight(accent ? .bold : .medium))
                .foregroundStyle(accent ? RoyalTokens.softGold : RoyalTokens.champagneText)
                .monospacedDigit()
        }
    }
}
