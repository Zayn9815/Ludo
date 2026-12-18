import SwiftUI
import LudoCore

@main
struct LudoRoyaleApp: App {
    @Environment(\.scenePhase) private var scenePhase
    @State private var coordinator = AppCoordinator()

    var body: some Scene {
        WindowGroup {
            RootContainerView(coordinator: coordinator)
                .preferredColorScheme(.dark)
        }
        .onChange(of: scenePhase) { _, newPhase in
            switch newPhase {
            case .active:
                AppLogger.shared.markForegroundActive()
            case .background:
                AppLogger.shared.markCleanBackgroundOrExit()
            case .inactive:
                break
            @unknown default:
                break
            }
        }
    }
}

private struct RootContainerView: View {
    let coordinator: AppCoordinator

    var body: some View {
        Group {
            if let matchVM = coordinator.activeMatchViewModel {
                MatchScreenView(viewModel: matchVM, coordinator: coordinator)
            } else {
                LobbyView(coordinator: coordinator)
            }
        }
        .fullScreenCover(
            isPresented: Binding(
                get: {
                    if case .matchSetup = coordinator.presentedSheet { return true }
                    return false
                },
                set: { presented in
                    if !presented, case .matchSetup = coordinator.presentedSheet {
                        coordinator.presentedSheet = nil
                    }
                }
            )
        ) {
            if case .matchSetup(let mode, let variant, let count) = coordinator.presentedSheet {
                MatchSetupSheet(
                    coordinator: coordinator,
                    initialMode: mode,
                    initialVariant: variant,
                    initialPlayerCount: count
                )
            }
        }
        .sheet(
            item: Binding(
                get: {
                    if case .matchSetup = coordinator.presentedSheet { return nil }
                    return coordinator.presentedSheet
                },
                set: { newVal in
                    coordinator.presentedSheet = newVal
                }
            )
        ) { destination in
            switch destination {
            case .matchSetup:
                EmptyView()
            case .vault:
                VaultView(coordinator: coordinator)
            case .fusion:
                CosmeticFusionView(coordinator: coordinator)
            case .shop:
                CollectorShopView(coordinator: coordinator)
            case .dailyRewards:
                DailyRewardsView(coordinator: coordinator)
            case .achievements:
                AchievementsView(coordinator: coordinator)
            case .trophyRoad:
                TrophyRoadView(coordinator: coordinator)
            case .seasonPass:
                SeasonPassView(coordinator: coordinator)
            case .luckyDice:
                LuckyDiceWheelView(coordinator: coordinator)
            case .magicPick:
                MagicPickView(coordinator: coordinator)
            case .chestOpen(let slot):
                ChestOpeningTheatreView(coordinator: coordinator, slot: slot)
            case .onlineHub:
                OnlineLobbyHubView(coordinator: coordinator)
            case .clubs:
                ClubsLoungeView(coordinator: coordinator)
            case .profile:
                ProfileStatsSheet(coordinator: coordinator)
            case .settings(let inMatch):
                SettingsView(coordinator: coordinator, isInMatch: inMatch)
            case .logs:
                DiagnosticLogsView(audioStatusSummary: coordinator.audio.diagnosticStatusSummary)
            }
        }
    }
}
