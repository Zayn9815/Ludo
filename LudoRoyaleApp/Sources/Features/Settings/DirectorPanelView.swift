import SwiftUI
import LudoCore

/// Hidden Director Panel (offline single-device house-rules & diagnostics console).
/// Accessible covertly from both the Royal Lobby Settings and the in-game Pause/Settings menu.
struct DirectorPanelView: View {
    let coordinator: AppCoordinator
    @State private var fairResetBanner: Bool = false

    private var disguised: Bool {
        coordinator.settings.directorConfig.disguiseLabels
    }

    var body: some View {
        @Bindable var settings = coordinator.settings

        Form {
            // MARK: - Top Controls: Disguise Labels & One-Tap Instant Fair Reset
            Section {
                Toggle(
                    disguised ? "Neutral Diagnostic Terminology" : "Disguise Labels",
                    isOn: $settings.directorConfig.disguiseLabels
                )

                Button(role: .destructive) {
                    coordinator.settings.directorConfig.applyInstantFairReset()
                    coordinator.activeMatchViewModel?.clearSuspicionHeatOnFairReset()
                    fairResetBanner = true
                } label: {
                    HStack {
                        Label(
                            disguised ? "Reset Profiles to Baseline" : "Instant Fair Reset",
                            systemImage: "arrow.uturn.backward.circle.fill"
                        )
                        .font(.subheadline.weight(.bold))
                        Spacer()
                        Text("1-Tap")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.secondary)
                    }
                    .frame(minHeight: 44)
                }

                if fairResetBanner {
                    Text("All 4 seats set to Normal, Fast-Tap turned Off, and heat cleared. Your calibrated timing and Stealth Zone placement were preserved.")
                        .font(.caption)
                        .foregroundStyle(RoyalTokens.successEmerald)
                }
            } header: {
                Text(disguised ? "System Controls" : "Quick Safety Controls")
            }

            // MARK: - Per-Seat Favorability (6 Tiers + Optional Fine-Tune)
            Section {
                ForEach(Seat.allCases) { seat in
                    SeatFavorabilityRow(
                        seat: seat,
                        livePlayerConfig: coordinator.activeMatchViewModel?.matchState.config.seatConfig(for: seat),
                        liveTelemetry: coordinator.activeMatchViewModel?.matchState.suspicionBySeat[seat],
                        setting: seatSettingBinding(for: seat),
                        disguised: disguised
                    )
                }
            } header: {
                Text(disguised ? "Channel RNG Profiles" : "Player Seat Favorability")
            } footer: {
                Text(disguised
                     ? "Baseline (0) uses direct system RNG with zero weighting. Profiles also apply to Bot channels."
                     : "Normal skips the hidden brain completely (pure 1/6 SystemRandomNumberGenerator). Tiers apply to both human and bot seats.")
            }

            // MARK: - Fast-Tap Dice Control
            Section {
                Picker(disguised ? "Capture Mode" : "Fast-Tap Mode", selection: $settings.directorConfig.fastTapMode) {
                    ForEach(FastTapMode.allCases) { mode in
                        Text(disguised ? mode.disguisedTitle : mode.plainTitle).tag(mode)
                    }
                }

                if settings.directorConfig.fastTapMode != .off {
                    VStack(alignment: .leading, spacing: RoyalTokens.Spacing.sm) {
                        Text(disguised ? "Active Channels" : "Enabled Human Seats")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.secondary)
                        HStack(spacing: RoyalTokens.Spacing.sm) {
                            ForEach(Seat.allCases) { seat in
                                seatToggleChip(seat)
                            }
                        }
                    }
                    .padding(.vertical, RoyalTokens.Spacing.xs)

                    Picker(disguised ? "Sensor Surface" : "Tap Input Surface", selection: $settings.directorConfig.tapInputSurface) {
                        ForEach(TapInputSurface.allCases) { surface in
                            Text(disguised ? surface.disguisedTitle : surface.plainTitle).tag(surface)
                        }
                    }

                    if settings.directorConfig.tapInputSurface == .stealthEdgeZone {
                        Picker(disguised ? "Strip Location" : "Stealth Zone Placement", selection: $settings.directorConfig.stealthZonePlacement) {
                            ForEach(StealthZonePlacement.allCases) { placement in
                                Text(placement.title).tag(placement)
                            }
                        }

                        StealthZonePreviewCard(
                            placement: settings.directorConfig.stealthZonePlacement,
                            disguised: disguised
                        )
                    }
                }

                if settings.directorConfig.fastTapMode == .psychologicalRiskGated {
                    Toggle(
                        disguised ? "Rear Threat Trigger (Safe Excluded)" : "Chased From Behind (Excludes 8 Safe Squares)",
                        isOn: $settings.directorConfig.riskGateTriggers.chasedFromBehind
                    )
                    Toggle(
                        disguised ? "Forward Exposure Trigger" : "Stepping Into Danger",
                        isOn: $settings.directorConfig.riskGateTriggers.steppingIntoDanger
                    )
                    Toggle(
                        disguised ? "Ahead Target Trigger" : "Enemy In Front (1–6 Squares)",
                        isOn: $settings.directorConfig.riskGateTriggers.enemyInFront
                    )
                    Toggle(
                        disguised ? "Deep Runner Trigger" : "Exposed Veteran Pawn (Step 30+)",
                        isOn: $settings.directorConfig.riskGateTriggers.exposedVeteranPawn
                    )
                    Toggle(
                        disguised ? "Terminal Lane Entry Trigger" : "Home Stretch Entry",
                        isOn: $settings.directorConfig.riskGateTriggers.homeStretchEntry
                    )
                    Toggle(
                        disguised ? "Armed Micro-Indicator (Off Default)" : "Risk-Armed Micro-Tell (Off by Default)",
                        isOn: $settings.directorConfig.riskGateTriggers.riskArmedMicroTell
                    )

                    if settings.directorConfig.riskGateTriggers.riskArmedMicroTell {
                        Picker("Micro-Tell Style", selection: $settings.directorConfig.riskGateTriggers.microTellUsesHaptic) {
                            Text("~10% Corner-Dot Shift").tag(false)
                            Text("Faint Turn-Start Haptic").tag(true)
                        }
                        .pickerStyle(.segmented)
                    }
                }
            } header: {
                Text(disguised ? "Cadence Input Sensor" : "Fast-Tap Dice Control")
            } footer: {
                Text("Zero flash, bounce, sound, or haptic tell is ever produced on secret taps. Bounce filter: 45 ms same-surface / 12 ms cross-surface.")
            }

