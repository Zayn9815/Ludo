import Foundation
import Observation
import LudoCore

enum ActiveSheetDestination: Identifiable, Equatable {
    case matchSetup(PlayMode, RuleVariant)
    case vault
    case profile
    case settings(inMatch: Bool)
    case logs

    var id: String {
        switch self {
        case .matchSetup(let mode, let variant): return "setup_\(mode.rawValue)_\(variant.rawValue)"
        case .vault: return "vault"
        case .profile: return "profile"
        case .settings(let inMatch): return "settings_\(inMatch)"
        case .logs: return "logs"
        }
    }
}

/// Root app coordinator managing Lobby <-> Live Match routing, Offline Profile, modal sheets, and `AppLogger` lifecycle events.
@MainActor
@Observable
final class AppCoordinator {
    let settings = SettingsStore()
    let profileStore = OfflineProfileStore()
    let audio = AudioHapticsEngine()

    var activeMatchViewModel: MatchViewModel?
    var presentedSheet: ActiveSheetDestination?

    var isBackground3DPaused: Bool {
        presentedSheet != nil
    }

    init() {
        _ = AppLogger.shared
        settings.onMusicToggleChanged = { [weak self] enabled in
            self?.audio.setMusicEnabled(enabled)
        }
        audio.configure(settings: settings)
    }

    func startNewMatch(config: MatchConfig) {
        let state = MatchState(config: config)
        settings.saveMatchSnapshot(state)
        AppLogger.shared.game("Navigation", "Launching new match (\(config.variant.title), \(config.playMode.title))")
        let vm = MatchViewModel(
            initialState: state,
            settings: settings,
            profileStore: profileStore,
            audio: audio
        )
        activeMatchViewModel = vm
        presentedSheet = nil
    }

    func resumeSavedMatch() {
        guard let saved = settings.reloadSavedMatch() else {
            AppLogger.shared.warning("Persistence", "Attempted to resume match, but no saved snapshot was found")
            return
        }
        AppLogger.shared.game("Navigation", "Resuming saved match at Turn \(saved.turnNumber)")
        let vm = MatchViewModel(
            initialState: saved,
            settings: settings,
            profileStore: profileStore,
            audio: audio
        )
        activeMatchViewModel = vm
        presentedSheet = nil
    }

    func exitMatchToLobby() {
        if let vm = activeMatchViewModel {
            vm.pauseForExit()
            settings.saveMatchSnapshot(vm.matchState)
            AppLogger.shared.game("Navigation", "Saved match and returned to Lobby")
        }
        activeMatchViewModel = nil
        presentedSheet = nil
    }
}
