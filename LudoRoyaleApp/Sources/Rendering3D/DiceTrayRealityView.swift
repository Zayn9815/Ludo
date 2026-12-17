import SwiftUI
import UIKit
import RealityKit
import LudoCore

/// Speech-bubble container shape matching Ludo Star's per-corner Dice Pod (`IMG_1406`, `IMG_1409`–`IMG_1412`),
/// with a triangular pointer aimed left or right toward the corner player's circular avatar.
struct LudoStarSpeechPodShape: Shape {
    let pointerOnLeft: Bool

    func path(in rect: CGRect) -> Path {
        let pointerWidth: CGFloat = 9
        let pointerHeight: CGFloat = 14
        let boxRect = pointerOnLeft
            ? CGRect(x: rect.minX + pointerWidth, y: rect.minY, width: rect.width - pointerWidth, height: rect.height)
            : CGRect(x: rect.minX, y: rect.minY, width: rect.width - pointerWidth, height: rect.height)

        var path = Path(roundedRect: boxRect, cornerRadius: 13, style: .continuous)
        let midY = boxRect.midY

        var tri = Path()
        if pointerOnLeft {
            tri.move(to: CGPoint(x: rect.minX, y: midY))
            tri.addLine(to: CGPoint(x: boxRect.minX + 2, y: midY - pointerHeight * 0.5))
            tri.addLine(to: CGPoint(x: boxRect.minX + 2, y: midY + pointerHeight * 0.5))
        } else {
            tri.move(to: CGPoint(x: rect.maxX, y: midY))
            tri.addLine(to: CGPoint(x: boxRect.maxX - 2, y: midY - pointerHeight * 0.5))
            tri.addLine(to: CGPoint(x: boxRect.maxX - 2, y: midY + pointerHeight * 0.5))
        }
        tri.closeSubpath()
        path.addPath(tri)
        return path
    }
}

/// Owns the active player's 3D RealityKit Dice Pod scene.
/// Strongly retains its `EventSubscription` and tears down cleanly when the turn moves to the next corner.
@MainActor
final class DiceTraySceneController {
    let rootAnchor = AnchorEntity(world: .zero)
    private var dieEntity: ModelEntity?
    private var activeDiceTheme: DiceTheme?
    private var isBuilt = false
    private var updateSubscription: EventSubscription?

    var isPaused: Bool = false

    func buildSceneIfNeeded(animator: DiceRollPhysicsAnimator, diceTheme: DiceTheme) {
        guard !isBuilt else {
            applyTheme(diceTheme: diceTheme)
            return
        }
        isBuilt = true

        // Crisp close-up camera filling the corner Dice Pod cleanly so pips and 3D tumble read effortlessly
        let camera = PerspectiveCamera()
        camera.camera.fieldOfViewInDegrees = 34
        camera.look(at: SIMD3(0, 0.085, 0), from: SIMD3(0, 0.48, 0.16), relativeTo: nil)
        rootAnchor.addChild(camera)

        let keyLight = DirectionalLight()
        keyLight.light.color = .white
        keyLight.light.intensity = 2600
        keyLight.look(at: .zero, from: SIMD3(-0.35, 0.95, 0.45), relativeTo: nil)
        rootAnchor.addChild(keyLight)

        let fillLight = DirectionalLight()
        fillLight.light.color = UIColor(red: 0.90, green: 0.94, blue: 1.0, alpha: 1.0)
        fillLight.light.intensity = 1350
        fillLight.look(at: .zero, from: SIMD3(0.45, 0.75, -0.40), relativeTo: nil)
        rootAnchor.addChild(fillLight)

        if let dieMesh = DiceTextureAtlasBuilder.sharedBeveledMesh() {
            let die = ModelEntity(mesh: dieMesh, materials: [DiceTextureAtlasBuilder.makeDiceMaterial(for: diceTheme)])
            die.position = animator.currentPosition
            die.orientation = animator.currentOrientation
            rootAnchor.addChild(die)
            dieEntity = die
            activeDiceTheme = diceTheme
        }
    }

    func retainUpdateSubscription(_ subscription: EventSubscription) {
        updateSubscription = subscription
    }

