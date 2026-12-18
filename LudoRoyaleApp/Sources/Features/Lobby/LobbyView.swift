import SwiftUI
import LudoCore

/// Brand-new Ludo Star Revamp Lobby (`lobby_revamp`, `lobby_revamp_hud_9slice`, `mode_*`, `chest_*`):
/// - Curved Royal Plum-Velvet Top HUD Bar (Ornate Lion Avatar + Level/VIP + Gold Coins `+` + Gems `+` + Settings)
/// - Floating Event Side-Rails (Daily Rewards, Lucky Wheel, Magic Pick, Season Pass, Trophy Road, Achievements)
/// - 2x2 Glossy Painted Isometric 3D Mode Cards (1 ON 1, 4 PLAYERS, TEAM UP 2v2, PRIVATE / FRIENDS)
///   + Wide Arcade Strips for Offline (Pass & Play / Vs Bots), 8-Min Tournament, & Clubs / Ludo Twist
/// - Live 4-Slot Jewel Treasure Chest Dock
/// - Curved Plum-Velvet Bottom Navigation Bar (Home | Clubs | Collection | Online | Shop).
struct LobbyView: View {
    let coordinator: AppCoordinator

    @State private var floatPulse: Bool = false

    var body: some View {
        let profile = coordinator.profileStore.profile

        ZStack {
            ArcadeDamaskBackground()

            VStack(spacing: 0) {
                // 1. Curved Plum-Velvet Top HUD Bar
                topArcadeHUDBar(profile: profile)

                // 2. Main Scrollable Revamp Stage
                ScrollView(showsIndicators: false) {
                    VStack(spacing: 12) {
                        // Hero Crown Crest + Floating Left/Right Event Side-Rails
                        heroAndSideRailsSection(profile: profile)

                        if AppLogger.shared.hasUnreadCrashOrError {
                            crashAlertBanner
                        }

                        if let saved = coordinator.settings.savedMatchSummary {
                            resumeSavedMatchBanner(saved)
                        }

                        // Primary 2x2 Painted Isometric 3D Arcade Mode Grid
                        LazyVGrid(
                            columns: [
                                GridItem(.flexible(), spacing: 12),
                                GridItem(.flexible(), spacing: 12)
                            ],
                            spacing: 12
                        ) {
                            paintedModeCard(
                                title: "1 ON 1",
                                subtitle: "Classic • Arrow • Blitz",
                                assetName: "arcade_mode_1on1",
                                topColor: Color(red: 0.14, green: 0.68, blue: 0.96),
                                bottomColor: Color(red: 0.05, green: 0.34, blue: 0.72),
                                lipColor: Color(red: 0.03, green: 0.19, blue: 0.46),
                                phaseOffset: 0.0
                            ) {
                                coordinator.audio.playUITap()
                                coordinator.presentedSheet = .matchSetup(.vsBots, .classic, 2)
                            }

                            paintedModeCard(
                                title: "4 PLAYERS",
                                subtitle: "4-Way Royal Battle",
                                assetName: "arcade_mode_4player",
                                topColor: Color(red: 0.24, green: 0.82, blue: 0.30),
                                bottomColor: Color(red: 0.08, green: 0.50, blue: 0.16),
                                lipColor: Color(red: 0.04, green: 0.31, blue: 0.08),
                                phaseOffset: 0.9
                            ) {
                                coordinator.audio.playUITap()
                                coordinator.presentedSheet = .matchSetup(.vsBots, .classic, 4)
                            }

                            paintedModeCard(
                                title: "TEAM UP 2v2",
                                subtitle: "Dice Share • Duo Dash",
                                assetName: "arcade_mode_teamup",
                                topColor: Color(red: 0.95, green: 0.27, blue: 0.42),
                                bottomColor: Color(red: 0.68, green: 0.08, blue: 0.25),
                                lipColor: Color(red: 0.42, green: 0.03, blue: 0.14),
                                phaseOffset: 1.8
                            ) {
                                coordinator.audio.playUITap()
                                coordinator.presentedSheet = .matchSetup(.teamUp2v2, .classic, 4)
                            }

                            paintedModeCard(
                                title: "FRIENDS",
                                subtitle: "7-Digit Private Room",
                                assetName: "arcade_mode_friends",
                                topColor: Color(red: 0.98, green: 0.68, blue: 0.12),
                                bottomColor: Color(red: 0.76, green: 0.38, blue: 0.03),
                                lipColor: Color(red: 0.48, green: 0.21, blue: 0.01),
                                phaseOffset: 2.7
                            ) {
                                coordinator.audio.playUITap()
                                coordinator.presentedSheet = .onlineHub
                            }
                        }

                        // Secondary Arcade Mode Banners: Offline Pass & Play + 8-Min Arena + Clubs
                        HStack(spacing: 10) {
                            wideFeatureTile(
                                title: "PASS & PLAY",
                                subtitle: "Offline Local",
                                assetName: "arcade_mode_offline",
                                accent: ArcadePalette.emeraldButton
                            ) {
                                coordinator.audio.playUITap()
                                coordinator.presentedSheet = .matchSetup(.passAndPlay, .classic, 4)
                            }

                            wideFeatureTile(
                                title: "8-MIN ARENA",
                                subtitle: "Timed Cup",
                                assetName: "arcade_trophy_cup",
                                accent: ArcadePalette.amethystButton
                            ) {
                                coordinator.audio.playUITap()
                                coordinator.presentedSheet = .matchSetup(.vsBots, .timedTournament, 4)
                            }
                        }

                        // Clubs & Ludo Twist Banner
                        clubsHeroStrip

                        // 3. Live 4-Slot Jewel Treasure Chest Dock
                        chestDockSection(profile: profile)
                    }
                    .padding(.horizontal, 14)
                    .padding(.top, 8)
                    .padding(.bottom, 16)
                }

                // 4. Curved Plum-Velvet Bottom Navigation Bar
                bottomArcadeNavBar
            }

            // Skippable 3-Step FTUE Interactive Welcome Overlay (first launch)
            if coordinator.showFTUETutorial {
                FTUETutorialOverlayView(
                    onComplete: {
                        coordinator.profileStore.markFTUECompleted()
                        coordinator.showFTUETutorial = false
                    }
                )
                .transition(.opacity)
                .zIndex(50)
            }
        }
        .onAppear {
            withAnimation(AnimationTimingSpec.idleSineLoop(duration: 1.5)) {
                floatPulse = true
            }
            if !coordinator.profileStore.profile.hasCompletedFTUE {
                coordinator.showFTUETutorial = true
            }
        }
    }

