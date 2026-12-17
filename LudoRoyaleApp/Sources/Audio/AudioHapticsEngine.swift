import Foundation
import AVFoundation
import CoreHaptics
import UIKit
import LudoCore

/// Offline AVAudioEngine + CoreHaptics audio/tactile feedback engine.
/// Plays 48 kHz surface-matched dice bounces, pitch-stepping pawn hops, blockade clinks,
/// capture impacts, Home fanfares, and the warm royal ambient music loop.
/// NEVER produces sound or haptic feedback on secret fast taps (strict zero-tell rule).
@MainActor
final class AudioHapticsEngine {
    private let engine = AVAudioEngine()
    private let sfxPoolSize = 6
    private var playerNodes: [AVAudioPlayerNode] = []
    private var nextPoolIndex = 0

    private let hopPlayerNode = AVAudioPlayerNode()
    private let hopPitchUnit = AVAudioUnitTimePitch()

    private var musicPlayer: AVAudioPlayer?
    private var buffers: [String: AVAudioPCMBuffer] = [:]

    private var hapticEngine: CHHapticEngine?
    private weak var settings: SettingsStore?
    private var isAudioEngineStarted = false

    func configure(settings: SettingsStore) {
        self.settings = settings
        configureAudioSession()
        setupAudioGraph()
        setupHaptics()
        preloadAudioBuffers()
        setMusicEnabled(settings.musicEnabled)
    }

    private func configureAudioSession() {
        do {
            let session = AVAudioSession.sharedInstance()
            try session.setCategory(.ambient, mode: .default, options: [.mixWithOthers])
            try session.setActive(true)
        } catch {
            // Silently ignore on headless/simulator audio environments
        }
    }

    private func setupAudioGraph() {
        guard playerNodes.isEmpty else { return }

        let mainMixer = engine.mainMixerNode
        for _ in 0..<sfxPoolSize {
            let node = AVAudioPlayerNode()
            engine.attach(node)
            engine.connect(node, to: mainMixer, format: nil)
            playerNodes.append(node)
        }

        engine.attach(hopPlayerNode)
        engine.attach(hopPitchUnit)
        engine.connect(hopPlayerNode, to: hopPitchUnit, format: nil)
        engine.connect(hopPitchUnit, to: mainMixer, format: nil)

        startAudioEngineIfNeeded()
    }

    private func startAudioEngineIfNeeded() {
        guard !isAudioEngineStarted else { return }
        do {
            try engine.start()
            isAudioEngineStarted = true
        } catch {
            isAudioEngineStarted = false
        }
    }

    private func setupHaptics() {
        guard CHHapticEngine.capabilitiesForHardware().supportsHaptics else { return }
        do {
            let created = try CHHapticEngine()
            created.playsHapticsOnly = true
            created.stoppedHandler = { [weak self] _ in
                Task { @MainActor in
                    try? self?.hapticEngine?.start()
                }
            }
            created.resetHandler = { [weak self] in
                Task { @MainActor in
                    try? self?.hapticEngine?.start()
                }
            }
            try created.start()
            hapticEngine = created
        } catch {
            hapticEngine = nil
        }
    }

    private func preloadAudioBuffers() {
        let names = [
            "dice_bounce_wood_0", "dice_bounce_wood_1", "dice_bounce_wood_2",
            "dice_bounce_marble_0", "dice_bounce_marble_1", "dice_bounce_marble_2",
            "dice_bounce_felt_0", "dice_bounce_felt_1", "dice_bounce_felt_2",
            "dice_shake", "pawn_hop", "blockade_clink", "capture_impact",
            "capture_zip_tick", "safe_star_chime", "triple_six_fizzle",
            "blocked_shake", "home_fanfare", "victory_fanfare", "ui_tap"
        ]
        for name in names {
            if let url = Bundle.main.url(forResource: name, withExtension: "wav")
                ?? Bundle.main.url(forResource: name, withExtension: "caf") {
                if let file = try? AVAudioFile(forReading: url),
                   let buf = AVAudioPCMBuffer(pcmFormat: file.processingFormat, frameCapacity: AVAudioFrameCount(file.length)) {
                    try? file.read(into: buf)
                    buffers[name] = buf
                }
            }
        }

        if let musicURL = Bundle.main.url(forResource: "music_royal_ambient", withExtension: "m4a")
            ?? Bundle.main.url(forResource: "music_royal_ambient", withExtension: "wav") {
            if let player = try? AVAudioPlayer(contentsOf: musicURL) {
                player.numberOfLoops = -1
                player.volume = 0.24
                player.prepareToPlay()
                musicPlayer = player
            }
        }
    }

    // MARK: - Ambient Music

    func setMusicEnabled(_ enabled: Bool) {
        if enabled {
            musicPlayer?.play()
        } else {
            musicPlayer?.pause()
        }
    }

    // MARK: - SFX Playback

