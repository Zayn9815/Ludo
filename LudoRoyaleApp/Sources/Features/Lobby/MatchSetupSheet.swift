import SwiftUI
import LudoCore

/// Authentic Ludo Star Match Setup screen featuring:
/// - All 4 real offline variation medallions: **CLASSIC**, **QUICK**, **ARROW**, **MASTER**
/// - Dynamic rule summary pill
/// - `2P / 3P / 4P` selector with 1-tap 1v1 diagonal corner swap (`Red & Yellow` <-> `Green & Blue`)
/// - Rounded-sans Human/Bot player rows (Seat 0 pre-filled with `OfflineProfileStore` Display Name)
/// - Capture-Gate toggle (Quick Mode), Podium Finish toggle (3P/4P), Team Up 2v2 toggle, Turn Timer pills, and glossy 3D `START` CTA.
struct MatchSetupSheet: View {
    @Environment(\.dismiss) private var dismiss

    let coordinator: AppCoordinator

    @State private var selectedVariant: RuleVariant
    @State private var playerCount: Int
    @State private var teamUpEnabled: Bool
    @State private var useAltDiagonalIn2P: Bool = false
    @State private var quickCaptureGateEnabled: Bool = true
    @State private var continueForPodium: Bool = true
    @State private var turnTimer: TurnTimerOption = .twenty
    @State private var playerNames: [Int: String]
    @State private var botIndices: Set<Int>

    init(coordinator: AppCoordinator, initialMode: PlayMode, initialVariant: RuleVariant) {
        self.coordinator = coordinator
        _selectedVariant = State(initialValue: initialVariant)
        _teamUpEnabled = State(initialValue: initialMode == .teamUp2v2)
        _playerCount = State(initialValue: initialMode == .teamUp2v2 ? 4 : 2)
        _botIndices = State(initialValue: initialMode == .vsBots || initialMode == .teamUp2v2 ? [1, 2, 3] : [])
        _playerNames = State(initialValue: [
            0: coordinator.profileStore.profile.displayName,
            1: "Player 2",
            2: "Player 3",
            3: "Player 4"
        ])
    }

    private var effectivePlayerCount: Int {
        teamUpEnabled ? 4 : playerCount
    }

    private var activeSeats: [Seat] {
        switch effectivePlayerCount {
        case 2:
            return useAltDiagonalIn2P ? [.green, .blue] : [.red, .yellow]
        case 3:
            return [.red, .green, .yellow]
        default:
            return [.red, .green, .yellow, .blue]
        }
    }

