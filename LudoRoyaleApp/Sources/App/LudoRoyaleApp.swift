import SwiftUI
import LudoCore

@main
struct LudoRoyaleApp: App {
    @State private var coordinator = AppCoordinator()

    var body: some Scene {
        WindowGroup {
            RootContainerView(coordinator: coordinator)
                .preferredColorScheme(.dark)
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
        .sheet(item: $bindableCoordinator.presentedSheet) { destination in
            switch destination {
            case .matchSetup(let mode, let variant):
                MatchSetupSheet(coordinator: coordinator, initialMode: mode, initialVariant: variant)
            case .vault:
                VaultView(coordinator: coordinator)
            case .settings(let inMatch):
                SettingsView(coordinator: coordinator, isInMatch: inMatch)
            }
        }
    }
}
