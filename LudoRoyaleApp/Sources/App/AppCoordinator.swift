import Foundation
import Observation
import LudoCore

enum ActiveSheetDestination: Identifiable, Equatable {
    case matchSetup(PlayMode, RuleVariant)
    case vault
    case settings(inMatch: Bool)

    var id: String {
        switch self {
        case .matchSetup(let mode, let variant): return "setup_\(mode.rawValue)_\(variant.rawValue)"
        case .vault: return "vault"
        case .settings(let inMatch): return "settings_\(inMatch)"
        }
    }
}

/// Root app coordinator managing Lobby <-> Live Match routing and modal sheet lifecycle
/// so background 3D RealityKit scenes pause cleanly while full sheets (like Vault/Settings) are open.
@MainActor
@Observable
final class AppCoordinator {
    let settings = SettingsStore()
    let audio = AudioHapticsEngine()

    var activeMatchViewModel: MatchViewModel?
    var presentedSheet: ActiveSheetDestination?

    var isBackground3DPaused: Bool {
        presentedSheet != nil
    }

    init() {
        settings.onMusicToggleChanged = { [weak self] enabled in
            self?.audio.setMusicEnabled(enabled)
        }
        audio.configure(settings: settings)
    }

    func startNewMatch(config: MatchConfig) {
        let state = MatchState(config: config)
        settings.saveMatchSnapshot(state)
        let vm = MatchViewModel(
            initialState: state,
            settings: settings,
            audio: audio
        )
        activeMatchViewModel = vm
        presentedSheet = nil
    }

    func resumeSavedMatch() {
        guard let saved = settings.reloadSavedMatch() else { return }
        let vm = MatchViewModel(
            initialState: saved,
            settings: settings,
            audio: audio
        )
        activeMatchViewModel = vm
        presentedSheet = nil
    }

    func exitMatchToLobby() {
        if let vm = activeMatchViewModel {
            vm.pauseForExit()
            settings.saveMatchSnapshot(vm.matchState)
        }
        activeMatchViewModel = nil
        presentedSheet = nil
    }
}