    var body: some View {
        ZStack(alignment: .top) {
            LinearGradient(
                colors: [RoyalTokens.offlineBgTop, RoyalTokens.offlineBgBottom],
                startPoint: .top,
                endPoint: .bottom
            )
            .ignoresSafeArea()

            VStack(spacing: 14) {
                headerPlaque

                ScrollView(showsIndicators: false) {
                    VStack(spacing: 18) {
                        // MARK: - SELECT VARIATION (4 True Offline Variations!)
                        VStack(spacing: 10) {
                            Text("SELECT VARIATION")
                                .font(.system(size: 16, weight: .black, design: .rounded))
                                .foregroundStyle(Color(red: 0.14, green: 0.27, blue: 0.08))

                            HStack(spacing: 14) {
                                ForEach(RuleVariant.allCases) { variant in
                                    variationMedallion(variant)
                                }
                            }

                            Text(dynamicRuleSummary)
                                .font(.system(size: 12, weight: .bold, design: .rounded))
                                .foregroundStyle(.white)
                                .multilineTextAlignment(.center)
                                .padding(.horizontal, 14)
                                .padding(.vertical, 7)
                                .background(Color.black.opacity(0.24), in: Capsule())
                        }

                        // MARK: - CHOOSE NAME AND COLOR
                        VStack(spacing: 10) {
                            Text("CHOOSE NAME AND COLOR")
                                .font(.system(size: 15, weight: .black, design: .rounded))
                                .foregroundStyle(Color(red: 0.14, green: 0.27, blue: 0.08))

                            VStack(spacing: 12) {
                                HStack(spacing: 18) {
                                    playerCountCheckbox(count: 2, label: "2P")
                                    playerCountCheckbox(count: 3, label: "3P")
                                    playerCountCheckbox(count: 4, label: "4P")

                                    if !teamUpEnabled && playerCount == 2 {
                                        Button {
                                            coordinator.audio.playUITap()
                                            useAltDiagonalIn2P.toggle()
                                        } label: {
                                            HStack(spacing: 4) {
                                                Image(systemName: "arrow.triangle.2.circlepath")
                                                    .font(.system(size: 12, weight: .black))
                                                Text("SWAP")
                                                    .font(.system(size: 11, weight: .black, design: .rounded))
                                            }
                                            .foregroundStyle(RoyalTokens.softGold)
                                            .padding(.horizontal, 10)
                                            .frame(minHeight: 36)
                                            .background(RoyalTokens.offlineInputFill, in: Capsule())
                                            .overlay(Capsule().strokeBorder(RoyalTokens.burnishedGold.opacity(0.6), lineWidth: 1))
                                        }
                                        .buttonStyle(.plain)
                                        .accessibilityLabel("Swap 1v1 diagonal corners")
                                    }
                                }
                                .padding(.top, 2)

                                VStack(spacing: 9) {
                                    ForEach(Array(activeSeats.enumerated()), id: \.element) { rowIdx, seat in
                                        playerRow(rowIndex: rowIdx, seat: seat)
                                    }
                                }
                            }
                            .padding(16)
                            .frame(maxWidth: .infinity)
                            .background(
                                RoundedRectangle(cornerRadius: 18, style: .continuous)
                                    .fill(RoyalTokens.offlineCardFill)
                            )
                            .overlay(
                                RoundedRectangle(cornerRadius: 18, style: .continuous)
                                    .strokeBorder(Color.white.opacity(0.16), lineWidth: 1)
                            )
                            .padding(.horizontal, 20)
                        }

                        // MARK: - RULE & MATCH OPTIONS PILLS
                        VStack(spacing: 10) {
                            HStack(spacing: 12) {
                                optionTogglePill(
                                    title: "TEAM UP 2v2",
                                    icon: "person.2.wave.2.fill",
                                    isOn: teamUpEnabled
                                ) {
                                    coordinator.audio.playUITap()
                                    teamUpEnabled.toggle()
                                    if teamUpEnabled {
                                        playerCount = 4
                                    }
                                }

                                if selectedVariant == .quick {
                                    optionTogglePill(
                                        title: "CAPTURE GATE",
                                        icon: quickCaptureGateEnabled ? "lock.shield.fill" : "lock.open.fill",
                                        isOn: quickCaptureGateEnabled
                                    ) {
                                        coordinator.audio.playUITap()
                                        quickCaptureGateEnabled.toggle()
                                    }
                                } else if selectedVariant == .master {
                                    HStack(spacing: 5) {
                                        Image(systemName: "lock.shield.fill")
                                            .font(.system(size: 12, weight: .bold))
                                        Text("GATE REQUIRED")
                                            .font(.system(size: 11, weight: .black, design: .rounded))
                                    }
                                    .foregroundStyle(RoyalTokens.softGold)
                                    .padding(.horizontal, 12)
                                    .frame(minHeight: 42)
                                    .background(Color.black.opacity(0.28), in: Capsule())
                                }

                                if !teamUpEnabled && effectivePlayerCount >= 3 {
                                    optionTogglePill(
                                        title: "PODIUM 1-2-3",
                                        icon: "trophy.fill",
                                        isOn: continueForPodium
                                    ) {
                                        coordinator.audio.playUITap()
                                        continueForPodium.toggle()
                                    }
                                }
                            }

                            // Turn Timer Selector Pill
                            HStack(spacing: 8) {
                                Text("TURN TIMER:")
                                    .font(.system(size: 11, weight: .black, design: .rounded))
                                    .foregroundStyle(.white.opacity(0.90))

                                ForEach(TurnTimerOption.allCases) { opt in
                                    Button {
                                        coordinator.audio.playUITap()
                                        turnTimer = opt
                                    } label: {
                                        Text(opt.label)
                                            .font(.system(size: 12, weight: .black, design: .rounded))
                                            .foregroundStyle(turnTimer == opt ? Color.black : .white)
                                            .padding(.horizontal, 11)
                                            .frame(minHeight: 34)
                                            .background(
                                                Capsule()
                                                    .fill(turnTimer == opt ? RoyalTokens.burnishedGold : RoyalTokens.offlineInputFill)
                                            )
                                    }
                                    .buttonStyle(.plain)
                                }
                            }
                        }
                        .padding(.horizontal, 16)

                        // MARK: - Iconic Glossy 3D Green & Gold START CTA
                        Button {
                            coordinator.audio.playUITap()
                            launchMatch()
                        } label: {
                            ZStack(alignment: .topLeading) {
                                Capsule()
                                    .fill(
                                        LinearGradient(
                                            colors: [RoyalTokens.startButtonTop, RoyalTokens.startButtonBottom],
                                            startPoint: .top,
                                            endPoint: .bottom
                                        )
                                    )
                                    .overlay(
                                        Capsule()
                                            .strokeBorder(
                                                LinearGradient(
                                                    colors: [
                                                        Color(red: 1.0, green: 0.90, blue: 0.44),
                                                        Color(red: 0.80, green: 0.56, blue: 0.14)
                                                    ],
                                                    startPoint: .top,
                                                    endPoint: .bottom
                                                ),
                                                lineWidth: 3.5
                                            )
                                    )
                                    .shadow(color: .black.opacity(0.42), radius: 4, x: 0, y: 4)

                                Capsule()
                                    .fill(Color.white.opacity(0.68))
                                    .frame(width: 18, height: 7)
                                    .rotationEffect(.degrees(-26))
                                    .offset(x: 14, y: 10)

                                Text("START")
                                    .font(.system(size: 22, weight: .black, design: .rounded))
                                    .foregroundStyle(.white)
                                    .shadow(color: .black.opacity(0.55), radius: 1, x: 0, y: 2)
                                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                            }
                            .frame(width: 220, height: 58)
                        }
                        .buttonStyle(.plain)
                        .padding(.top, 2)
                        .padding(.bottom, 28)
                    }
                }
            }
        }
    }

