import Foundation
import Observation
import LudoCore

/// Persistent local preferences, equipped Vault cosmetics, match JSON autosave, and Director Panel config.
@MainActor
@Observable
final class SettingsStore {
    private enum Keys {
        static let soundEnabled = "ludo.soundEnabled"
        static let musicEnabled = "ludo.musicEnabled"
        static let hapticsEnabled = "ludo.hapticsEnabled"
        static let smartAutoMove = "ludo.smartAutoMove"
        static let gameSpeed = "ludo.gameSpeed"
        static let cosmetics = "ludo.cosmetics"
    }

    var soundEnabled: Bool {
        didSet { UserDefaults.standard.set(soundEnabled, forKey: Keys.soundEnabled) }
    }

    var musicEnabled: Bool {
        didSet {
            UserDefaults.standard.set(musicEnabled, forKey: Keys.musicEnabled)
            onMusicToggleChanged?(musicEnabled)
        }
    }

    var hapticsEnabled: Bool {
        didSet { UserDefaults.standard.set(hapticsEnabled, forKey: Keys.hapticsEnabled) }
    }

    var smartAutoMove: Bool {
        didSet { UserDefaults.standard.set(smartAutoMove, forKey: Keys.smartAutoMove) }
    }

    var gameSpeed: GameSpeed {
        didSet { UserDefaults.standard.set(gameSpeed.rawValue, forKey: Keys.gameSpeed) }
    }

    var cosmetics: EquippedCosmetics {
        didSet {
            if let data = try? JSONEncoder().encode(cosmetics) {
                UserDefaults.standard.set(data, forKey: Keys.cosmetics)
            }
        }
    }

    var directorConfig: DirectorConfig {
        didSet {
            persistDirectorConfig()
        }
    }

    /// Cached summary of an interrupted match available for one-tap Resume in the Royal Lobby.
    private(set) var savedMatchSummary: MatchState?

    var onMusicToggleChanged: ((Bool) -> Void)?

    private let autosaveURL: URL
    private let directorConfigURL: URL

    init() {
        let docs = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first
            ?? FileManager.default.temporaryDirectory
        self.autosaveURL = docs.appendingPathComponent("ludo_royale_active_match.json")
        self.directorConfigURL = docs.appendingPathComponent("ludo_royale_director_config.json")

        let defaults = UserDefaults.standard
        self.soundEnabled = defaults.object(forKey: Keys.soundEnabled) as? Bool ?? true
        self.musicEnabled = defaults.object(forKey: Keys.musicEnabled) as? Bool ?? false
        self.hapticsEnabled = defaults.object(forKey: Keys.hapticsEnabled) as? Bool ?? true
        self.smartAutoMove = defaults.object(forKey: Keys.smartAutoMove) as? Bool ?? true

        if let rawSpeed = defaults.string(forKey: Keys.gameSpeed),
           let parsedSpeed = GameSpeed(rawValue: rawSpeed) {
            self.gameSpeed = parsedSpeed
        } else {
            self.gameSpeed = .normal
        }

        if let cosData = defaults.data(forKey: Keys.cosmetics),
           let decoded = try? JSONDecoder().decode(EquippedCosmetics.self, from: cosData) {
            self.cosmetics = decoded
        } else {
            self.cosmetics = EquippedCosmetics()
        }

        self.directorConfig = MatchPersistence.loadDirectorConfig(from: directorConfigURL)
        self.savedMatchSummary = try? MatchPersistence.loadMatch(from: autosaveURL)
    }

    func saveMatchSnapshot(_ state: MatchState) {
        if state.turnPhase == .matchFinished {
            clearSavedMatch()
            return
        }
        try? MatchPersistence.saveMatch(state, to: autosaveURL)
        savedMatchSummary = state
    }

    func reloadSavedMatch() -> MatchState? {
        let loaded = try? MatchPersistence.loadMatch(from: autosaveURL)
        savedMatchSummary = loaded
        return loaded
    }

    func clearSavedMatch() {
        MatchPersistence.deleteSavedMatch(at: autosaveURL)
        savedMatchSummary = nil
    }

    func persistDirectorConfig() {
        try? MatchPersistence.saveDirectorConfig(directorConfig, to: directorConfigURL)
    }
}