    func stepFrame(animator: DiceRollPhysicsAnimator) {
        guard !isPaused else { return }
        let sample = animator.tick()
        dieEntity?.position = sample.position
        dieEntity?.orientation = sample.orientation
    }

    func applyTheme(diceTheme: DiceTheme) {
        guard activeDiceTheme != diceTheme, let die = dieEntity else { return }
        activeDiceTheme = diceTheme
        die.model?.materials = [DiceTextureAtlasBuilder.makeDiceMaterial(for: diceTheme)]
    }

    func tearDown() {
        updateSubscription?.cancel()
        updateSubscription = nil
        dieEntity?.removeFromParent()
        dieEntity = nil
    }
}

/// Active player's glowing Ludo Star speech-bubble 3D Dice Pod (`IMG_1406`, `IMG_1409`, `IMG_1410`)
/// with raw `touchesBegan` zero-latency touch-down capture and zero visual/audio/haptic tells on secret taps.
struct DiceTrayRealityView: View {
    let animator: DiceRollPhysicsAnimator
    let cosmetics: EquippedCosmetics
    let seat: Seat
    let pointerOnLeft: Bool
    let showIdleCrownBadge: Bool
    let canRoll: Bool
    let isPaused: Bool
    let onTouchDown: (Double) -> Void

    @State private var sceneController = DiceTraySceneController()

    var body: some View {
        let podColor = RoyalTokens.color(for: seat)
        let pointerWidth: CGFloat = 9

        ZStack {
            LudoStarSpeechPodShape(pointerOnLeft: pointerOnLeft)
                .fill(podColor)
                .shadow(color: podColor.opacity(0.55), radius: canRoll ? 6 : 2, x: 0, y: 2)

            // Recessed inner silver-slate dice well + live 3D RealityKit die
            ZStack {
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(
                        LinearGradient(
                            colors: [
                                Color(red: 0.24, green: 0.22, blue: 0.28),
                                Color(red: 0.14, green: 0.12, blue: 0.17)
                            ],
                            startPoint: .top,
                            endPoint: .bottom
                        )
                    )

                if showIdleCrownBadge {
                    // Authentic Ludo Star "Ready to Roll" silver-ivory crown block (IMG_1406 & IMG_1410)
                    LudoStarIdleCrownDieView()
                } else {
                    RealityView { content in
                        content.camera = .virtual
                        sceneController.buildSceneIfNeeded(animator: animator, diceTheme: cosmetics.dice)
                        content.add(sceneController.rootAnchor)
                        let sub = content.subscribe(to: SceneEvents.Update.self) { [weak sceneController, weak animator] _ in
                            MainActor.assumeIsolated {
                                guard let sceneController, let animator else { return }
                                sceneController.stepFrame(animator: animator)
                            }
                        }
                        sceneController.retainUpdateSubscription(sub)
                    } update: { _ in
                        sceneController.isPaused = isPaused
                        sceneController.applyTheme(diceTheme: cosmetics.dice)
                    }
                    .clipShape(RoundedRectangle(cornerRadius: 9, style: .continuous))
                }
            }
            .allowsHitTesting(false)
            .padding(.top, 6)
            .padding(.bottom, 6)
            .padding(.leading, pointerOnLeft ? (pointerWidth + 6) : 6)
            .padding(.trailing, pointerOnLeft ? 6 : (pointerWidth + 6))

            // Instant zero-delay touch-down surface (`touchesBegan` + `CACurrentMediaTime()`)
            RawTouchDownSurface(onTouchDownMs: onTouchDown)
        }
        .frame(width: 75, height: 66)
        .onDisappear {
            sceneController.tearDown()
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(canRoll ? "Roll Dice for \(seat.defaultName)" : "\(seat.defaultName) Dice Pod")
        .accessibilityAddTraits(.isButton)
        .accessibilityAction {
            onTouchDown(CACurrentMediaTime() * 1000.0)
        }
    }
}

/// Sleek 3D-shaded beveled silver/ivory Crown die block displayed inside the active pod when waiting to roll (`IMG_1406`, `IMG_1410`).
struct LudoStarIdleCrownDieView: View {
    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(
                    LinearGradient(
                        colors: [
                            Color(red: 0.90, green: 0.91, blue: 0.96),
                            Color(red: 0.67, green: 0.69, blue: 0.78)
                        ],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .strokeBorder(Color.white.opacity(0.65), lineWidth: 1.5)
                )
                .shadow(color: .black.opacity(0.38), radius: 2, x: 0, y: 2)

            Image(systemName: "crown.fill")
                .font(.system(size: 20, weight: .bold))
                .foregroundStyle(Color(red: 0.30, green: 0.31, blue: 0.37))
        }
        .padding(4)
    }
}