    // MARK: - Subcomponents

    private var headerPlaque: some View {
        ZStack(alignment: .topTrailing) {
            Text(teamUpEnabled ? "TEAM UP 2v2" : (botIndices.isEmpty ? "PASS N PLAY" : "VS COMPUTER"))
                .font(.system(size: 20, weight: .black, design: .rounded))
                .foregroundStyle(.white)
                .shadow(color: .black.opacity(0.35), radius: 1, x: 0, y: 1.5)
                .frame(width: 244, height: 60)
                .background(
                    UnevenRoundedRectangle(
                        topLeadingRadius: 0,
                        bottomLeadingRadius: 16,
                        bottomTrailingRadius: 16,
                        topTrailingRadius: 0,
                        style: .continuous
                    )
                    .fill(RoyalTokens.offlineHeaderPlaque)
                )
                .frame(maxWidth: .infinity)

            Button {
                coordinator.audio.playUITap()
                dismiss()
            } label: {
                ZStack {
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .fill(
                            LinearGradient(
                                colors: [
                                    Color(red: 0.98, green: 0.36, blue: 0.20),
                                    Color(red: 0.82, green: 0.18, blue: 0.10)
                                ],
                                startPoint: .top,
                                endPoint: .bottom
                            )
                        )
                        .overlay(
                            RoundedRectangle(cornerRadius: 10, style: .continuous)
                                .strokeBorder(Color(red: 0.98, green: 0.72, blue: 0.26), lineWidth: 1.5)
                        )
                        .shadow(color: .black.opacity(0.35), radius: 2, x: 0, y: 2)

                    Image(systemName: "xmark")
                        .font(.system(size: 18, weight: .black))
                        .foregroundStyle(.white)
                }
                .frame(width: 44, height: 44)
            }
            .buttonStyle(.plain)
            .padding(.trailing, 14)
            .padding(.top, 10)
            .accessibilityLabel("Close Match Setup")
        }
    }

    private var dynamicRuleSummary: String {
        switch selectedVariant {
        case .classic:
            return "Classic Ludo Star • 4 tokens in Base • All 4 to Crown wins"
        case .quick:
            let gateText = quickCaptureGateEnabled ? "1 capture unlocks Home" : "Open Home entry"
            return "1 token starts on Board • First 1 to Crown wins • \(gateText)"
        case .arrow:
            return "Arrow Shortcuts (+10 cross-arm glide) • All 4 to Crown wins"
        case .master:
            return "Twin Blockades • Mandatory Capture • Capture Gate Required"
        }
    }

