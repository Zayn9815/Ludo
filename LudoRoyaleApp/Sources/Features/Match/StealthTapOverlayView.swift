import SwiftUI
import UIKit
import LudoCore

/// Invisible Stealth Bezel / Edge Zone raw touch-down overlay.
/// - Implements custom `hitTest(_:with:)` so ANY touch outside the active Stealth Zone rect(s)
///   OR outside Stage 1 rolling (`0 < t <= T_lock`) passes straight through to the 3D board & HUD.
/// - Fires immediately on raw `touchesBegan` (`CACurrentMediaTime() * 1000.0`, `delaysTouchesBegan = false`).
/// - Respects `safeAreaInsets.bottom` so it never fights the iOS Home Indicator swipe-up gesture.
/// - Produces ZERO visual, audio, or haptic tells on any touch.
struct StealthTapOverlayView: UIViewRepresentable {
    let isActive: Bool
    let placement: StealthZonePlacement
    let onStealthTouchDownMs: (Double) -> Void

    func makeUIView(context: Context) -> StealthBezelUIView {
        let view = StealthBezelUIView()
        view.backgroundColor = .clear
        view.isOpaque = false
        view.isMultipleTouchEnabled = true
        view.isActive = isActive
        view.placement = placement
        view.onStealthTouchDownMs = onStealthTouchDownMs
        return view
    }

    func updateUIView(_ uiView: StealthBezelUIView, context: Context) {
        uiView.isActive = isActive
        uiView.placement = placement
        uiView.onStealthTouchDownMs = onStealthTouchDownMs
    }

    final class StealthBezelUIView: UIView {
        var isActive: Bool = false
        var placement: StealthZonePlacement = .lowerBottomStrip
        var onStealthTouchDownMs: ((Double) -> Void)?

        override func hitTest(_ point: CGPoint, with event: UIEvent?) -> UIView? {
            guard isActive else { return nil }
            for rect in activeZoneRects() {
                if rect.contains(point) {
                    return self
                }
            }
            return nil
        }

        override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
            super.touchesBegan(touches, with: event)
            guard isActive else { return }
            let nowMs = CACurrentMediaTime() * 1000.0
            onStealthTouchDownMs?(nowMs)
        }

        private func activeZoneRects() -> [CGRect] {
            let b = bounds
            // Stay cleanly clear of the iOS Home Indicator gesture inset at the bottom edge
            let bottomSafe = max(safeAreaInsets.bottom, 16)
            switch placement {
            case .lowerBottomStrip:
                let stripHeight: CGFloat = 54
                return [
                    CGRect(
                        x: 0,
                        y: b.height - bottomSafe - stripHeight,
                        width: b.width,
                        height: stripHeight
                    )
                ]
            case .bottomLeftRail:
                let railHeight = b.height * 0.42
                return [
                    CGRect(
                        x: 0,
                        y: b.height - bottomSafe - railHeight,
                        width: 56,
                        height: railHeight
                    )
                ]
            case .bottomRightRail:
                let railHeight = b.height * 0.42
                return [
                    CGRect(
                        x: b.width - 56,
                        y: b.height - bottomSafe - railHeight,
                        width: 56,
                        height: railHeight
                    )
                ]
            case .bothSideLowerRails:
                let railHeight = b.height * 0.42
                return [
                    CGRect(
                        x: 0,
                        y: b.height - bottomSafe - railHeight,
                        width: 52,
                        height: railHeight
                    ),
                    CGRect(
                        x: b.width - 52,
                        y: b.height - bottomSafe - railHeight,
                        width: 52,
                        height: railHeight
                    )
                ]
            }
        }
    }
}
