import SwiftUI
import LudoCore

/// Ordinary player Settings sheet reachable from both the Royal Lobby and the in-game Pause menu.
struct SettingsView: View {
    @Environment(\.dismiss) private var dismiss

    let coordinator: AppCoordinator
    let isInMatch: Bool

    var body: some View {
        @Bindable var settings = coordinator.settings

        NavigationStack {
            Form {
                if isInMatch {
                    Section("Current Match") {
                        Button {
                            coordinator.audio.playUITap()
                            dismiss()
                        } label: {
                            Label("Resume Match", systemImage: "play.fill")
                        }

                        Button {
                            coordinator.audio.playUITap()
                            coordinator.presentedSheet = .vault
                        } label: {
                            Label("Switch Board, Dice & Soldiers", systemImage: "square.grid.2x2.fill")
                        }

                        Button(role: .destructive) {
                            coordinator.audio.playUITap()
                            coordinator.exitMatchToLobby()
                            dismiss()
                        } label: {
                            Label("Save & Return to Lobby", systemImage: "house.fill")
                        }
                    }
                }

                Section("Audio & Tactile") {
                    Toggle("Sound Effects", isOn: $settings.soundEnabled)
                    Toggle("Ambient Music", isOn: $settings.musicEnabled)
                    Toggle("Haptic Feedback", isOn: $settings.hapticsEnabled)

                    Button {
                        coordinator.audio.playCalibrationTestPulse()
                    } label: {
                        HStack {
                            Label("Haptic Calibration", systemImage: "waveform.path")
                                .foregroundStyle(RoyalTokens.champagneText)
                            Spacer()
                            Text("Test")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                        .frame(minHeight: 44)
                    }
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

                Section("About") {
                    HStack {
                        Text("Version")
                        Spacer()
                        Text("1.0 (1)")
                            .foregroundStyle(.secondary)
                            .monospacedDigit()
                    }
                    .frame(minHeight: 44)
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
        }
        .preferredColorScheme(.dark)
    }
}