    private func variationMedallion(_ variant: RuleVariant) -> some View {
        let selected = (selectedVariant == variant)
        return Button {
            coordinator.audio.playUITap()
            selectedVariant = variant
        } label: {
            VStack(spacing: 6) {
                ZStack {
                    Circle()
                        .fill(Color(red: 0.21, green: 0.36, blue: 0.14))
                        .frame(width: 68, height: 68)
                        .overlay(
                            Circle()
                                .strokeBorder(
                                    selected ? Color.white.opacity(0.90) : Color.white.opacity(0.18),
                                    lineWidth: selected ? 2.2 : 1
                                )
                        )

                    Circle()
                        .fill(
                            LinearGradient(
                                colors: selected
                                    ? [Color(red: 1.0, green: 0.88, blue: 0.24), Color(red: 0.94, green: 0.54, blue: 0.08)]
                                    : [Color(red: 0.65, green: 0.78, blue: 0.64), Color(red: 0.42, green: 0.56, blue: 0.43)],
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            )
                        )
                        .frame(width: 54, height: 54)
                        .shadow(color: .black.opacity(0.35), radius: 2, x: 0, y: 2)

                    medallionIcon(for: variant, selected: selected)
                }

                Text(variant.badgeLabel)
                    .font(.system(size: 12, weight: .black, design: .rounded))
                    .foregroundStyle(selected ? Color.white : Color(red: 0.13, green: 0.25, blue: 0.08))
                    .shadow(color: selected ? .black.opacity(0.65) : .clear, radius: 1, x: 0, y: 1.5)
            }
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(variant.title) variation\(selected ? ", selected" : "")")
    }

    @ViewBuilder
    private func medallionIcon(for variant: RuleVariant, selected: Bool) -> some View {
        let inactiveTint = Color(red: 0.24, green: 0.37, blue: 0.25)
        switch variant {
        case .classic:
            Image(systemName: "star.fill")
                .font(.system(size: 25, weight: .black))
                .foregroundStyle(selected ? Color(red: 0.90, green: 0.12, blue: 0.50) : inactiveTint)
        case .quick:
            Image(systemName: "bolt.fill")
                .font(.system(size: 24, weight: .black))
                .foregroundStyle(selected ? Color(red: 0.86, green: 0.16, blue: 0.14) : inactiveTint)
        case .arrow:
            Image(systemName: "arrow.up.right.circle.fill")
                .font(.system(size: 25, weight: .black))
                .foregroundStyle(selected ? Color(red: 0.12, green: 0.46, blue: 0.88) : inactiveTint)
        case .master:
            Image(systemName: "shield.lefthalf.filled")
                .font(.system(size: 24, weight: .black))
                .foregroundStyle(selected ? Color(red: 0.68, green: 0.18, blue: 0.08) : inactiveTint)
        }
    }

    private func playerCountCheckbox(count: Int, label: String) -> some View {
        let checked = (effectivePlayerCount == count)
        return Button {
            coordinator.audio.playUITap()
            if count != 4 {
                teamUpEnabled = false
            }
            playerCount = count
        } label: {
            HStack(spacing: 6) {
                Text(label)
                    .font(.system(size: 16, weight: .heavy, design: .rounded))
                    .foregroundStyle(.white)

                ludoCheckboxBox(checked: checked)
            }
            .frame(minHeight: 44)
        }
        .buttonStyle(.plain)
    }

    private func ludoCheckboxBox(checked: Bool) -> some View {
        ZStack {
            RoundedRectangle(cornerRadius: 5, style: .continuous)
                .fill(RoyalTokens.offlineCheckboxFill)
                .frame(width: 26, height: 26)
                .overlay(
                    RoundedRectangle(cornerRadius: 5, style: .continuous)
                        .strokeBorder(Color(red: 0.94, green: 0.70, blue: 0.24), lineWidth: 1.5)
                )

            if checked {
                Image(systemName: "checkmark")
                    .font(.system(size: 15, weight: .black))
                    .foregroundStyle(Color(red: 0.22, green: 0.96, blue: 0.24))
            }
        }
    }

    private func optionTogglePill(title: String, icon: String, isOn: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 6) {
                Image(systemName: icon)
                    .font(.system(size: 12, weight: .bold))
                Text(title)
                    .font(.system(size: 11, weight: .black, design: .rounded))
            }
            .foregroundStyle(isOn ? Color.black : .white)
            .padding(.horizontal, 12)
            .frame(minHeight: 42)
            .background(
                Capsule()
                    .fill(isOn ? RoyalTokens.burnishedGold : RoyalTokens.offlineInputFill)
            )
            .overlay(
                Capsule()
                    .strokeBorder(isOn ? Color.white.opacity(0.65) : RoyalTokens.burnishedGold.opacity(0.35), lineWidth: 1.2)
            )
        }
        .buttonStyle(.plain)
    }

    private func playerRow(rowIndex: Int, seat: Seat) -> some View {
        let isBot = botIndices.contains(rowIndex)
        return HStack(spacing: 10) {
            Button {
                if !teamUpEnabled && playerCount == 2 {
                    coordinator.audio.playUITap()
                    useAltDiagonalIn2P.toggle()
                }
            } label: {
                LudoStarCrownTokenBadge(seat: seat, size: 38)
                    .frame(width: 44, height: 44)
            }
            .buttonStyle(.plain)
            .accessibilityLabel("\(seat.defaultName) color token")

            HStack {
                TextField(
                    "Player \(rowIndex + 1)",
                    text: Binding(
                        get: { playerNames[rowIndex] ?? "Player \(rowIndex + 1)" },
                        set: { playerNames[rowIndex] = $0 }
                    )
                )
                .font(.system(size: 15, weight: .bold, design: .rounded))
                .foregroundStyle(.white)
                .textInputAutocapitalization(.words)
                .submitLabel(.done)

                if rowIndex > 0 {
                    Button {
                        coordinator.audio.playUITap()
                        if isBot {
                            botIndices.remove(rowIndex)
                        } else {
                            botIndices.insert(rowIndex)
                        }
                    } label: {
                        Text(isBot ? "BOT" : "HUMAN")
                            .font(.system(size: 10, weight: .black, design: .rounded))
                            .foregroundStyle(isBot ? Color.black : .white.opacity(0.88))
                            .padding(.horizontal, 9)
                            .frame(minHeight: 30)
                            .background(
                                Capsule()
                                    .fill(isBot ? RoyalTokens.burnishedGold : Color.white.opacity(0.16))
                            )
                    }
                    .buttonStyle(.plain)
                } else {
                    Text("YOU")
                        .font(.system(size: 10, weight: .black, design: .rounded))
                        .foregroundStyle(RoyalTokens.softGold)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4)
                        .background(Color.black.opacity(0.26), in: Capsule())
                }
            }
            .padding(.horizontal, 12)
            .frame(height: 44)
            .background(
                RoundedRectangle(cornerRadius: 11, style: .continuous)
                    .fill(RoyalTokens.offlineInputFill)
            )
        }
    }

    private func launchMatch() {
        if let name0 = playerNames[0], !name0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            coordinator.profileStore.updateDisplayName(name0)
        }

        let seats = activeSeats.enumerated().map { idx, seat in
            let isBot = botIndices.contains(idx)
            let raw = (playerNames[idx] ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            let fallback = isBot ? "\(seat.defaultName) Bot" : (idx == 0 ? coordinator.profileStore.profile.displayName : "Player \(idx + 1)")
            let finalName = (isBot && raw == "Player \(idx + 1)") ? fallback : (raw.isEmpty ? fallback : raw)
            return PlayerSeatConfig(
                seat: seat,
                name: finalName,
                controller: isBot ? .bot : .human
            )
        }

        let resolvedMode: PlayMode
        if teamUpEnabled {
            resolvedMode = .teamUp2v2
        } else if seats.contains(where: { $0.controller == .bot }) {
            resolvedMode = .vsBots
        } else {
            resolvedMode = .passAndPlay
        }

        let captureGate: Bool = switch selectedVariant {
        case .master: true
        case .quick: quickCaptureGateEnabled
        case .classic, .arrow: false
        }

        let podiumActive = !teamUpEnabled && activeSeats.count >= 3 && continueForPodium

        let config = MatchConfig(
            playMode: resolvedMode,
            variant: selectedVariant,
            quickCaptureGateEnabled: captureGate,
            continueForPodium: podiumActive,
            turnTimer: turnTimer,
            seats: seats
        )
        coordinator.startNewMatch(config: config)
        dismiss()
    }
}
