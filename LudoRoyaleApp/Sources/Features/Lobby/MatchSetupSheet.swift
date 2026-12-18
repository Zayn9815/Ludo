import SwiftUI
import LudoCore

/// Brand-new Velvet & Gold Bet Card Carousel + Glossy Rule Variant Medallions (`mutb_bet_card_*` + `lobby2`/`lobby3`).
/// Replaces the legacy green/dark setup sheet completely.
struct MatchSetupSheet: View {
    @Environment(\.dismiss) private var dismiss

    let coordinator: AppCoordinator
    let initialMode: PlayMode
    let initialVariant: RuleVariant
    let initialPlayerCount: Int

    @State private var playMode: PlayMode
    @State private var variant: RuleVariant
    @State private var playerCount: Int
    @State private var selectedBetTier: BetTableTier = .gold
    @State private var masterStyle: MasterBlockadeStyle = .jointTokenAuthentic
    @State private var quickCaptureGate: Bool
    @State private var undoEnabled: Bool = true
    @State private var turnTimer: TurnTimerOption = .twenty

    init(
        coordinator: AppCoordinator,
        initialMode: PlayMode,
        initialVariant: RuleVariant,
        initialPlayerCount: Int = 4
    ) {
        self.coordinator = coordinator
        self.initialMode = initialMode
        self.initialVariant = initialVariant
        self.initialPlayerCount = initialPlayerCount
        _playMode = State(initialValue: initialMode)
        _variant = State(initialValue: initialVariant)
        _playerCount = State(initialValue: initialMode == .teamUp2v2 ? 4 : initialPlayerCount)
        _quickCaptureGate = State(initialValue: initialVariant.defaultCaptureGateEnabled)
    }

    var body: some View {
        ArcadeModalShell(
            title: "\(playMode.title.uppercased())",
            subtitle: "Choose Rule Medallion & Velvet Bet Table",
            onClose: {
                coordinator.audio.playUITap()
                dismiss()
            }
        ) {
            ScrollView(showsIndicators: false) {
                VStack(spacing: 16) {
                    // 1. Glossy Rule Variant Medallions (Classic, Arrow, Blitz, Master, 8-Min)
                    variantMedallionRow

                    // 2. Horizontal Velvet & Gold Tabletop Bet Card Carousel
                    velvetBetCardCarousel

                    // 3. Compact Match Options Card (Players, Master Joint Toggle, Undo, Timer)
                    optionsVelvetPanel

                    // 4. Giant 3D-Extruded Emerald PLAY CTA
                    ArcadeButton3D(
                        title: "PLAY \(variant.badgeLabel)",
                        subtitle: "Prize Pool: \(selectedBetTier.prizePoolCoins(for: variant, playerCount: effectivePlayerCount).formatted()) Coins",
                        iconSystemName: "play.fill",
                        ramp: ArcadePalette.emeraldButton,
                        height: 58,
                        fontSize: 21
                    ) {
                        coordinator.audio.playUITap()
                        launchConfiguredMatch()
                    }
                    .padding(.top, 4)
                }
                .padding(.horizontal, 16)
                .padding(.bottom, 26)
            }
        }
    }

    private var effectivePlayerCount: Int {
        playMode == .teamUp2v2 ? 4 : playerCount
    }

    // MARK: - Glossy Rule Variant Medallions (`lobby2` / `lobby3` gold+magenta active badges)

    private var variantMedallionRow: some View {
        VStack(spacing: 8) {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 10) {
                    ForEach(RuleVariant.allCases) { item in
                        let selected = (variant == item)
                        Button {
                            coordinator.audio.playUITap()
                            variant = item
                            quickCaptureGate = item.defaultCaptureGateEnabled
                        } label: {
                            VStack(spacing: 5) {
                                ZStack {
                                    Circle()
                                        .fill(
                                            LinearGradient(
                                                colors: selected
                                                    ? [ArcadePalette.goldLight, ArcadePalette.goldBright, ArcadePalette.goldRich]
                                                    : [Color(red: 0.44, green: 0.54, blue: 0.52), Color(red: 0.25, green: 0.34, blue: 0.33)],
                                                startPoint: .top,
                                                endPoint: .bottom
                                            )
                                        )
                                        .frame(width: 56, height: 56)
                                        .overlay(
                                            Circle()
                                                .strokeBorder(selected ? .white : Color.white.opacity(0.25), lineWidth: selected ? 2.4 : 1.2)
                                        )
                                        .shadow(color: selected ? ArcadePalette.goldBright.opacity(0.6) : .black.opacity(0.35), radius: 6, x: 0, y: 3)

                                    Image(systemName: iconName(for: item))
                                        .font(.system(size: 24, weight: .black))
                                        .foregroundStyle(selected ? ArcadePalette.rubyButton.top : .white.opacity(0.8))
                                        .shadow(color: .black.opacity(0.35), radius: 1, x: 0, y: 1)
                                }

                                Text(item.title.uppercased())
                                    .font(ArcadeFont.extraBold(9.5))
                                    .foregroundStyle(selected ? ArcadePalette.goldLight : .white.opacity(0.68))

                                if item.stakeMultiplier > 1.0 {
                                    Text(String(format: "%.1fx", item.stakeMultiplier))
                                        .font(ArcadeFont.extraBold(8))
                                        .foregroundStyle(.white)
                                        .padding(.horizontal, 5)
                                        .padding(.vertical, 1)
                                        .background(ArcadePalette.rubyButton.top, in: Capsule())
                                }
                            }
                            .frame(width: 66)
                        }
                        .buttonStyle(ArcadePressStyle())
                    }
                }
                .padding(.horizontal, 2)
            }

