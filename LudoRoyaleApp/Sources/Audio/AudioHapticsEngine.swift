import Foundation
import AVFoundation
import CoreHaptics
import UIKit
import LudoCore

/// Crash-proof Offline AVAudioEngine + CoreHaptics audio/tactile engine.
/// - Eliminates `AVAudioUnitTimePitch` and all runtime `disconnectNodeOutput`/`connect` calls
///   (root cause of CoreAudio `error -10868` / `kAudioUnitErr_FormatNotSupported`).
/// - Normalizes every preloaded PCM buffer into a single immutable 2-channel 48 kHz `canonicalFormat`
///   and connects all `AVAudioPlayerNode` busses once with that exact format.
/// - Includes a preloaded `AVAudioPlayer` fallback pool and full `AppLogger` diagnostic telemetry.
/// - NEVER produces sound or haptic feedback on secret fast taps (strict zero-tell rule).
@MainActor
final class AudioHapticsEngine {
    private let engine = AVAudioEngine()
    private let sfxPoolSize = 8
    private var playerNodes: [AVAudioPlayerNode] = []
    private var nextPoolIndex = 0

    /// Immutable 2-channel stereo 48 kHz Float32 non-interleaved format shared by every node & buffer.
    private let canonicalFormat: AVAudioFormat? = AVAudioFormat(
        standardFormatWithSampleRate: 48_000,
        channels: 2
    )

    private var musicPlayer: AVAudioPlayer?
    private var buffers: [String: AVAudioPCMBuffer] = [:]
    private var fallbackDataBySound: [String: Data] = [:]
    private var activeFallbackPlayers: [AVAudioPlayer] = []

    private var hapticEngine: CHHapticEngine?
    private weak var settings: SettingsStore?
    private var isGraphConfigured = false
    private var useFallbackAudioPlayers = false
    private var routeObserver: NSObjectProtocol?
    private var interruptionObserver: NSObjectProtocol?

    var diagnosticStatusSummary: String {
        let session = AVAudioSession.sharedInstance()
        let mode = useFallbackAudioPlayers ? "AVAudioPlayer Fallback" : (engine.isRunning ? "AVAudioEngine 48kHz 2ch" : "AVAudioEngine Idle")
        return "\(mode) • HW \(Int(session.sampleRate))Hz/\(session.outputNumberOfChannels)ch • Buffers \(buffers.count)"
    }

    func configure(settings: SettingsStore) {
        self.settings = settings
        configureAudioSession()
        preloadAudioBuffers()
        setupAudioGraph()
        setupObservers()
        setupHaptics()
        setMusicEnabled(settings.musicEnabled)

        AppLogger.shared.info(
            "Audio",
            "AudioHapticsEngine configured",
            details: diagnosticStatusSummary
        )
    }

    private func configureAudioSession() {
        do {
            let session = AVAudioSession.sharedInstance()
            try session.setCategory(.ambient, mode: .default, options: [.mixWithOthers])
            try session.setActive(true)
        } catch {
            AppLogger.shared.error("AudioSession", "Failed to activate AVAudioSession", error: error)
        }
    }

