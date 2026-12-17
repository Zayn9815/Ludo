import SwiftUI
import LudoCore

/// Authentic Ludo Star "PLAY OFFLINE" full-screen setup view (`IMG_1407.png` & `IMG_1408.png`):
/// - Vibrant Ludo Star olive-emerald backdrop + top "PLAY OFFLINE" plaque + red ribbon `[X]` close button
/// - "SELECT VARIATION" 4 circular 3D medallions: `CLASSIC`, `QUICK`, `BLITZ` (Quick + Capture Gate), `MASTER`
/// - "CHOOSE NAME AND COLOR" dark forest card with `2P / 3P / 4P` purple-gold checkboxes,
///   circular Ludo Star gold-rimmed Crown token badges, `"Player 1...4"` fields, and Human/Bot chips
/// - `"Play TEAM UP mode"` purple-gold checkbox + compact Turn Timer pill
/// - Iconic glossy 3D green-and-gold `"START"` pill button.
struct MatchSetupSheet: View {
    @Environment(\.dismiss) private var dismiss

    enum VariationBadge: String, CaseIterable, Identifiable {
        case classic = "CLASSIC"
        case quick = "ARROW"
        case blitz = "BLITZ"
        case master = "MASTER"

        var id: String { rawValue }
    }

    let coordinator: AppCoordinator

    @State private var selectedBadge: VariationBadge
    @State private var playerCount: Int = 2
    @State private var teamUpEnabled: Bool
    @State private var useAltDiagonalIn2P: Bool = false
    @State private var turnTimer: TurnTimerOption = .twenty
    @State private var playerNames: [Int: String] = [
        0: "Player 1",
        1: "Player 2",
        2: "Player 3",
        3: "Player 4"
    ]
    @State private var botIndices: Set<Int>

    init(coordinator: AppCoordinator, initialMode: PlayMode, initialVariant: RuleVariant) {
        self.coordinator = coordinator
        let initialBadge: VariationBadge = switch initialVariant {
        case .classic: .classic
        case .quick: .quick
        case .master: .master
        }
        _selectedBadge = State(initialValue: initialBadge)
        _teamUpEnabled = State(initialValue: initialMode == .teamUp2v2)
        _playerCount = State(initialValue: initialMode == .teamUp2v2 ? 4 : 2)
        _botIndices = State(initialValue: initialMode == .vsBots || initialMode == .teamUp2v2 ? [1, 2, 3] : [])
    }

    private var activeSeats: [Seat] {
        let count = teamUpEnabled ? 4 : playerCount
        switch count {
        case 2:
            // Mandatory 1v1 diagonal seating (Red 0 & Yellow 2, or Green 1 & Blue 3 if tapped!)
            return useAltDiagonalIn2P ? [.green, .blue] : [.red, .yellow]
        case 3:
            return [.red, .green, .yellow]
        default:
            return [.red, .green, .yellow, .blue]
        }
    }

