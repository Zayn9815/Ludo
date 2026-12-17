import SwiftUI
import LudoCore

/// Native sheet for configuring Play Mode, Rule Variant, Quick Capture Gate, Player Count/Seats, and Turn Timer.
struct MatchSetupSheet: View {
    @Environment(\.dismiss) private var dismiss

    let coordinator: AppCoordinator

    @State private var playMode: PlayMode
    @State private var variant: RuleVariant
    @State private var playerCount: Int = 4
    @State private var quickCaptureGate: Bool = false
    @State private var turnTimer: TurnTimerOption = .twenty
    @State private var seatNames: [Seat: String] = [
        .red: "Red",
        .green: "Green",
        .yellow: "Yellow",
        .blue: "Blue"
    ]
    @State private var botSeats: Set<Seat>

    init(coordinator: AppCoordinator, initialMode: PlayMode, initialVariant: RuleVariant) {
        self.coordinator = coordinator
        _playMode = State(initialValue: initialMode)
        _variant = State(initialValue: initialVariant)

        let defaultBots: Set<Seat>
        switch initialMode {
        case .passAndPlay:
            defaultBots = []
        case .vsBots:
            defaultBots = [.green, .yellow, .blue]
        case .teamUp2v2:
            defaultBots = [.green, .yellow, .blue]
        }
        _botSeats = State(initialValue: defaultBots)
    }

    private var activeSeats: [Seat] {
        let count = (playMode == .teamUp2v2) ? 4 : playerCount
        switch count {
        case 2: return [.red, .yellow] // Mandatory 1v1 diagonal seating
        case 3: return [.red, .green, .yellow]
        default: return [.red, .green, .yellow, .blue]
        }
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("Game Mode") {
                    Picker("Mode", selection: $playMode) {
                        ForEach(PlayMode.allCases) { mode in
                            Text(mode.title).tag(mode)
                        }
                    }
                    .pickerStyle(.segmented)
                    .onChange(of: playMode) { _, newMode in
                        applyDefaultControllers(for: newMode)
                    }

                    if playMode != .teamUp2v2 {
                        Picker("Players", selection: $playerCount) {
                            Text("2P (1v1 Diagonal)").tag(2)
                            Text("3 Players").tag(3)
                            Text("4 Players").tag(4)
                        }
                        .pickerStyle(.segmented)
                    } else {
                        Label("Red & Yellow vs Green & Blue (Diagonal Partners)", systemImage: "person.2.fill")
                            .font(.footnote)
                            .foregroundStyle(RoyalTokens.softGold)
                    }
                }

                Section("Rules & Variant") {
                    Picker("Variant", selection: $variant) {
                        ForEach(RuleVariant.allCases) { v in
                            Text(v.title).tag(v)
                        }
                    }
                    .pickerStyle(.segmented)

                    Text(variant.subtitle)
                        .font(.footnote)
                        .foregroundStyle(.secondary)

                    if variant == .quick {
                        Toggle("Require 1 Capture Before Home Entry", isOn: $quickCaptureGate)
                    }

                    Picker("Turn Countdown Ring", selection: $turnTimer) {
                        ForEach(TurnTimerOption.allCases) { opt in
                            Text(opt.label).tag(opt)
                        }
                    }
                    .pickerStyle(.segmented)
                }

                Section("Table Seats") {
                    ForEach(activeSeats) { seat in
                        HStack(spacing: RoyalTokens.Spacing.md) {
                            Circle()
                                .fill(RoyalTokens.color(for: seat))
                                .frame(width: 14, height: 14)

                            TextField(seat.defaultName, text: nameBinding(for: seat))
                                .textInputAutocapitalization(.words)
                                .submitLabel(.done)

                            if playMode != .passAndPlay || seat != .red {
                                Picker("", selection: controllerBinding(for: seat)) {
                                    Text("Human").tag(SeatController.human)
                                    Text("Bot").tag(SeatController.bot)
                                }
                                .pickerStyle(.menu)
                                .labelsHidden()
                            } else {
                                Text("Human")
                                    .font(.caption.weight(.semibold))
                                    .foregroundStyle(.secondary)
                            }
                        }
                        .frame(minHeight: 44)
                    }
                }
            }
            .scrollContentBackground(.hidden)
            .background(RoyalTokens.midnightBackdrop)
            .navigationTitle("Match Setup")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
            }
            .safeAreaInset(edge: .bottom) {
                Button {
                    coordinator.audio.playUITap()
                    launchMatch()
                } label: {
                    Label("Start Match", systemImage: "play.fill")
                        .font(.headline)
                        .frame(maxWidth: .infinity, minHeight: 50)
                }
                .royalPrimaryButtonStyle(tint: RoyalTokens.burnishedGold)
                .foregroundStyle(RoyalTokens.midnightBackdrop)
                .padding(.horizontal, RoyalTokens.Spacing.lg)
                .padding(.vertical, RoyalTokens.Spacing.md)
                .background(RoyalTokens.midnightBackdrop.opacity(0.92))
            }
        }
        .preferredColorScheme(.dark)
    }

    private func applyDefaultControllers(for mode: PlayMode) {
        switch mode {
        case .passAndPlay:
            botSeats = []
        case .vsBots, .teamUp2v2:
            botSeats = [.green, .yellow, .blue]
        }
    }

    private func nameBinding(for seat: Seat) -> Binding<String> {
        Binding(
            get: { seatNames[seat] ?? seat.defaultName },
            set: { seatNames[seat] = $0 }
        )
    }

    private func controllerBinding(for seat: Seat) -> Binding<SeatController> {
        Binding(
            get: { botSeats.contains(seat) ? .bot : .human },
            set: { newValue in
                if newValue == .bot {
                    botSeats.insert(seat)
                } else {
                    botSeats.remove(seat)
                }
            }
        )
    }

    private func launchMatch() {
        let seats = activeSeats.map { seat in
            let rawName = (seatNames[seat] ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            let isBot = botSeats.contains(seat)
            let finalName = rawName.isEmpty ? (isBot ? "\(seat.defaultName) Bot" : seat.defaultName) : rawName
            return PlayerSeatConfig(seat: seat, name: finalName, controller: isBot ? .bot : .human)
        }

        let config = MatchConfig(
            playMode: playMode,
            variant: variant,
            quickCaptureGateEnabled: variant == .quick ? quickCaptureGate : false,
            turnTimer: turnTimer,
            seats: seats
        )
        coordinator.startNewMatch(config: config)
        dismiss()
    }
}
