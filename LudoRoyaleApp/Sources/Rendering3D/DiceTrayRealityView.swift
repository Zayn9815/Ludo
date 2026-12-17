import SwiftUI
import UIKit
import RealityKit
import LudoCore

/// Reports each active corner's `75x66 pt` Dice Pod slot frame in `"MatchRootSpace"` so a single
/// persistent, pre-warmed `DiceTrayRealityView` floats smoothly to the active corner without ever unmounting `RealityView`.
struct CornerDiceSlotFramesKey: PreferenceKey {
    static let defaultValue: [Seat: CGRect] = [:]

    static func reduce(value: inout [Seat: CGRect], nextValue: () -> [Seat: CGRect]) {
        value.merge(nextValue()) { _, latest in latest }
    }
}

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

/// Owns the persistent, pre-warmed 3D RealityKit Dice Pod scene for the entire match lifecycle.
/// Strongly retains its `EventSubscription` and never unmounts during turn changes or `Tap 0` roll starts.
@MainActor
final class DiceTraySceneController {
    let rootAnchor = AnchorEntity(world: .zero)
    private var dieEntity: ModelEntity?
    private var shadowEntity: ModelEntity?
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

        // Precision 26° close-up framing so the beveled 0.16m die fills ~80% of the pod interior at rest
        // without clipping top corners during Stage 1 hops.
        let camera = PerspectiveCamera()
        camera.camera.fieldOfViewInDegrees = 26.0
        camera.look(at: SIMD3(0, 0.082, 0), from: SIMD3(0, 0.60, 0.125), relativeTo: nil)
        rootAnchor.addChild(camera)

        let keyLight = DirectionalLight()
        keyLight.light.color = .white
        keyLight.light.intensity = 3100
        keyLight.look(at: SIMD3(0, 0.08, 0), from: SIMD3(-0.38, 1.05, 0.48), relativeTo: nil)
        rootAnchor.addChild(keyLight)

        let fillLight = DirectionalLight()
        fillLight.light.color = UIColor(red: 0.92, green: 0.95, blue: 1.0, alpha: 1.0)
        fillLight.light.intensity = 1700
        fillLight.look(at: SIMD3(0, 0.08, 0), from: SIMD3(0.48, 0.85, -0.35), relativeTo: nil)
        rootAnchor.addChild(fillLight)

        let rimLight = DirectionalLight()
        rimLight.light.color = UIColor(red: 1.0, green: 0.92, blue: 0.74, alpha: 1.0)
        rimLight.light.intensity = 1350
        rimLight.look(at: SIMD3(0, 0.08, 0), from: SIMD3(0.0, 0.55, -0.85), relativeTo: nil)
        rootAnchor.addChild(rimLight)

        // Dynamic soft contact shadow disc beneath the 3D die
        let shadowMesh = MeshResource.generateCylinder(height: 0.001, radius: 0.092)
        var shadowMat = UnlitMaterial(color: UIColor.black.withAlphaComponent(0.42))
        shadowMat.blending = .transparent(opacity: .init(floatLiteral: 0.42))
        let shadow = ModelEntity(mesh: shadowMesh, materials: [shadowMat])
        shadow.position = SIMD3(0, 0.001, 0)
        rootAnchor.addChild(shadow)
        shadowEntity = shadow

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

        if let shadow = shadowEntity {
            let lift = max(0.0, sample.position.y - 0.08)
            let shrink = max(0.62, 1.0 - lift * 3.8)
            shadow.position = SIMD3(sample.position.x * 0.85, 0.001, sample.position.z * 0.85)
            shadow.scale = SIMD3(shrink, 1.0, shrink)
        }
    }

    func applyTheme(diceTheme: DiceTheme) {
        guard activeDiceTheme != diceTheme, let die = dieEntity else { return }
        activeDiceTheme = diceTheme
        die.model?.materials = [DiceTextureAtlasBuilder.makeDiceMaterial(for: diceTheme)]
    }

    func tearDown() {
        updateSubscription?.cancel()
        updateSubscription = nil
        shadowEntity?.removeFromParent()
        shadowEntity = nil
        dieEntity?.removeFromParent()
        dieEntity = nil
        isBuilt = false
    }
}