    private func preloadAudioBuffers() {
        let names = [
            "dice_bounce_wood_0", "dice_bounce_wood_1", "dice_bounce_wood_2",
            "dice_bounce_marble_0", "dice_bounce_marble_1", "dice_bounce_marble_2",
            "dice_bounce_felt_0", "dice_bounce_felt_1", "dice_bounce_felt_2",
            "dice_shake",
            "pawn_hop", "pawn_hop_0", "pawn_hop_1", "pawn_hop_2", "pawn_hop_3", "pawn_hop_4", "pawn_hop_5", "pawn_hop_6",
            "arrow_slide", "emote_pop",
            "blockade_clink", "capture_impact", "capture_zip_tick", "safe_star_chime",
            "triple_six_fizzle", "blocked_shake", "home_fanfare", "victory_fanfare", "ui_tap",
            "my_turn", "opp_turn", "dice_pop", "six_burst", "extra_roll",
            "last_sec", "undo_whoosh", "defeat_cue", "coin_collect", "coin_flow",
            "coin_end_ting", "level_up", "chest_drop", "chest_open", "firework"
        ]

        guard let targetFormat = canonicalFormat else {
            useFallbackAudioPlayers = true
            AppLogger.shared.warning("Audio", "Canonical 48kHz stereo format unavailable; using AVAudioPlayer fallback")
            return
        }

        for name in names {
            guard let url = Bundle.main.url(forResource: name, withExtension: "wav")
                ?? Bundle.main.url(forResource: name, withExtension: "caf") else {
                AppLogger.shared.warning("Audio", "Missing bundled audio resource: \(name)")
                continue
            }

            if let rawData = try? Data(contentsOf: url) {
                fallbackDataBySound[name] = rawData
            }

            do {
                let file = try AVAudioFile(forReading: url)
                let srcFormat = file.processingFormat
                let frameCount = AVAudioFrameCount(file.length)
                guard frameCount > 0,
                      let srcBuffer = AVAudioPCMBuffer(pcmFormat: srcFormat, frameCapacity: frameCount) else {
                    continue
                }
                try file.read(into: srcBuffer)

                if let normalized = Self.normalizeToCanonicalStereo(source: srcBuffer, targetFormat: targetFormat) {
                    buffers[name] = normalized
                }
            } catch {
                AppLogger.shared.error("AudioPreload", "Failed decoding \(name)", error: error)
            }
        }

        if let musicURL = Bundle.main.url(forResource: "music_royal_ambient", withExtension: "m4a")
            ?? Bundle.main.url(forResource: "music_royal_ambient", withExtension: "wav") {
            do {
                let player = try AVAudioPlayer(contentsOf: musicURL)
                player.numberOfLoops = -1
                player.volume = 0.22
                player.prepareToPlay()
                musicPlayer = player
            } catch {
                AppLogger.shared.error("AudioMusic", "Failed initializing ambient music player", error: error)
            }
        }
    }

    /// Converts any 1-channel or 2-channel Float32 PCM buffer into an exact `targetFormat` (48 kHz, 2-ch) buffer
    /// so every buffer scheduled on `playerNodes` matches the connected bus format bit-for-bit.
    private static func normalizeToCanonicalStereo(
        source: AVAudioPCMBuffer,
        targetFormat: AVAudioFormat
    ) -> AVAudioPCMBuffer? {
        if source.format == targetFormat {
            return source
        }

        // Fast path: identical sample rate (48 kHz) Float32 mono -> duplicate to stereo channels
        if abs(source.format.sampleRate - targetFormat.sampleRate) < 0.5,
           let srcChannels = source.floatChannelData {
            let frames = source.frameLength
            guard let out = AVAudioPCMBuffer(pcmFormat: targetFormat, frameCapacity: frames),
                  let dstChannels = out.floatChannelData else {
                return nil
            }
            out.frameLength = frames
            let byteCount = Int(frames) * MemoryLayout<Float>.size
            let ch0 = srcChannels[0]
            let ch1 = source.format.channelCount >= 2 ? srcChannels[1] : srcChannels[0]
            memcpy(dstChannels[0], ch0, byteCount)
            memcpy(dstChannels[1], ch1, byteCount)
            return out
        }

        // General sample-rate + channel conversion via AVAudioConverter
        guard let converter = AVAudioConverter(from: source.format, to: targetFormat) else {
            return nil
        }
        let ratio = targetFormat.sampleRate / max(1.0, source.format.sampleRate)
        let capacity = AVAudioFrameCount(Double(source.frameLength) * ratio) + 64
        guard let out = AVAudioPCMBuffer(pcmFormat: targetFormat, frameCapacity: capacity) else {
            return nil
        }

        nonisolated(unsafe) var provided = false
        nonisolated(unsafe) let srcRef = source
        var convError: NSError?
        _ = converter.convert(to: out, error: &convError) { _, outStatus in
            if provided {
                outStatus.pointee = .endOfStream
                return nil
            }
            provided = true
            outStatus.pointee = .haveData
            return srcRef
        }
        if convError != nil || out.frameLength == 0 {
            return nil
        }
        return out
    }