/// Dimmed speech-bubble pod displaying an inactive player's last rolled face (`IMG_1410.png`),
/// or a crisp 22x22 mini rolled-die history badge (`IMG_1409`, `IMG_1411`).
struct StaticBeveledDieFaceView: View {
    let face: Int
    var dimmed: Bool = false

    var body: some View {
        GeometryReader { geo in
            let w = geo.size.width
            let pipR = (face == 1) ? w * 0.125 : w * 0.095
            ZStack {
                RoundedRectangle(cornerRadius: w * 0.20, style: .continuous)
                    .fill(
                        LinearGradient(
                            colors: dimmed
                                ? [Color(red: 0.56, green: 0.57, blue: 0.62), Color(red: 0.40, green: 0.41, blue: 0.46)]
                                : [Color(red: 0.92, green: 0.93, blue: 0.98), Color(red: 0.72, green: 0.74, blue: 0.84)],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: w * 0.20, style: .continuous)
                            .strokeBorder(Color.white.opacity(dimmed ? 0.20 : 0.65), lineWidth: 1)
                    )

                ForEach(Array(pipPositions(for: face).enumerated()), id: \.offset) { _, pt in
                    Circle()
                        .fill(Color(red: 0.20, green: 0.21, blue: 0.26))
                        .frame(width: pipR * 2, height: pipR * 2)
                        .position(x: pt.x * w, y: pt.y * w)
                }
            }
        }
    }

    private func pipPositions(for face: Int) -> [CGPoint] {
        let a: CGFloat = 0.27
        let m: CGFloat = 0.50
        let b: CGFloat = 0.73
        switch face {
        case 1: return [CGPoint(x: m, y: m)]
        case 2: return [CGPoint(x: b, y: a), CGPoint(x: a, y: b)]
        case 3: return [CGPoint(x: b, y: a), CGPoint(x: m, y: m), CGPoint(x: a, y: b)]
        case 4: return [CGPoint(x: a, y: a), CGPoint(x: b, y: a), CGPoint(x: a, y: b), CGPoint(x: b, y: b)]
        case 5: return [CGPoint(x: a, y: a), CGPoint(x: b, y: a), CGPoint(x: m, y: m), CGPoint(x: a, y: b), CGPoint(x: b, y: b)]
        default:
            return [
                CGPoint(x: a, y: a), CGPoint(x: m, y: a), CGPoint(x: b, y: a),
                CGPoint(x: a, y: b), CGPoint(x: m, y: b), CGPoint(x: b, y: b)
            ]
        }
    }
}

/// Low-level UIView touch-down receiver firing immediately on `touchesBegan` (`delaysTouchesBegan = false`)
/// with millisecond-exact `CACurrentMediaTime() * 1000.0` timestamps.
struct RawTouchDownSurface: UIViewRepresentable {
    let onTouchDownMs: (Double) -> Void

    func makeUIView(context: Context) -> TouchDownUIView {
        let view = TouchDownUIView()
        view.backgroundColor = .clear
        view.isMultipleTouchEnabled = true
        view.onTouchDownMs = onTouchDownMs
        return view
    }

    func updateUIView(_ uiView: TouchDownUIView, context: Context) {
        uiView.onTouchDownMs = onTouchDownMs
    }

    final class TouchDownUIView: UIView {
        var onTouchDownMs: ((Double) -> Void)?

        override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
            super.touchesBegan(touches, with: event)
            let nowMs = CACurrentMediaTime() * 1000.0
            onTouchDownMs?(nowMs)
        }
    }
}