    private func playBuffer(_ name: String, volume: Float = 1.0) {
        guard settings?.soundEnabled ?? true else { return }
        guard let buffer = buffers[name], !playerNodes.isEmpty else { return }
        startAudioEngineIfNeeded()
        let node = playerNodes[nextPoolIndex]
        nextPoolIndex = (nextPoolIndex + 1) % playerNodes.count

        if node.outputFormat(forBus: 0).sampleRate != buffer.format.sampleRate {
            engine.disconnectNodeOutput(node)
            engine.connect(node, to: engine.mainMixerNode, format: buffer.format)
        }
        node.volume = volume
        node.scheduleBuffer(buffer, at: nil, options: .interrupts, completionHandler: nil)
        if !node.isPlaying {
            node.play()
        }
    }

    func playDiceShake() {
        playBuffer("dice_shake", volume: 0.72)
        playTransientHaptic(intensity: 0.45, sharpness: 0.40)
    }

    func playDiceBounce(surface: BoardSurfaceAcoustic, bounceIndex: Int, intensity: Float = 0.85) {
        let variant = abs(bounceIndex) % 3
        playBuffer("dice_bounce_\(surface.rawValue)_\(variant)", volume: intensity)
        let sharpness: Float = switch surface {
        case .marble: 0.85
        case .wood: 0.55
        case .felt: 0.28
        }
        playTransientHaptic(intensity: min(0.75, intensity * 0.65), sharpness: sharpness)
    }

    /// Plays pawn hop sound stepping slightly up in pitch per consecutive tile (`stepIndex: 0...5`).
    func playPawnHop(stepIndex: Int) {
        guard settings?.soundEnabled ?? true else {
            playTransientHaptic(intensity: 0.35, sharpness: 0.55)
            return
        }
        if let buffer = buffers["pawn_hop"] {
            startAudioEngineIfNeeded()
            if hopPlayerNode.outputFormat(forBus: 0).sampleRate != buffer.format.sampleRate {
                engine.disconnectNodeOutput(hopPlayerNode)
                engine.connect(hopPlayerNode, to: hopPitchUnit, format: buffer.format)
            }
            // Step +95 cents per hop for musical Ludo Star tile cadence
            hopPitchUnit.pitch = Float(min(stepIndex, 6)) * 95.0
            hopPlayerNode.volume = 0.82
            hopPlayerNode.scheduleBuffer(buffer, at: nil, options: .interrupts, completionHandler: nil)
            if !hopPlayerNode.isPlaying {
                hopPlayerNode.play()
            }
        }
        playTransientHaptic(intensity: 0.35, sharpness: 0.55)
    }

    func playBlockadeClink() {
        playBuffer("blockade_clink", volume: 0.85)
        playTransientHaptic(intensity: 0.68, sharpness: 0.85)
    }

    func playCaptureImpact() {
        playBuffer("capture_impact", volume: 0.95)
        playTransientHaptic(intensity: 0.95, sharpness: 0.75)
    }

    func playCaptureZipTick() {
        playBuffer("capture_zip_tick", volume: 0.55)
    }

    func playSafeStarChime() {
        playBuffer("safe_star_chime", volume: 0.80)
        playTransientHaptic(intensity: 0.45, sharpness: 0.70)
    }

    func playTripleSixFizzle() {
        playBuffer("triple_six_fizzle", volume: 0.85)
        playTransientHaptic(intensity: 0.60, sharpness: 0.25)
    }

    func playBlockedShake() {
        playBuffer("blocked_shake", volume: 0.75)
        playTransientHaptic(intensity: 0.55, sharpness: 0.35)
    }

    func playHomeFanfare() {
        playBuffer("home_fanfare", volume: 0.95)
        playTransientHaptic(intensity: 0.85, sharpness: 0.80)
    }

    func playVictoryFanfare() {
        playBuffer("victory_fanfare", volume: 1.0)
        playTransientHaptic(intensity: 1.0, sharpness: 0.85)
    }

    func playUITap() {
        playBuffer("ui_tap", volume: 0.45)
    }

    /// Standard haptic calibration test pulse invoked from ordinary Settings > Haptic Calibration tap.
    func playCalibrationTestPulse() {
        playTransientHaptic(intensity: 0.65, sharpness: 0.60)
    }

    /// Faint single turn-start haptic ONLY when the user explicitly opts into `Risk-Armed Micro-Tell`.
    func playRiskArmedMicroHaptic() {
        guard settings?.hapticsEnabled ?? true else { return }
        playTransientHaptic(intensity: 0.22, sharpness: 0.20)
    }

    private func playTransientHaptic(intensity: Float, sharpness: Float) {
        guard settings?.hapticsEnabled ?? true else { return }
        guard let hapticEngine else {
            let gen = UIImpactFeedbackGenerator(style: intensity > 0.7 ? .medium : .light)
            gen.impactOccurred(intensity: CGFloat(intensity))
            return
        }
        do {
            try hapticEngine.start()
            let event = CHHapticEvent(
                eventType: .hapticTransient,
                parameters: [
                    CHHapticEventParameter(parameterID: .hapticIntensity, value: intensity),
                    CHHapticEventParameter(parameterID: .hapticSharpness, value: sharpness)
                ],
                relativeTime: 0
            )
            let pattern = try CHHapticPattern(events: [event], parameters: [])
            let player = try hapticEngine.makePlayer(withPattern: pattern)
            try player.start(atTime: CHHapticTimeImmediate)
        } catch {
            // Ignore haptic failure in background/unsupported environments
        }
    }
}