    var body: some View {
        ZStack(alignment: .top) {
            // Iconic Ludo Star Olive-Emerald gradient background (IMG_1407, IMG_1408)
            LinearGradient(
                colors: [RoyalTokens.offlineBgTop, RoyalTokens.offlineBgBottom],
                startPoint: .top,
                endPoint: .bottom
            )
            .ignoresSafeArea()

            VStack(spacing: 18) {
                // Top Header Plaque + Red Close Ribbon [X]
                ZStack(alignment: .topTrailing) {
                    Text(botIndices.isEmpty ? "PLAY OFFLINE" : "PLAY VS BOTS")
                        .font(.system(size: 21, weight: .heavy, design: .rounded))
                        .foregroundStyle(.white)
                        .shadow(color: .black.opacity(0.35), radius: 1, x: 0, y: 1.5)
                        .frame(width: 244, height: 64)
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
                            RoundedRectangle(cornerRadius: 9, style: .continuous)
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
                                    RoundedRectangle(cornerRadius: 9, style: .continuous)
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

                ScrollView(showsIndicators: false) {
                    VStack(spacing: 20) {
                        // MARK: - SELECT VARIATION (IMG_1407, IMG_1408)
                        VStack(spacing: 12) {
                            Text("SELECT VARIATION")
                                .font(.system(size: 17, weight: .heavy, design: .rounded))
                                .foregroundStyle(Color(red: 0.18, green: 0.30, blue: 0.10))

                            HStack(spacing: 16) {
                                ForEach(VariationBadge.allCases) { badge in
                                    variationMedallion(badge)
                                }
                            }

                            Text(variationDescription)
                                .font(.system(size: 12, weight: .semibold))
                                .foregroundStyle(.white.opacity(0.92))
                        }

                        // MARK: - CHOOSE NAME AND COLOR (IMG_1407, IMG_1408)
                        VStack(spacing: 10) {
                            Text("CHOOSE NAME AND COLOR")
                                .font(.system(size: 16, weight: .heavy, design: .rounded))
                                .foregroundStyle(Color(red: 0.18, green: 0.30, blue: 0.10))

                            VStack(spacing: 12) {
                                // 2P / 3P / 4P Checkboxes
                                HStack(spacing: 20) {
                                    playerCountCheckbox(count: 2, label: "2P")
                                    playerCountCheckbox(count: 3, label: "3P")
                                    playerCountCheckbox(count: 4, label: "4P")
                                }
                                .padding(.top, 4)

                                // Player Name & Color Token Rows
                                VStack(spacing: 10) {
                                    ForEach(Array(activeSeats.enumerated()), id: \.element) { rowIdx, seat in
                                        playerRow(rowIndex: rowIdx, seat: seat)
                                    }
                                }
                            }
                            .padding(18)
                            .frame(maxWidth: .infinity)
                            .background(
                                RoundedRectangle(cornerRadius: 16, style: .continuous)
                                    .fill(RoyalTokens.offlineCardFill)
                            )
                            .padding(.horizontal, 24)
                        }

                        // MARK: - Play TEAM UP mode Checkbox + Turn Timer Chip
                        VStack(spacing: 12) {
                            Button {
                                coordinator.audio.playUITap()
                                teamUpEnabled.toggle()
                                if teamUpEnabled {
                                    playerCount = 4
                                }
                            } label: {
                                HStack(spacing: 12) {
                                    Text("Play TEAM UP mode")
                                        .font(.system(size: 15, weight: .heavy, design: .rounded))
                                        .foregroundStyle(.white)

                                    ludoCheckboxBox(checked: teamUpEnabled)
                                }
                            }
                            .buttonStyle(.plain)

                            // Compact non-intrusive Turn Timer selector pill
                            HStack(spacing: 8) {
                                Text("Turn Timer:")
                                    .font(.system(size: 12, weight: .bold))
                                    .foregroundStyle(.white.opacity(0.88))

                                ForEach(TurnTimerOption.allCases) { opt in
                                    Button {
                                        coordinator.audio.playUITap()
                                        turnTimer = opt
                                    } label: {
                                        Text(opt.label)
                                            .font(.system(size: 12, weight: .heavy))
                                            .foregroundStyle(turnTimer == opt ? Color.black : .white)
                                            .padding(.horizontal, 10)
                                            .padding(.vertical, 5)
                                            .background(
                                                Capsule()
                                                    .fill(turnTimer == opt ? RoyalTokens.burnishedGold : RoyalTokens.offlineInputFill)
                                            )
                                    }
                                    .buttonStyle(.plain)
                                }
                            }
                        }

                        // MARK: - Iconic Glossy Green & Gold START Button (IMG_1407, IMG_1408)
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

                                // White top-left specular gloss oval matching IMG_1407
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
                            .frame(width: 215, height: 58)
                        }
                        .buttonStyle(.plain)
                        .padding(.top, 4)
                        .padding(.bottom, 28)
                    }
                }
            }
        }
    }

    // MARK: - Subcomponents

    private var variationDescription: String {
        switch selectedBadge {
        case .classic: return "Classic Ludo Star — Get all 4 tokens to the Crown"
        case .quick: return "Quick Mode — First 1 token to reach the Crown wins"
        case .blitz: return "Blitz Gate — 1 token to win, requires 1 enemy capture first"
        case .master: return "Master Mode — Twin Blockades & mandatory captures"
        }
    }