            Text(variant.subtitle)
                .font(ArcadeFont.bold(11.5))
                .foregroundStyle(ArcadePalette.goldLight)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 12)
                .padding(.vertical, 6)
                .background(ArcadePalette.plumDeepest.opacity(0.65), in: Capsule())
        }
    }

    private func iconName(for v: RuleVariant) -> String {
        switch v {
        case .classic:         return "star.fill"
        case .quick:           return "hare.fill"
        case .arrow:           return "arrow.up.right.circle.fill"
        case .blitz:           return "bolt.fill"
        case .master:          return "2.circle.fill"
        case .timedTournament: return "timer"
        }
    }

    // MARK: - Velvet & Gold Bet Card Carousel (`mutb_bet_card_*`)

    private var velvetBetCardCarousel: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 12) {
                ForEach(BetTableTier.allCases) { tier in
                    let isSelected = (selectedBetTier == tier)
                    let entry = tier.entryCoins(for: variant)
                    let prize = tier.prizePoolCoins(for: variant, playerCount: effectivePlayerCount)

                    Button {
                        coordinator.audio.playUITap()
                        selectedBetTier = tier
                    } label: {
                        ArcadeVelvetCard(
                            topColor: betCardColors(tier).0,
                            bottomColor: betCardColors(tier).1,
                            borderWidth: isSelected ? 3.2 : 1.6,
                            cornerRadius: 22,
                            shineEnabled: isSelected
                        ) {
                            VStack(spacing: 8) {
                                HStack {
                                    Text(tier.title)
                                        .font(ArcadeFont.display(16))
                                        .foregroundStyle(ArcadePalette.goldLight)
                                        .shadow(color: .black.opacity(0.65), radius: 1, x: 0, y: 1.5)
                                    Spacer()
                                    Image(tier.chestDropTier.assetName)
                                        .resizable()
                                        .scaledToFit()
                                        .frame(width: 30, height: 30)
                                }

                                HStack(spacing: 12) {
                                    Image("arcade_coin_pile")
                                        .resizable()
                                        .scaledToFit()
                                        .frame(width: 58, height: 58)

                                    VStack(alignment: .leading, spacing: 3) {
                                        Text("WIN PRIZE")
                                            .font(ArcadeFont.extraBold(9))
                                            .foregroundStyle(.white.opacity(0.75))
                                        Text("\(prize.formatted())")
                                            .font(ArcadeFont.display(24))
                                            .foregroundStyle(ArcadePalette.goldBright)
                                            .shadow(color: .black.opacity(0.6), radius: 2, x: 0, y: 2)
                                        Text("Entry: \(entry.formatted()) Coins")
                                            .font(ArcadeFont.bold(10))
                                            .foregroundStyle(.white.opacity(0.85))
                                    }
                                    Spacer(minLength: 0)
                                }
                            }
                            .padding(14)
                            .frame(width: 248)
                        }
                        .scaleEffect(isSelected ? 1.02 : 0.94)
                        .opacity(isSelected ? 1.0 : 0.78)
                    }
                    .buttonStyle(ArcadePressStyle())
                }
            }
            .padding(.vertical, 6)
        }
    }

    private func betCardColors(_ tier: BetTableTier) -> (Color, Color) {
        switch tier {
        case .trainee: return (Color(red: 0.25, green: 0.45, blue: 0.30), Color(red: 0.12, green: 0.24, blue: 0.16))
        case .bronze:  return (Color(red: 0.56, green: 0.30, blue: 0.14), Color(red: 0.30, green: 0.14, blue: 0.06))
        case .silver:  return (Color(red: 0.32, green: 0.40, blue: 0.54), Color(red: 0.16, green: 0.21, blue: 0.32))
        case .gold:    return (Color(red: 0.68, green: 0.12, blue: 0.48), Color(red: 0.33, green: 0.05, blue: 0.34))
        case .diamond: return (Color(red: 0.10, green: 0.46, blue: 0.76), Color(red: 0.05, green: 0.20, blue: 0.44))
        case .crystal: return (Color(red: 0.48, green: 0.16, blue: 0.76), Color(red: 0.22, green: 0.06, blue: 0.42))
        case .titan:   return (Color(red: 0.74, green: 0.14, blue: 0.22), Color(red: 0.32, green: 0.04, blue: 0.14))
        }
    }

    // MARK: - Compact Options Panel

    private var optionsVelvetPanel: some View {
        ArcadeVelvetCard(borderWidth: 1.6, cornerRadius: 18) {
            VStack(spacing: 12) {
                if playMode != .teamUp2v2 {
                    HStack {
                        Text("PLAYERS")
                            .font(ArcadeFont.extraBold(11))
                            .foregroundStyle(ArcadePalette.goldLight)
                        Spacer()
                        HStack(spacing: 6) {
                            ForEach([2, 3, 4], id: \.self) { count in
                                pillChoice(label: "\(count)P", selected: playerCount == count) {
                                    playerCount = count
                                }
                            }
                        }
                    }
                }

                HStack {
                    Text("MODE")
                        .font(ArcadeFont.extraBold(11))
                        .foregroundStyle(ArcadePalette.goldLight)
                    Spacer()
                    HStack(spacing: 6) {
                        pillChoice(label: "VS BOTS", selected: playMode == .vsBots) { playMode = .vsBots }
                        pillChoice(label: "PASS & PLAY", selected: playMode == .passAndPlay) { playMode = .passAndPlay }
                        pillChoice(label: "2v2", selected: playMode == .teamUp2v2) { playMode = .teamUp2v2 }
                    }
                }

                if variant == .master {
                    HStack {
                        Text("MASTER RULE")
                            .font(ArcadeFont.extraBold(11))
                            .foregroundStyle(ArcadePalette.goldLight)
                        Spacer()
                        HStack(spacing: 6) {
                            pillChoice(label: "JOINT (2/4/6)", selected: masterStyle == .jointTokenAuthentic) {
                                masterStyle = .jointTokenAuthentic
                            }
                            pillChoice(label: "BLOCKADE", selected: masterStyle == .classicTwinBlockade) {
                                masterStyle = .classicTwinBlockade
                            }
                        }
                    }
                }

                HStack {
                    Text("TURN TIMER")
                        .font(ArcadeFont.extraBold(11))
                        .foregroundStyle(ArcadePalette.goldLight)
                    Spacer()
                    HStack(spacing: 5) {
                        ForEach(TurnTimerOption.allCases) { opt in
                            pillChoice(label: opt.label, selected: turnTimer == opt) { turnTimer = opt }
                        }
                    }
                }

                Toggle(isOn: $undoEnabled) {
                    Text("Enable Post-Roll Undo & High/Low Cards")
                        .font(ArcadeFont.bold(12))
                        .foregroundStyle(.white)
                }
                .tint(ArcadePalette.emeraldButton.top)
            }
            .padding(14)
        }
    }

    private func pillChoice(label: String, selected: Bool, action: @escaping () -> Void) -> some View {
        Button {
            coordinator.audio.playUITap()
            action()
        } label: {
            Text(label)
                .font(ArcadeFont.extraBold(10))
                .foregroundStyle(selected ? Color.black : .white)
                .padding(.horizontal, 10)
                .padding(.vertical, 6)
                .background(selected ? ArcadePalette.goldBright : ArcadePalette.plumDeepest, in: Capsule())
                .overlay(Capsule().strokeBorder(ArcadePalette.goldBright.opacity(selected ? 1.0 : 0.4), lineWidth: 1.2))
        }
        .buttonStyle(ArcadePressStyle())
    }

    private func launchConfiguredMatch() {
        let profileName = coordinator.profileStore.profile.displayName
        let config = MatchConfig.standard(
            playMode: playMode,
            variant: variant,
            playerCount: effectivePlayerCount,
            quickCaptureGateEnabled: quickCaptureGate,
            masterBlockadeStyle: masterStyle,
            turnTimer: turnTimer,
            undoEnabled: undoEnabled,
            betTier: selectedBetTier,
            customNames: [.red: profileName]
        )
        coordinator.startNewMatch(config: config)
    }
}