            // MARK: - Timing Windows, Live T_total Readout & Confirm-Only Calibration
            Section {
                LiveTimingReadoutCard(
                    timing: settings.directorConfig.tapTiming,
                    disguised: disguised
                )

                TimingParameterRow(
                    title: disguised ? "Initial Window (firstTapMaxMs)" : "First Tap Max",
                    value: $settings.directorConfig.tapTiming.firstTapMaxMs,
                    sliderRange: TapTimingConfig.firstTapSliderRange,
                    clampRange: TapTimingConfig.firstTapTypedClampRange
                )

                TimingParameterRow(
                    title: disguised ? "Inter-Pulse Gap (interTapMaxMs)" : "Between Taps",
                    value: $settings.directorConfig.tapTiming.interTapMaxMs,
                    sliderRange: TapTimingConfig.interTapSliderRange,
                    clampRange: TapTimingConfig.interTapTypedClampRange
                )

                TimingParameterRow(
                    title: disguised ? "Tail Guard (postTapGuardMs)" : "Post-Tap Guard",
                    value: $settings.directorConfig.tapTiming.postTapGuardMs,
                    sliderRange: TapTimingConfig.postTapGuardSliderRange,
                    clampRange: TapTimingConfig.postTapGuardTypedClampRange
                )

                Button {
                    coordinator.settings.directorConfig.tapTiming.resetToDefaults()
                } label: {
                    Label("Reset Timing (210 / 195 / 180 ms)", systemImage: "arrow.counterclockwise")
                        .frame(minHeight: 44)
                }

                NavigationLink {
                    TapCalibrationSheet(
                        activeTiming: $settings.directorConfig.tapTiming,
                        disguised: disguised
                    )
                } label: {
                    Label(
                        disguised ? "Calibrate Cadence Rhythm" : "Calibrate My Tap Rhythm",
                        systemImage: "hand.tap.fill"
                    )
                    .frame(minHeight: 44)
                }
            } header: {
                Text(disguised ? "Stage-1 Lock Timing" : "Fast-Tap Timing & Calibration")
            } footer: {
                Text("Every roll takes exact T_lock + 260 ms settle regardless of tapping or Game Speed.")
            }