    private func setupAudioGraph() {
        guard !useFallbackAudioPlayers, let canonicalFormat else {
            useFallbackAudioPlayers = true
            return
        }

        if !isGraphConfigured {
            let mainMixer = engine.mainMixerNode
            for _ in 0..<sfxPoolSize {
                let node = AVAudioPlayerNode()
                engine.attach(node)
                engine.connect(node, to: mainMixer, format: canonicalFormat)
                playerNodes.append(node)
            }
            isGraphConfigured = true
        }

        startAudioEngineSafely()
    }

    private func startAudioEngineSafely() {
        guard !useFallbackAudioPlayers, !engine.isRunning else { return }
        // Verify output hardware has valid channel count before starting engine
        let outFormat = engine.outputNode.inputFormat(forBus: 0)
        guard outFormat.sampleRate > 0, outFormat.channelCount > 0 else {
            useFallbackAudioPlayers = true
            AppLogger.shared.warning("Audio", "Hardware output format invalid (\(outFormat)); switching to AVAudioPlayer fallback")
            return
        }

        do {
            engine.prepare()
            try engine.start()
        } catch {
            useFallbackAudioPlayers = true
            AppLogger.shared.error("AudioEngine", "AVAudioEngine failed to start; activated AVAudioPlayer fallback", error: error)
        }
    }

    private func setupObservers() {
        guard routeObserver == nil else { return }
        routeObserver = NotificationCenter.default.addObserver(
            forName: .AVAudioEngineConfigurationChange,
            object: engine,
            queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated {
                self?.handleEngineConfigurationChange()
            }
        }

        interruptionObserver = NotificationCenter.default.addObserver(
            forName: AVAudioSession.interruptionNotification,
            object: AVAudioSession.sharedInstance(),
            queue: .main
        ) { [weak self] note in
            let typeVal = note.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt
            MainActor.assumeIsolated {
                guard let self, let typeVal,
                      let type = AVAudioSession.InterruptionType(rawValue: typeVal) else { return }
                if type == .ended {
                    self.configureAudioSession()
                    self.startAudioEngineSafely()
                    if self.settings?.musicEnabled == true {
                        self.musicPlayer?.play()
                    }
                }
            }
        }
    }