/// Single persistent, pre-warmed active player speech-bubble 3D Dice Pod (`75x66 pt`).
/// - NEVER unmounts `RealityView` when `showIdleCrownBadge` toggles or when turns switch corners!
/// - Uses `.opacity(showIdleCrownBadge ? 1 : 0)` on `LudoStarIdleCrownDieView` so `Tap 0` (`touchesBegan`)
///   reveals the warm 60/120fps Metal die in `< 1 ms` with zero stall and zero lost `firstTapMaxMs` budget.
struct DiceTrayRealityView: View {
    static let podWidth: CGFloat = 75
    static let podHeight: CGFloat = 66
    static let pointerWidth: CGFloat = 9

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

        ZStack {
            LudoStarSpeechPodShape(pointerOnLeft: pointerOnLeft)
                .fill(podColor)
                .overlay(
                    LudoStarSpeechPodShape(pointerOnLeft: pointerOnLeft)
                        .stroke(Color.white.opacity(canRoll ? 0.45 : 0.18), lineWidth: 1.2)
                )
                .shadow(color: podColor.opacity(0.55), radius: canRoll ? 6 : 2, x: 0, y: 2)

            // Recessed inner silver-slate dice well + permanently mounted live 3D RealityKit die
            ZStack {
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(
                        LinearGradient(
                            colors: [
                                Color(red: 0.25, green: 0.23, blue: 0.30),
                                Color(red: 0.14, green: 0.12, blue: 0.18)
                            ],
                            startPoint: .top,
                            endPoint: .bottom
                        )
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .strokeBorder(Color.black.opacity(0.45), lineWidth: 1)
                    )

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

                // Authentic Ludo Star "Ready to Roll" silver-ivory crown block overlaid via opacity (zero RealityView unmount!)
                LudoStarIdleCrownDieView()
                    .opacity(showIdleCrownBadge ? 1.0 : 0.0)
                    .allowsHitTesting(false)
            }
            .allowsHitTesting(false)
            .padding(.top, 5)
            .padding(.bottom, 5)
            .padding(.leading, pointerOnLeft ? (Self.pointerWidth + 5) : 5)
            .padding(.trailing, pointerOnLeft ? 5 : (Self.pointerWidth + 5))

            // Instant zero-delay touch-down surface (`touchesBegan` + `CACurrentMediaTime()`)
            RawTouchDownSurface(onTouchDownMs: onTouchDown)
        }
        .frame(width: Self.podWidth, height: Self.podHeight)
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
                            Color(red: 0.94, green: 0.95, blue: 0.99),
                            Color(red: 0.72, green: 0.74, blue: 0.83)
                        ],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .strokeBorder(Color.white.opacity(0.75), lineWidth: 1.5)
                )
                .shadow(color: .black.opacity(0.38), radius: 2, x: 0, y: 2)

            Image(systemName: "crown.fill")
                .font(.system(size: 22, weight: .bold))
                .foregroundStyle(Color(red: 0.28, green: 0.29, blue: 0.36))
        }
        .padding(3)
    }
}

/// Dimmed speech-bubble pod displaying an inactive player's last rolled face (`IMG_1410.png`),
/// or a crisp mini rolled-die chip (`[6]`, `[6, 4]`) in the corner player's queued dice tray.
struct StaticBeveledDieFaceView: View {
    let face: Int
    var dimmed: Bool = false
    var crimsonBurned: Bool = false

    var body: some View {
        GeometryReader { geo in
            let w = geo.size.width
            let pipR = (face == 1) ? w * 0.13 : w * 0.098
            let pipColor: Color = crimsonBurned
                ? .white
                : ((face == 1 || face == 4) && !dimmed
                    ? Color(red: 0.82, green: 0.12, blue: 0.16)
                    : Color(red: 0.16, green: 0.17, blue: 0.22))

            ZStack {
                RoundedRectangle(cornerRadius: w * 0.22, style: .continuous)
                    .fill(
                        LinearGradient(
                            colors: crimsonBurned
                                ? [Color(red: 0.95, green: 0.22, blue: 0.20), Color(red: 0.62, green: 0.08, blue: 0.10)]
                                : (dimmed
                                    ? [Color(red: 0.56, green: 0.57, blue: 0.62), Color(red: 0.40, green: 0.41, blue: 0.46)]
                                    : [Color(red: 0.98, green: 0.98, blue: 1.0), Color(red: 0.82, green: 0.84, blue: 0.91)]),
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: w * 0.22, style: .continuous)
                            .strokeBorder(Color.white.opacity(dimmed ? 0.22 : 0.78), lineWidth: 1)
                    )

                ForEach(Array(pipPositions(for: face).enumerated()), id: \.offset) { _, pt in
                    Circle()
                        .fill(pipColor)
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