    // MARK: - Top Curved Plum-Velvet HUD Bar

    private func topArcadeHUDBar(profile: OfflinePlayerProfile) -> some View {
        HStack(spacing: 8) {
            // Ornate Framed Lion King Profile Button
            Button {
                coordinator.audio.playUITap()
                coordinator.presentedSheet = .profile
            } label: {
                HStack(spacing: 7) {
                    ZStack(alignment: .bottomTrailing) {
                        ZStack {
                            Circle()
                                .fill(ArcadePalette.goldBorderGradient)
                            Image(profile.avatar.paintedAssetName ?? "arcade_avatar_lion")
                                .resizable()
                                .scaledToFill()
                                .padding(2.5)
                                .clipShape(Circle())
                        }
                        .frame(width: 44, height: 44)

                        Text("\(profile.level)")
                            .font(ArcadeFont.extraBold(9))
                            .foregroundStyle(Color.black)
                            .padding(.horizontal, 5)
                            .padding(.vertical, 1)
                            .background(ArcadePalette.goldBright, in: Capsule())
                            .overlay(Capsule().strokeBorder(.white, lineWidth: 1))
                            .offset(x: 4, y: 2)
                    }

                    VStack(alignment: .leading, spacing: 2) {
                        HStack(spacing: 4) {
                            Text(profile.displayName)
                                .font(ArcadeFont.extraBold(12))
                                .foregroundStyle(.white)
                                .lineLimit(1)
                            if profile.hasVIPKing || profile.hasVIPKnight {
                                Text(profile.hasVIPKing ? "KING" : "VIP")
                                    .font(ArcadeFont.extraBold(8))
                                    .foregroundStyle(Color.black)
                                    .padding(.horizontal, 4)
                                    .padding(.vertical, 1)
                                    .background(ArcadePalette.goldBright, in: Capsule())
                            }
                        }

                        // Compact XP Progress Bar
                        ZStack(alignment: .leading) {
                            Capsule()
                                .fill(Color.black.opacity(0.5))
                                .frame(width: 72, height: 5)
                            Capsule()
                                .fill(ArcadePalette.emeraldButton.top)
                                .frame(width: max(8, 72 * profile.levelProgressFraction), height: 5)
                        }
                    }
                }
                .padding(.trailing, 8)
                .padding(.leading, 3)
                .padding(.vertical, 3)
                .background(ArcadePalette.plumDeepest.opacity(0.75), in: Capsule())
                .overlay(Capsule().strokeBorder(ArcadePalette.goldBright.opacity(0.65), lineWidth: 1.4))
            }
            .buttonStyle(ArcadePressStyle())

            Spacer(minLength: 2)

            // Coins & Gems Currency Pills -> Free Preview Shop
            ArcadeCurrencyPill(
                iconAssetName: "arcade_coin_pile",
                valueText: compactNumber(profile.coins),
                accentColor: ArcadePalette.goldBright
            ) {
                coordinator.audio.playUITap()
                coordinator.presentedSheet = .shop
            }

            ArcadeCurrencyPill(
                iconAssetName: "arcade_gem_cluster",
                valueText: compactNumber(profile.gems),
                accentColor: ArcadePalette.skyButton.top
            ) {
                coordinator.audio.playUITap()
                coordinator.presentedSheet = .shop
            }

            LudoStarTopSquareButton(
                systemName: "gearshape.fill",
                accessibilityTitle: "Settings"
            ) {
                coordinator.audio.playUITap()
                coordinator.presentedSheet = .settings(inMatch: false)
            }
        }
        .padding(.horizontal, 10)
        .padding(.top, 6)
        .padding(.bottom, 10)
        .background(
            UnevenRoundedRectangle(
                topLeadingRadius: 0,
                bottomLeadingRadius: 22,
                bottomTrailingRadius: 22,
                topTrailingRadius: 0,
                style: .continuous
            )
            .fill(ArcadePalette.velvetHeaderGradient)
            .overlay(alignment: .bottom) {
                Rectangle()
                    .fill(ArcadePalette.plumHudEdge.opacity(0.72))
                    .frame(height: 1.5)
            }
            .shadow(color: .black.opacity(0.45), radius: 8, x: 0, y: 4)
            .ignoresSafeArea(edges: .top)
        )
    }

