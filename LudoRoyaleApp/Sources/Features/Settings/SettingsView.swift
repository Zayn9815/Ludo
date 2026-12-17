import SwiftUI
import LudoCore

/// Ordinary player Settings sheet reachable from BOTH the Royal Lobby and the in-game Pause menu.
/// Houses two silent, zero-hint secret triggers to open the hidden Director Panel:
/// 1. 5 rapid taps on the "Version 1.0 (1)" row.
/// 2. 2.5-second press-and-hold on the "Haptic Calibration" row.
struct SettingsView: View {
    @Environment(\.dismiss) private var dismiss

    enum SecretRoute: Hashable {
        case pinGate
        case directorPanel
    }

    let coordinator: AppCoordinator
    let isInMatch: Bool

    @State private var navPath: [SecretRoute] = []
    @State private var versionTapTimestamps: [Date] = []

    var body: some View {
        @Bindable var settings = coordinator.settings

        NavigationStack(path: $navPath) {
            Form {
                if isInMatch {
                    Section("Current Match") {
                        Button {
                            coordinator.audio.playUITap()
                            dismiss()
                        } label: {
                            Label("Resume Match", systemImage: "play.fill")
                                .frame(minHeight: 44)
                        }

                        Button {
                            coordinator.audio.playUITap()
                            coordinator.presentedSheet = .vault
                        } label: {
                            Label("Switch Board, Dice & Soldiers", systemImage: "square.grid.2x2.fill")
                                .frame(minHeight: 44)
                        }

                        Button(role: .destructive) {
                            coordinator.audio.playUITap()
                            coordinator.exitMatchToLobby()
                            dismiss()
                        } label: {
                            Label("Save & Return to Lobby", systemImage: "house.fill")
                                .frame(minHeight: 44)
                        }
                    }
                }

                Section("Audio & Tactile") {
                    Toggle("Sound Effects", isOn: $settings.soundEnabled)
                    Toggle("Ambient Music", isOn: $settings.musicEnabled)
                    Toggle("Haptic Feedback", isOn: $settings.hapticsEnabled)

                    // Ordinary tap plays a standard haptic test pulse.
                    // Continuous 2.5-second hold silently triggers the hidden Director Panel.
                    HStack {
                        Label("Haptic Calibration", systemImage: "waveform.path")
                            .foregroundStyle(RoyalTokens.champagneText)
                        Spacer()
                        Text("Test")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    .frame(minHeight: 44)
                    .contentShape(Rectangle())
                    .onTapGesture {
                        coordinator.audio.playCalibrationTestPulse()
                    }
                    .onLongPressGesture(minimumDuration: 2.5) {
                        triggerSecretEntry()
                    }
                    .accessibilityElement(children: .combine)
                    .accessibilityAddTraits(.isButton)
                }

                Section("Gameplay") {
                    Toggle("Smart Auto-Move (Single Legal Move)", isOn: $settings.smartAutoMove)

                    Picker("Game Speed", selection: $settings.gameSpeed) {
                        ForEach(GameSpeed.allCases) { speed in
                            Text(speed.title).tag(speed)
                        }
                    }
                    .pickerStyle(.segmented)

                    Text("Adjusts soldier hop speed, capture zip speed, and bot thinking pace.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }

                if !isInMatch {
                    Section("Cosmetics") {
                        Button {
                            coordinator.audio.playUITap()
                            coordinator.presentedSheet = .vault
                        } label: {
                            HStack {
                                Label("Collection Vault", systemImage: "crown.fill")
                                Spacer()
                                Text(settings.cosmetics.board.title)
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                                    .lineLimit(1)
                            }
                            .frame(minHeight: 44)
                        }
                    }
                }

                Section("Diagnostics & Logs") {
                    NavigationLink {
                        DiagnosticLogsView(audioStatusSummary: coordinator.audio.diagnosticStatusSummary)
                    } label: {
                        HStack {
                            Label("Crash, Error & Event Logs", systemImage: "doc.text.magnifyingglass")
                            Spacer()
                            if AppLogger.shared.hasUnreadCrashOrError {
                                Text("New")
                                    .font(.caption2.weight(.bold))
                                    .foregroundStyle(.white)
                                    .padding(.horizontal, 7)
                                    .padding(.vertical, 2)
                                    .background(RoyalTokens.dangerCrimson, in: Capsule())
                            } else {
                                Text("\(AppLogger.shared.entries.count)")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                                    .monospacedDigit()
                            }
                        }
                        .frame(minHeight: 44)
                    }
                }

                Section("About") {
                    // 5 rapid taps on the Version row silently triggers the hidden Director Panel.
                    HStack {
                        Text("Version")
                        Spacer()
                        Text("1.1 (2)")
                            .foregroundStyle(.secondary)
                            .monospacedDigit()
                    }
                    .frame(minHeight: 44)
                    .contentShape(Rectangle())
                    .onTapGesture {
                        handleVersionRowTap()
                    }
                }
            }
            .scrollContentBackground(.hidden)
            .background(RoyalTokens.midnightBackdrop)
            .navigationTitle(isInMatch ? "Game Paused" : "Settings")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
            .navigationDestination(for: SecretRoute.self) { route in
                switch route {
                case .pinGate:
                    DirectorPINView(
                        mode: .verify(
                            expectedPIN: coordinator.settings.directorConfig.pinCode ?? "",
                            onUnlocked: {
                                navPath = [.directorPanel]
                            }
                        ),
                        disguised: coordinator.settings.directorConfig.disguiseLabels
                    )
                case .directorPanel:
                    DirectorPanelView(coordinator: coordinator)
                }
            }
        }
        .preferredColorScheme(.dark)
    }

    private func handleVersionRowTap() {
        let now = Date()
        versionTapTimestamps = versionTapTimestamps.filter { now.timeIntervalSince($0) < 2.2 }
        versionTapTimestamps.append(now)
        if versionTapTimestamps.count >= 5 {
            versionTapTimestamps.removeAll()
            triggerSecretEntry()
        }
    }

    private func triggerSecretEntry() {
        if coordinator.settings.directorConfig.isPINEnabled {
            navPath = [.pinGate]
        } else {
            navPath = [.directorPanel]
        }
    }
}
