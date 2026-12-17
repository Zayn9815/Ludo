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
        @Bindable var bindableCoordinator = coordinator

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
            if case .matchSetup(let mode, let variant) = coordinator.presentedSheet {
                MatchSetupSheet(coordinator: coordinator, initialMode: mode, initialVariant: variant)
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