            // MARK: - Psychological Camouflage ("Literal Brain")
            Section {
                Picker(
                    disguised ? "Ahead Target Heuristic" : "Enemy in Front of Me",
                    selection: $settings.directorConfig.enemyInFrontMode
                ) {
                    ForEach(EnemyInFrontMode.allCases) { mode in
                        Text(disguised ? mode.disguisedTitle : mode.plainTitle).tag(mode)
                    }
                }

                Toggle(
                    disguised ? "Calm-Cycle Mean Reversion (~3.5)" : "Calm-Turn Average Balancing (~3.5)",
                    isOn: $settings.directorConfig.calmAverageBalancingEnabled
                )
            } header: {
                Text(disguised ? "Telemetry Heuristics" : "Psychological Camouflage")
            }

            // MARK: - Less Favorable Sub-Toggles (Persisted)
            Section {
                Toggle(
                    disguised ? "Triple-6 Cap Trap (Max 25%)" : "Triple-6 Burn Trap (25% Hard Cap)",
                    isOn: $settings.directorConfig.lessFavorableOptions.tripleSixBurnTrap
                )
                Toggle(
                    disguised ? "1-Step Overshoot Bias" : "Near-Miss Overshoots",
                    isOn: $settings.directorConfig.lessFavorableOptions.nearMissOvershoots
                )
                Toggle(
                    disguised ? "Safe/Pair Split Pressure" : "Force Off Stars & Split Blockades",
                    isOn: $settings.directorConfig.lessFavorableOptions.splitSafeStarsAndBlockades
                )
                Toggle(
                    disguised ? "Mid-Range Exposure (2–4)" : "Park 2–4 Squares Ahead of Enemies",
                    isOn: $settings.directorConfig.lessFavorableOptions.parkInEnemyRange
                )
                Toggle(
                    disguised ? "Terminal Exact-Hit Delay" : "Delay Exact Home Entry (56)",
                    isOn: $settings.directorConfig.lessFavorableOptions.delayExactHomeEntry
                )
            } header: {
                Text(disguised ? "Profile -1 Modifiers" : "Less Favorable Options")
            } footer: {
                Text("Illusion of Hope keeps 6-odds strictly fair (1/6) while all 4 pawns are in Base (-1). Triple-6 never exceeds 25% when ON or 1/6 when OFF.")
            }

