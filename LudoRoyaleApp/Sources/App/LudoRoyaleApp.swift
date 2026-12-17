import SwiftUI
import LudoCore

@main
struct LudoRoyaleApp: App {
    var body: some Scene {
        WindowGroup {
            BootstrapRootView()
        }
    }
}

private struct BootstrapRootView: View {
    private let sampleTiming = TapTimingConfig.default

    var body: some View {
        ZStack {
            Color(red: 0.05, green: 0.09, blue: 0.18)
                .ignoresSafeArea()
            VStack(spacing: 12) {
                Image(systemName: "crown.fill")
                    .font(.system(size: 44, weight: .semibold))
                    .foregroundStyle(Color(red: 0.92, green: 0.75, blue: 0.34))
                    .accessibilityHidden(true)
                Text("Ludo Royale")
                    .font(.title.bold())
                    .foregroundStyle(.white)
                Text("Core Engine Online — \(BoardMath.outerTrackCount) Track Squares")
                    .font(.subheadline)
                    .foregroundStyle(.white.opacity(0.75))
                    .monospacedDigit()
                Text("Roll Timing: \(sampleTiming.totalRollDurationMs) ms")
                    .font(.footnote)
                    .foregroundStyle(.white.opacity(0.6))
                    .monospacedDigit()
            }
            .padding(24)
        }
        .preferredColorScheme(.dark)
    }
}