    // MARK: - Hero Crown Crest & Floating Side-Rails

    private func heroAndSideRailsSection(profile: OfflinePlayerProfile) -> some View {
        HStack(alignment: .center, spacing: 6) {
            // Left Event Side-Rail
            VStack(spacing: 8) {
                sideEventMedallion(
                    title: "DAILY",
                    icon: "calendar.badge.clock",
                    asset: nil,
                    accent: ArcadePalette.goldBright,
                    badgeDot: profile.canClaimDailyReward()
                ) {
                    coordinator.audio.playUITap()
                    coordinator.presentedSheet = .dailyRewards
                }

                sideEventMedallion(
                    title: "LUCKY",
                    icon: nil,
                    asset: "arcade_lucky_wheel",
                    accent: ArcadePalette.rubyButton.top,
                    badgeDot: true
                ) {
                    coordinator.audio.playUITap()
                    coordinator.presentedSheet = .luckyDice
                }

                sideEventMedallion(
                    title: "PICK",
                    icon: "wand.and.stars",
                    asset: nil,
                    accent: ArcadePalette.amethystButton.top,
                    badgeDot: false
                ) {
                    coordinator.audio.playUITap()
                    coordinator.presentedSheet = .magicPick
                }
            }

            Spacer(minLength: 4)

            // Centerpiece Royal Emblem + League Badge
            VStack(spacing: 3) {
                Image("arcade_royal_crown")
                    .resizable()
                    .scaledToFit()
                    .frame(width: 92, height: 74)
                    .offset(y: floatPulse ? -3 : 3)
                    .shadow(color: ArcadePalette.goldBright.opacity(0.45), radius: 12, x: 0, y: 4)

                Text("LUDO ROYALE")
                    .font(ArcadeFont.display(28))
                    .foregroundStyle(
                        LinearGradient(
                            colors: [ArcadePalette.goldLight, ArcadePalette.goldBright, ArcadePalette.goldRich],
                            startPoint: .top,
                            endPoint: .bottom
                        )
                    )
                    .tracking(1.2)
                    .shadow(color: .black.opacity(0.75), radius: 2, x: 0, y: 3)

                Button {
                    coordinator.audio.playUITap()
                    coordinator.presentedSheet = .trophyRoad
                } label: {
                    HStack(spacing: 5) {
                        Image(systemName: "trophy.fill")
                            .font(.system(size: 10, weight: .black))
                            .foregroundStyle(ArcadePalette.goldBright)
                        Text("\(profile.league.title.uppercased()) • \(profile.trophies)")
                            .font(ArcadeFont.extraBold(10))
                            .foregroundStyle(.white)
                            .monospacedDigit()
                    }
                    .padding(.horizontal, 10)
                    .padding(.vertical, 4)
                    .background(ArcadePalette.plumDeepest.opacity(0.85), in: Capsule())
                    .overlay(Capsule().strokeBorder(ArcadePalette.goldBright.opacity(0.75), lineWidth: 1.2))
                }
                .buttonStyle(ArcadePressStyle())
            }

            Spacer(minLength: 4)

            // Right Event Side-Rail
            VStack(spacing: 8) {
                sideEventMedallion(
                    title: "PASS",
                    icon: "crown.fill",
                    asset: nil,
                    accent: ArcadePalette.goldBright,
                    badgeDot: !profile.hasSeasonPassElite
                ) {
                    coordinator.audio.playUITap()
                    coordinator.presentedSheet = .seasonPass
                }

                sideEventMedallion(
                    title: "GOALS",
                    icon: "rosette",
                    asset: nil,
                    accent: ArcadePalette.emeraldButton.top,
                    badgeDot: false
                ) {
                    coordinator.audio.playUITap()
                    coordinator.presentedSheet = .achievements
                }

                sideEventMedallion(
                    title: "FUSION",
                    icon: "sparkles",
                    asset: nil,
                    accent: ArcadePalette.skyButton.top,
                    badgeDot: profile.fusionShards >= 3
                ) {
                    coordinator.audio.playUITap()
                    coordinator.presentedSheet = .fusion
                }
            }
        }
        .padding(.top, 2)
    }