    private func variationMedallion(_ badge: VariationBadge) -> some View {
        let selected = (selectedBadge == badge)
        return Button {
            coordinator.audio.playUITap()
            selectedBadge = badge
        } label: {
            VStack(spacing: 6) {
                ZStack {
                    // Outer dark olive socket ring
                    Circle()
                        .fill(Color(red: 0.21, green: 0.36, blue: 0.14))
                        .frame(width: 68, height: 68)
                        .overlay(
                            Circle()
                                .strokeBorder(
                                    selected ? Color.white.opacity(0.85) : Color.white.opacity(0.18),
                                    lineWidth: selected ? 2 : 1
                                )
                        )

                    // Inner 3D coin medallion (gold when selected, brushed sage-silver when unselected)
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

                    medallionIcon(for: badge, selected: selected)
                }

                Text(badge.rawValue)
                    .font(.system(size: 13, weight: .black, design: .rounded))
                    .foregroundStyle(selected ? Color.white : Color(red: 0.14, green: 0.26, blue: 0.08))
                    .shadow(color: selected ? .black.opacity(0.65) : .clear, radius: 1, x: 0, y: 1.5)
            }
        }
        .buttonStyle(.plain)
    }

    @ViewBuilder
    private func medallionIcon(for badge: VariationBadge, selected: Bool) -> some View {
        switch badge {
        case .classic:
            Image(systemName: "star.fill")
                .font(.system(size: 26, weight: .black))
                .foregroundStyle(
                    selected
                        ? Color(red: 0.92, green: 0.12, blue: 0.54)
                        : Color(red: 0.25, green: 0.38, blue: 0.26)
                )
        case .quick:
            Image(systemName: "arrow.up.right")
                .font(.system(size: 24, weight: .black))
                .foregroundStyle(selected ? Color(red: 0.72, green: 0.14, blue: 0.10) : Color(red: 0.25, green: 0.38, blue: 0.26))
        case .blitz:
            Image(systemName: "bolt.fill")
                .font(.system(size: 24, weight: .black))
                .foregroundStyle(selected ? Color(red: 0.86, green: 0.16, blue: 0.14) : Color(red: 0.25, green: 0.38, blue: 0.26))
        case .master:
            Text("2")
                .font(.system(size: 26, weight: .black, design: .rounded))
                .foregroundStyle(selected ? Color(red: 0.68, green: 0.18, blue: 0.08) : Color(red: 0.25, green: 0.38, blue: 0.26))
        }
    }

    private func playerCountCheckbox(count: Int, label: String) -> some View {
        let effectiveCount = teamUpEnabled ? 4 : playerCount
        let checked = (effectiveCount == count)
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
            RoundedRectangle(cornerRadius: 4, style: .continuous)
                .fill(RoyalTokens.offlineCheckboxFill)
                .frame(width: 28, height: 28)
                .overlay(
                    RoundedRectangle(cornerRadius: 4, style: .continuous)
                        .strokeBorder(Color(red: 0.94, green: 0.70, blue: 0.24), lineWidth: 1.5)
                )

            if checked {
                Image(systemName: "checkmark")
                    .font(.system(size: 16, weight: .black))
                    .foregroundStyle(Color(red: 0.22, green: 0.96, blue: 0.24))
            }
        }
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
                LudoStarCrownTokenBadge(seat: seat, size: 36)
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
                .font(.system(size: 15, weight: .semibold, design: .serif))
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
                            .font(.system(size: 10, weight: .black))
                            .foregroundStyle(isBot ? Color.black : .white.opacity(0.85))
                            .padding(.horizontal, 8)
                            .padding(.vertical, 5)
                            .background(
                                Capsule()
                                    .fill(isBot ? RoyalTokens.burnishedGold : Color.white.opacity(0.14))
                            )
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 12)
            .frame(height: 44)
            .background(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(RoyalTokens.offlineInputFill)
            )
        }
    }

    private func launchMatch() {
        let variant: RuleVariant
        let captureGate: Bool
        switch selectedBadge {
        case .classic:
            variant = .classic
            captureGate = false
        case .quick:
            variant = .quick
            captureGate = false
        case .blitz:
            variant = .quick
            captureGate = true
        case .master:
            variant = .master
            captureGate = false
        }

        let seats = activeSeats.enumerated().map { idx, seat in
            let isBot = botIndices.contains(idx)
            let raw = (playerNames[idx] ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            let fallback = isBot ? "Bot \(idx + 1)" : "Player \(idx + 1)"
            let finalName = raw.isEmpty ? fallback : raw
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

        let config = MatchConfig(
            playMode: resolvedMode,
            variant: variant,
            quickCaptureGateEnabled: captureGate,
            turnTimer: turnTimer,
            seats: seats
        )
        coordinator.startNewMatch(config: config)
        dismiss()
    }
}