            // MARK: - Optional 4-Digit PIN Security
            Section {
                NavigationLink {
                    DirectorPINView(
                        mode: .setNew(onSaved: { newPIN in
                            coordinator.settings.directorConfig.pinCode = newPIN
                        }),
                        disguised: disguised
                    )
                } label: {
                    Label(
                        settings.directorConfig.isPINEnabled
                            ? (disguised ? "Change 4-Digit Passcode" : "Change 4-Digit PIN")
                            : (disguised ? "Enable 4-Digit Passcode" : "Set Optional 4-Digit PIN"),
                        systemImage: "lock.fill"
                    )
                    .frame(minHeight: 44)
                }

                if settings.directorConfig.isPINEnabled {
                    Button(role: .destructive) {
                        coordinator.settings.directorConfig.pinCode = nil
                    } label: {
                        Label(disguised ? "Remove Passcode Lock" : "Remove PIN Lock", systemImage: "lock.open.fill")
                            .frame(minHeight: 44)
                    }
                }
            } header: {
                Text(disguised ? "Access Lock" : "Optional Panel PIN Lock")
            }
        }
        .scrollContentBackground(.hidden)
        .background(RoyalTokens.midnightBackdrop)
        .navigationTitle(disguised ? "Engine Diagnostics" : "Director Panel")
        .navigationBarTitleDisplayMode(.inline)
    }

    private func seatSettingBinding(for seat: Seat) -> Binding<SeatFavorabilitySetting> {
        Binding(
            get: { coordinator.settings.directorConfig.setting(for: seat) },
            set: { newValue in
                coordinator.settings.directorConfig.seatSettings[seat] = newValue
                fairResetBanner = false
            }
        )
    }

    private func seatToggleChip(_ seat: Seat) -> some View {
        let isEnabled = coordinator.settings.directorConfig.fastTapEnabledSeats.contains(seat)
        let seatColor = RoyalTokens.color(for: seat)
        return Button {
            if isEnabled {
                coordinator.settings.directorConfig.fastTapEnabledSeats.remove(seat)
            } else {
                coordinator.settings.directorConfig.fastTapEnabledSeats.insert(seat)
            }
        } label: {
            Text(seat.defaultName)
                .font(.caption.weight(.bold))
                .foregroundStyle(isEnabled ? RoyalTokens.champagneText : RoyalTokens.champagneText.opacity(0.55))
                .frame(maxWidth: .infinity, minHeight: 44)
                .background(
                    RoundedRectangle(cornerRadius: RoyalTokens.Radius.chip, style: .continuous)
                        .fill(isEnabled ? seatColor.opacity(0.32) : RoyalTokens.navyElevated)
                )
                .overlay(
                    RoundedRectangle(cornerRadius: RoyalTokens.Radius.chip, style: .continuous)
                        .strokeBorder(isEnabled ? seatColor : RoyalTokens.subtleRim, lineWidth: isEnabled ? 1.5 : 1)
                )
        }
        .buttonStyle(.plain)
    }
}

// MARK: - Modular Subviews (swiftui-ios27-design clean view decomposition)

private struct SeatFavorabilityRow: View {
    let seat: Seat
    let livePlayerConfig: PlayerSeatConfig?
    let liveTelemetry: SeatSuspicionState?
    @Binding var setting: SeatFavorabilitySetting
    let disguised: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: RoyalTokens.Spacing.sm) {
            HStack(spacing: RoyalTokens.Spacing.sm) {
                Circle()
                    .fill(RoyalTokens.color(for: seat))
                    .frame(width: 12, height: 12)

                VStack(alignment: .leading, spacing: 2) {
                    Text(displayLabel)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(RoyalTokens.champagneText)

                    if let telemetry = liveTelemetry, telemetry.totalRolls > 0 {
                        Text(String(format: "Avg %.2f • Heat %.0f", telemetry.lifetimeAverage, telemetry.heat))
                            .font(.caption2)
                            .foregroundStyle(RoyalTokens.softGold.opacity(0.85))
                            .monospacedDigit()
                    }
                }

                Spacer()

                Picker("", selection: $setting.tier) {
                    ForEach(FavorabilityTier.allCases) { tier in
                        Text(disguised ? tier.disguisedTitle : tier.plainTitle).tag(tier)
                    }
                }
                .pickerStyle(.menu)
                .labelsHidden()
            }

            if setting.tier != .normal {
                HStack(spacing: RoyalTokens.Spacing.sm) {
                    Text(disguised ? "Offset" : "Fine-Tune")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                    Slider(value: $setting.fineTune, in: -1.0...1.0, step: 0.1)
                        .tint(RoyalTokens.color(for: seat))
                    Text(String(format: "%+.1f", setting.fineTune))
                        .font(.caption2.weight(.semibold))
                        .monospacedDigit()
                        .frame(width: 36, alignment: .trailing)
                }
            }
        }
        .padding(.vertical, RoyalTokens.Spacing.xs)
    }

    private var displayLabel: String {
        if let cfg = livePlayerConfig {
            let role = cfg.controller == .bot ? " (Bot)" : ""
            return "\(cfg.name)\(role)"
        }
        return seat.defaultName
    }
}