    private func sideEventMedallion(
        title: String,
        icon: String?,
        asset: String?,
        accent: Color,
        badgeDot: Bool,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            ZStack(alignment: .topTrailing) {
                VStack(spacing: 2) {
                    ZStack {
                        Circle()
                            .fill(
                                LinearGradient(
                                    colors: [ArcadePalette.plumMagenta, ArcadePalette.plumDeepest],
                                    startPoint: .top,
                                    endPoint: .bottom
                                )
                            )
                            .overlay(Circle().strokeBorder(accent, lineWidth: 1.8))
                        if let asset {
                            Image(asset)
                                .resizable()
                                .scaledToFit()
                                .padding(3)
                        } else if let icon {
                            Image(systemName: icon)
                                .font(.system(size: 16, weight: .black))
                                .foregroundStyle(accent)
                        }
                    }
                    .frame(width: 40, height: 40)

                    Text(title)
                        .font(ArcadeFont.extraBold(8))
                        .foregroundStyle(.white)
                        .shadow(color: .black.opacity(0.8), radius: 1, x: 0, y: 1)
                }

                if badgeDot {
                    Circle()
                        .fill(ArcadePalette.rubyButton.top)
                        .frame(width: 10, height: 10)
                        .overlay(Circle().strokeBorder(.white, lineWidth: 1.5))
                        .offset(x: 2, y: -2)
                }
            }
        }
        .buttonStyle(ArcadePressStyle())
    }

    // MARK: - 2x2 Painted Isometric 3D Mode Cards

    private func paintedModeCard(
        title: String,
        subtitle: String,
        assetName: String,
        topColor: Color,
        bottomColor: Color,
        lipColor: Color,
        phaseOffset: Double,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            ZStack {
                RoundedRectangle(cornerRadius: 22, style: .continuous)
                    .fill(lipColor)
                    .offset(y: 5)

                RoundedRectangle(cornerRadius: 22, style: .continuous)
                    .fill(
                        LinearGradient(
                            colors: [topColor, bottomColor],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )
                    .overlay(alignment: .top) {
                        RoundedRectangle(cornerRadius: 19, style: .continuous)
                            .fill(
                                LinearGradient(
                                    colors: [Color.white.opacity(0.36), Color.clear],
                                    startPoint: .top,
                                    endPoint: .bottom
                                )
                            )
                            .frame(height: 54)
                            .padding(4)
                    }
                    .overlay {
                        RoundedRectangle(cornerRadius: 22, style: .continuous)
                            .strokeBorder(ArcadePalette.goldBorderGradient, lineWidth: 2.2)
                    }
                    .arcadeShineSweep(enabled: true, intensity: 0.34, phaseOffset: phaseOffset)

                VStack(spacing: 4) {
                    Image(assetName)
                        .resizable()
                        .scaledToFit()
                        .frame(height: 82)
                        .shadow(color: .black.opacity(0.38), radius: 5, x: 0, y: 4)

                    Text(title)
                        .font(ArcadeFont.display(18))
                        .foregroundStyle(.white)
                        .tracking(0.6)
                        .shadow(color: .black.opacity(0.65), radius: 1.5, x: 0, y: 2)
                        .lineLimit(1)

                    Text(subtitle)
                        .font(ArcadeFont.bold(9.5))
                        .foregroundStyle(ArcadePalette.goldLight)
                        .lineLimit(1)
                }
                .padding(.vertical, 10)
                .padding(.horizontal, 8)
            }
            .frame(height: 146)
            .padding(.bottom, 5)
            .shadow(color: .black.opacity(0.45), radius: 8, x: 0, y: 6)
        }
        .buttonStyle(ArcadePressStyle())
    }

    private func wideFeatureTile(
        title: String,
        subtitle: String,
        assetName: String,
        accent: ArcadePalette.ButtonRamp,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            ZStack {
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .fill(accent.lip)
                    .offset(y: 4)

                HStack(spacing: 8) {
                    Image(assetName)
                        .resizable()
                        .scaledToFit()
                        .frame(width: 46, height: 46)
                        .shadow(color: .black.opacity(0.4), radius: 3, x: 0, y: 2)

                    VStack(alignment: .leading, spacing: 2) {
                        Text(title)
                            .font(ArcadeFont.display(14))
                            .foregroundStyle(.white)
                            .shadow(color: .black.opacity(0.6), radius: 1, x: 0, y: 1.5)
                            .lineLimit(1)
                        Text(subtitle)
                            .font(ArcadeFont.bold(10))
                            .foregroundStyle(ArcadePalette.goldLight)
                            .lineLimit(1)
                    }
                    Spacer(minLength: 2)
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 9)
                .background(
                    RoundedRectangle(cornerRadius: 18, style: .continuous)
                        .fill(LinearGradient(colors: [accent.top, accent.bottom], startPoint: .top, endPoint: .bottom))
                )
                .overlay {
                    RoundedRectangle(cornerRadius: 18, style: .continuous)
                        .strokeBorder(ArcadePalette.goldBright.opacity(0.85), lineWidth: 1.8)
                }
            }
            .padding(.bottom, 4)
        }
        .buttonStyle(ArcadePressStyle())
    }

    private var clubsHeroStrip: some View {
        Button {
            coordinator.audio.playUITap()
            coordinator.presentedSheet = .clubs
        } label: {
            ArcadeVelvetCard(
                topColor: Color(red: 0.48, green: 0.14, blue: 0.60),
                bottomColor: ArcadePalette.plumCard,
                borderWidth: 2.0,
                cornerRadius: 18,
                shineEnabled: true
            ) {
                HStack(spacing: 10) {
                    Image("arcade_mode_clubs")
                        .resizable()
                        .scaledToFit()
                        .frame(width: 56, height: 56)

                    VStack(alignment: .leading, spacing: 2) {
                        HStack(spacing: 6) {
                            Text("ROYAL CLUBS & LUDO TWIST")
                                .font(ArcadeFont.display(15))
                                .foregroundStyle(ArcadePalette.goldLight)
                            Text("LIVE")
                                .font(ArcadeFont.extraBold(8))
                                .foregroundStyle(.white)
                                .padding(.horizontal, 5)
                                .padding(.vertical, 1.5)
                                .background(ArcadePalette.rubyButton.top, in: Capsule())
                        }
                        Text("Club Chat • Gifts • Royal Rivalries • Spectator Dice Voting")
                            .font(ArcadeFont.bold(10))
                            .foregroundStyle(.white.opacity(0.84))
                            .lineLimit(1)
                    }
                    Spacer(minLength: 4)
                    Image(systemName: "chevron.right.circle.fill")
                        .font(.system(size: 20))
                        .foregroundStyle(ArcadePalette.goldBright)
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 8)
            }
        }
        .buttonStyle(ArcadePressStyle())
    }

    // MARK: - 4-Slot Jewel Treasure Chest Dock

    private func chestDockSection(profile: OfflinePlayerProfile) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text("TREASURE CHESTS")
                    .font(ArcadeFont.extraBold(11))
                    .foregroundStyle(ArcadePalette.goldLight)
                    .tracking(1.0)
                Spacer()
                Text("\(profile.chestSlots.count)/4 SLOTS")
                    .font(ArcadeFont.bold(10))
                    .foregroundStyle(.white.opacity(0.72))
            }

            HStack(spacing: 8) {
                ForEach(0..<4, id: \.self) { idx in
                    if idx < profile.chestSlots.count {
                        let slot = profile.chestSlots[idx]
                        chestSlotCard(slot)
                    } else {
                        emptyChestSlotCard
                    }
                }
            }
        }
    }

    private func chestSlotCard(_ slot: ChestSlotItem) -> some View {
        let ready = slot.isReadyToOpen()
        let remaining = slot.remainingSeconds()
        let labelText: String = {
            if ready { return "OPEN!" }
            if slot.unlockStartedAt == nil { return "UNLOCK" }
            if remaining >= 3600 { return "\(remaining / 3600)h \((remaining % 3600) / 60)m" }
            return String(format: "%02d:%02d", remaining / 60, remaining % 60)
        }()

        return Button {
            coordinator.audio.playUITap()
            if slot.unlockStartedAt == nil {
                coordinator.profileStore.startUnlockingChest(id: slot.id)
            }
            coordinator.presentedSheet = .chestOpen(slot)
        } label: {
            VStack(spacing: 3) {
                Image(slot.tier.assetName)
                    .resizable()
                    .scaledToFit()
                    .frame(height: 44)
                    .scaleEffect(ready && floatPulse ? 1.08 : 1.0)

                Text(labelText)
                    .font(ArcadeFont.extraBold(9.5))
                    .foregroundStyle(ready ? Color.black : .white)
                    .padding(.horizontal, 7)
                    .padding(.vertical, 2)
                    .background(
                        ready ? ArcadePalette.emeraldButton.top : ArcadePalette.plumDeepest.opacity(0.8),
                        in: Capsule()
                    )
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 8)
            .background(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .fill(
                        LinearGradient(
                            colors: ready
                                ? [ArcadePalette.goldRich.opacity(0.55), ArcadePalette.plumCard]
                                : [ArcadePalette.plumElevated, ArcadePalette.plumDeepest],
                            startPoint: .top,
                            endPoint: .bottom
                        )
                    )
            )
            .overlay {
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .strokeBorder(ready ? ArcadePalette.goldBright : ArcadePalette.subtleRim, lineWidth: ready ? 2.0 : 1.2)
            }
        }
        .buttonStyle(ArcadePressStyle())
    }

    private var emptyChestSlotCard: some View {
        VStack(spacing: 4) {
            Image(systemName: "lock.fill")
                .font(.system(size: 16, weight: .bold))
                .foregroundStyle(.white.opacity(0.24))
            Text("EMPTY")
                .font(ArcadeFont.bold(8.5))
                .foregroundStyle(.white.opacity(0.32))
        }
        .frame(maxWidth: .infinity)
        .frame(height: 76)
        .background(ArcadePalette.plumDeepest.opacity(0.55), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .strokeBorder(Color.white.opacity(0.14), style: StrokeStyle(lineWidth: 1.2, dash: [4, 4]))
        )
    }

    // MARK: - Resume & Crash Banners

    private func resumeSavedMatchBanner(_ saved: MatchState) -> some View {
        Button {
            coordinator.audio.playUITap()
            coordinator.resumeSavedMatch()
        } label: {
            HStack(spacing: 10) {
                Image(systemName: "play.circle.fill")
                    .font(.system(size: 24))
                    .foregroundStyle(ArcadePalette.emeraldButton.top)
                VStack(alignment: .leading, spacing: 1) {
                    Text("RESUME \(saved.config.variant.title.uppercased()) MATCH")
                        .font(ArcadeFont.extraBold(12))
                        .foregroundStyle(.white)
                    Text("Turn \(saved.turnNumber) • \(saved.activeSeat.defaultName)'s Turn")
                        .font(ArcadeFont.bold(10))
                        .foregroundStyle(ArcadePalette.goldLight)
                }
                Spacer()
                Text("RESUME")
                    .font(ArcadeFont.display(13))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 6)
                    .background(ArcadePalette.emeraldButton.top, in: Capsule())
            }
            .padding(10)
            .background(ArcadePalette.plumCard, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(ArcadePalette.emeraldButton.top, lineWidth: 1.8))
        }
        .buttonStyle(ArcadePressStyle())
    }

    private var crashAlertBanner: some View {
        Button {
            coordinator.audio.playUITap()
            coordinator.presentedSheet = .logs
        } label: {
            HStack(spacing: 8) {
                Image(systemName: "exclamationmark.triangle.fill")
                    .foregroundStyle(ArcadePalette.goldBright)
                Text("Diagnostic Event Recorded — Tap to Inspect")
                    .font(ArcadeFont.bold(11))
                    .foregroundStyle(.white)
                Spacer()
            }
            .padding(9)
            .background(ArcadePalette.rubyButton.bottom.opacity(0.85), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        }
        .buttonStyle(.plain)
    }

    // MARK: - Bottom Curved Plum-Velvet Navigation Bar

    private var bottomArcadeNavBar: some View {
        HStack(spacing: 0) {
            navTabItem(title: "CLUBS", icon: "shield.lefthalf.filled", active: false) {
                coordinator.audio.playUITap()
                coordinator.presentedSheet = .clubs
            }
            navTabItem(title: "VAULT", icon: "crown.fill", active: false) {
                coordinator.audio.playUITap()
                coordinator.presentedSheet = .vault
            }
            navTabItem(title: "HOME", icon: "house.fill", active: true) {
                coordinator.audio.playUITap()
            }
            navTabItem(title: "ONLINE", icon: "globe", active: false) {
                coordinator.audio.playUITap()
                coordinator.presentedSheet = .onlineHub
            }
            navTabItem(title: "SHOP", icon: "bag.fill", active: false, badge: "FREE") {
                coordinator.audio.playUITap()
                coordinator.presentedSheet = .shop
            }
        }
        .padding(.horizontal, 8)
        .padding(.top, 8)
        .padding(.bottom, 6)
        .background(
            UnevenRoundedRectangle(
                topLeadingRadius: 24,
                bottomLeadingRadius: 0,
                bottomTrailingRadius: 0,
                topTrailingRadius: 24,
                style: .continuous
            )
            .fill(ArcadePalette.velvetHeaderGradient)
            .overlay(alignment: .top) {
                Rectangle()
                    .fill(ArcadePalette.goldBright.opacity(0.62))
                    .frame(height: 1.8)
            }
            .shadow(color: .black.opacity(0.55), radius: 10, x: 0, y: -4)
            .ignoresSafeArea(edges: .bottom)
        )
    }

    private func navTabItem(
        title: String,
        icon: String,
        active: Bool,
        badge: String? = nil,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            ZStack(alignment: .topTrailing) {
                VStack(spacing: 3) {
                    ZStack {
                        if active {
                            Circle()
                                .fill(ArcadePalette.goldBorderGradient)
                                .frame(width: 40, height: 40)
                                .shadow(color: ArcadePalette.goldBright.opacity(0.55), radius: 6, x: 0, y: 2)
                        }
                        Image(systemName: icon)
                            .font(.system(size: active ? 18 : 17, weight: .black))
                            .foregroundStyle(active ? Color.black : ArcadePalette.goldLight.opacity(0.82))
                    }
                    .frame(height: 36)

                    Text(title)
                        .font(ArcadeFont.extraBold(9))
                        .foregroundStyle(active ? ArcadePalette.goldBright : .white.opacity(0.75))
                }
                .frame(maxWidth: .infinity)

                if let badge {
                    Text(badge)
                        .font(ArcadeFont.extraBold(7.5))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 4)
                        .padding(.vertical, 1)
                        .background(ArcadePalette.emeraldButton.top, in: Capsule())
                        .offset(x: -6, y: -2)
                }
            }
        }
        .buttonStyle(ArcadePressStyle())
    }

    private func compactNumber(_ value: Int) -> String {
        if value >= 1_000_000 { return String(format: "%.1fM", Double(value) / 1_000_000) }
        if value >= 10_000 { return String(format: "%.1fK", Double(value) / 1_000) }
        return NumberFormatter.localizedString(from: NSNumber(value: value), number: .decimal)
    }
}
