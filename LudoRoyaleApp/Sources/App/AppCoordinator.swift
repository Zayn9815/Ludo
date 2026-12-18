import Foundation
import Observation
import LudoCore

enum ActiveSheetDestination: Identifiable, Equatable {
    case matchSetup(PlayMode, RuleVariant, Int)
    case vault
    case fusion
    case shop
    case dailyRewards
    case achievements
    case trophyRoad
    case seasonPass
    case luckyDice
    case magicPick
    case chestOpen(ChestSlotItem)
    case onlineHub
    case clubs
    case profile
    case settings(inMatch: Bool)
    case logs

    var id: String {
        switch self {
        case .matchSetup(let mode, let variant, let count): return "setup_\(mode.rawValue)_\(variant.rawValue)_\(count)"
        case .vault: return "vault"
        case .fusion: return "fusion"
        case .shop: return "shop"
        case .dailyRewards: return "daily"
        case .achievements: return "achievements"
        case .trophyRoad: return "trophy"
        case .seasonPass: return "season"
        case .luckyDice: return "lucky"
        case .magicPick: return "magic"
        case .chestOpen(let item): return "chest_\(item.id.uuidString)"
        case .onlineHub: return "online"
        case .clubs: return "clubs"
        case .profile: return "profile"
        case .settings(let inMatch): return "settings_\(inMatch)"
        case .logs: return "logs"
        }
    }
}

/// Root app coordinator managing Revamp Lobby <-> Live Match routing, Offline & Online Profile,
/// Free Preview Store (`$0` in v1), Modal Theatres, and `AppLogger` lifecycle events.
@MainActor
@Observable
final class AppCoordinator {
    let settings = SettingsStore()
    let profileStore = OfflineProfileStore()
    let audio = AudioHapticsEngine()
    let storeService: any StoreServiceProtocol = FreePreviewStoreService()

    var activeMatchViewModel: MatchViewModel?
    var presentedSheet: ActiveSheetDestination?
    var showFTUETutorial: Bool = false
    var onlineServerBaseURL: URL? = nil
    var isOnlineSignedIn: Bool = false

    var onlineAccountDisplayLabel: String {
        if let url = onlineServerBaseURL {
            return isOnlineSignedIn ? "Connected • \(url.host ?? "Cloud Run")" : "Server Ready • Sign In to Sync"
        }
        return "Google Cloud Multiplayer Ready"
    }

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
        guard let saved = settings.reloadSavedMatch() else { return }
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
        }
        activeMatchViewModel = nil
        presentedSheet = nil
    }

    func purchaseStoreProduct(_ product: StoreProduct) async -> StorePurchaseReceipt? {
        do {
            let receipt = try await storeService.purchase(product)
            profileStore.applyStoreProduct(product)
            audio.playCoinCollect()
            audio.playChestOpen()
            return receipt
        } catch {
            AppLogger.shared.error("Store", "Preview purchase failed", error: error)
            return nil
        }
    }
}