private struct LiveTimingReadoutCard: View {
    let timing: TapTimingConfig
    let disguised: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: RoyalTokens.Spacing.sm) {
            Text(disguised ? "Total Cycle Duration" : "Live Total Roll Time")
                .font(.caption.weight(.semibold))
                .foregroundStyle(RoyalTokens.softGold)

            let lockText = timing.lockDurationMs.formatted()
            let totalText = timing.totalRollDurationMs.formatted()
            let secondsText = String(format: "%.2f s", timing.totalRollDurationSeconds)

            Text("\(lockText) ms lock + \(TapTimingConfig.settleDurationMs) ms settle = \(totalText) ms (\(secondsText))")
                .font(.subheadline.weight(.bold))
                .foregroundStyle(RoyalTokens.champagneText)
                .monospacedDigit()

            if timing.exceedsSlowRollWarning {
                Label(
                    "Total exceeds 1,850 ms (1.85 s) — rolls may start feeling noticeably slow.",
                    systemImage: "exclamationmark.triangle.fill"
                )
                .font(.caption)
                .foregroundStyle(RoyalTokens.warningAmber)
            }
        }
        .padding(.vertical, RoyalTokens.Spacing.xs)
    }
}

private struct TimingParameterRow: View {
    let title: String
    @Binding var value: Int
    let sliderRange: ClosedRange<Int>
    let clampRange: ClosedRange<Int>

    @State private var textValue: String = ""
    @FocusState private var isFocused: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: RoyalTokens.Spacing.sm) {
            HStack {
                Text(title)
                    .font(.subheadline.weight(.medium))
                Spacer()
                HStack(spacing: 4) {
                    TextField("ms", text: $textValue)
                        .keyboardType(.numberPad)
                        .focused($isFocused)
                        .multilineTextAlignment(.trailing)
                        .font(.subheadline.weight(.semibold))
                        .monospacedDigit()
                        .frame(width: 64, height: 34)
                        .padding(.horizontal, 8)
                        .background(RoyalTokens.navyElevated, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                        .onChange(of: textValue) { _, newText in
                            let filtered = newText.filter(\.isNumber)
                            if filtered != newText {
                                textValue = filtered
                            }
                            if let parsed = Int(filtered) {
                                let clamped = max(clampRange.lowerBound, min(clampRange.upperBound, parsed))
                                if parsed >= clampRange.lowerBound && value != clamped {
                                    value = clamped
                                }
                            }
                        }
                        .onChange(of: isFocused) { _, focused in
                            if !focused {
                                commitTypedText()
                            }
                        }
                        .onSubmit {
                            commitTypedText()
                        }
                    Text("ms")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }

            Slider(
                value: sliderProxyBinding,
                in: Double(sliderRange.lowerBound)...Double(sliderRange.upperBound),
                step: 5
            )
            .tint(RoyalTokens.burnishedGold)

            HStack {
                Text("Slider \(sliderRange.lowerBound)–\(sliderRange.upperBound) ms")
                Spacer()
                Text("Box \(clampRange.lowerBound)–\(clampRange.upperBound) ms")
            }
            .font(.caption2)
            .foregroundStyle(.secondary)
            .monospacedDigit()
        }
        .padding(.vertical, RoyalTokens.Spacing.xs)
        .onAppear {
            textValue = "\(value)"
        }
        .onChange(of: value) { _, newVal in
            if Int(textValue) != newVal {
                textValue = "\(newVal)"
            }
        }
    }

    private var sliderProxyBinding: Binding<Double> {
        Binding(
            get: {
                Double(max(sliderRange.lowerBound, min(sliderRange.upperBound, value)))
            },
            set: { newDouble in
                let intVal = Int(newDouble.rounded())
                value = intVal
                textValue = "\(intVal)"
            }
        )
    }

    private func commitTypedText() {
        let parsed = Int(textValue) ?? value
        let clamped = max(clampRange.lowerBound, min(clampRange.upperBound, parsed))
        value = clamped
        textValue = "\(clamped)"
    }
}