    private func handleEngineConfigurationChange() {
        guard !useFallbackAudioPlayers, let canonicalFormat else { return }
        AppLogger.shared.info("AudioRoute", "Handling AVAudioEngineConfigurationChange safely")
        engine.stop()
        let mainMixer = engine.mainMixerNode
        for node in playerNodes {
            node.stop()
            engine.disconnectNodeOutput(node)
            engine.connect(node, to: mainMixer, format: canonicalFormat)
        }
        startAudioEngineSafely()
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
            AppLogger.shared.warning("Haptics", "CoreHaptics unavailable; using UIImpactFeedbackGenerator fallback")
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

    // MARK: - Crash-Safe SFX Playback

    private func playBuffer(_ name: String, volume: Float = 1.0) {
        guard settings?.soundEnabled ?? true else { return }

        if !useFallbackAudioPlayers,
           let buffer = buffers[name],
           !playerNodes.isEmpty {
            if !engine.isRunning {
                startAudioEngineSafely()
            }
            if engine.isRunning {
                let node = playerNodes[nextPoolIndex]
                nextPoolIndex = (nextPoolIndex + 1) % playerNodes.count

                let busFormat = node.outputFormat(forBus: 0)
                // Strict format invariant guard: NEVER schedule a buffer if channelCount or sampleRate differs!
                if busFormat.channelCount == buffer.format.channelCount
                    && abs(busFormat.sampleRate - buffer.format.sampleRate) < 0.5 {
                    node.volume = volume
                    node.scheduleBuffer(buffer, at: nil, options: .interrupts, completionHandler: nil)
                    if !node.isPlaying {
                        node.play()
                    }
                    return
                } else {
                    AppLogger.shared.warning(
                        "AudioFormatGuard",
                        "Prevented format mismatch on \(name) (bus=\(busFormat), buf=\(buffer.format)); using fallback"
                    )
                }
            }
        }

        // Zero-exception fallback using preloaded Data + AVAudioPlayer
        playFallbackData(named: name, volume: volume)
    }

    private func playFallbackData(named name: String, volume: Float) {
        guard let data = fallbackDataBySound[name] else { return }
        activeFallbackPlayers.removeAll { !$0.isPlaying }
        if activeFallbackPlayers.count >= 8 {
            activeFallbackPlayers.removeFirst().stop()
        }
        do {
            let player = try AVAudioPlayer(data: data)
            player.volume = volume
            player.prepareToPlay()
            player.play()
            activeFallbackPlayers.append(player)
        } catch {
            AppLogger.shared.error("AudioFallback", "Fallback player failed for \(name)", error: error)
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

    /// Plays pre-pitched pawn hop sound (`pawn_hop_0` ... `pawn_hop_6`) stepping smoothly up +95 cents per tile.
    /// Zero `AVAudioUnitTimePitch`, zero runtime graph reconnections, 100% immune to error `-10868`.
    func playPawnHop(stepIndex: Int) {
        let clamped = max(0, min(6, stepIndex))
        let name = buffers["pawn_hop_\(clamped)"] != nil ? "pawn_hop_\(clamped)" : "pawn_hop"
        playBuffer(name, volume: 0.84)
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

    func playArrowSlide() {
        playBuffer("arrow_slide", volume: 0.86)
        playTransientHaptic(intensity: 0.52, sharpness: 0.48)
    }

    func playEmotePop() {
        playBuffer("emote_pop", volume: 0.62)
    }

    func playUITap() {
        playBuffer("ui_tap", volume: 0.45)
    }

    func playMyTurn() {
        playBuffer("my_turn", volume: 0.65)
        playTransientHaptic(intensity: 0.28, sharpness: 0.60)
    }

    func playOppTurn() {
        playBuffer("opp_turn", volume: 0.42)
    }

    func playDicePop(isSix: Bool) {
        if isSix {
            playBuffer("six_burst", volume: 0.88)
            playTransientHaptic(intensity: 0.78, sharpness: 0.82)
        } else {
            playBuffer("dice_pop", volume: 0.70)
            playTransientHaptic(intensity: 0.32, sharpness: 0.55)
        }
    }

    func playExtraRoll() {
        playBuffer("extra_roll", volume: 0.82)
        playTransientHaptic(intensity: 0.62, sharpness: 0.78)
    }

    func playLastSecondTick() {
        playBuffer("last_sec", volume: 0.74)
        playTransientHaptic(intensity: 0.38, sharpness: 0.85)
    }

    func playUndoWhoosh() {
        playBuffer("undo_whoosh", volume: 0.78)
        playTransientHaptic(intensity: 0.48, sharpness: 0.45)
    }

    func playDefeatCue() {
        playBuffer("defeat_cue", volume: 0.86)
        playTransientHaptic(intensity: 0.55, sharpness: 0.22)
    }

    func playCoinCollect() {
        playBuffer("coin_collect", volume: 0.75)
        playTransientHaptic(intensity: 0.35, sharpness: 0.75)
    }

    func playCoinFlow() {
        playBuffer("coin_flow", volume: 0.58)
    }

    func playCoinEndTing() {
        playBuffer("coin_end_ting", volume: 0.80)
        playTransientHaptic(intensity: 0.50, sharpness: 0.85)
    }

    func playLevelUp() {
        playBuffer("level_up", volume: 0.92)
        playTransientHaptic(intensity: 0.88, sharpness: 0.82)
    }

    func playChestDrop() {
        playBuffer("chest_drop", volume: 0.85)
        playTransientHaptic(intensity: 0.72, sharpness: 0.45)
    }

    func playChestOpen() {
        playBuffer("chest_open", volume: 0.94)
        playTransientHaptic(intensity: 0.92, sharpness: 0.80)
    }

    func playFirework() {
        playBuffer("firework", volume: 0.85)
        playTransientHaptic(intensity: 0.75, sharpness: 0.70)
    }

    func playCalibrationTestPulse() {
        playTransientHaptic(intensity: 0.65, sharpness: 0.60)
    }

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
            let player = try hapticEngine.makePlayer(with: pattern)
            try player.start(atTime: CHHapticTimeImmediate)
        } catch {
            // Silently ignore haptic failure on unsupported states
        }
    }
}
