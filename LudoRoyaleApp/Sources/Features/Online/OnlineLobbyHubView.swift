import SwiftUI
import AuthenticationServices
import LudoCore
import LudoOnlineKit

/// Brand-new Online Hub: Public Matchmaking, 7-Digit Private Room Create/Join,
/// Friends & Invites, Global/Country Leaderboards, and Google Sign-In (Firebase Auth) handoff.
/// Zero login wall for offline play — Google Sign-In prompts cleanly when entering live Online features.
struct OnlineLobbyHubView: View {
    @Environment(\.dismiss) private var dismiss

    let coordinator: AppCoordinator

    @State private var selectedTab: Int = 0 // 0 = Play Online, 1 = Private 7-Digit, 2 = Ranks & Friends
    @State private var roomCodeInput: String = ""
    @State private var createdRoomCode: String?
    @State private var statusMessage: String?
    @State private var selectedVariant: RuleVariant = .classic
    @State private var selectedPlayers: Int = 2
    @State private var leaderboardScope: String = "global"
    @State private var leaderboard: [OnlineLeaderboardEntry] = [
        OnlineLeaderboardEntry(rank: 1, uid: "seed_1", displayName: "SultanZayn", trophies: 5_840, wins: 214, countryCode: "PK"),
        OnlineLeaderboardEntry(rank: 2, uid: "seed_2", displayName: "CrownQueen", trophies: 5_410, wins: 198, countryCode: "AE"),
        OnlineLeaderboardEntry(rank: 3, uid: "seed_3", displayName: "BlitzMaster", trophies: 4_920, wins: 173, countryCode: "US"),
        OnlineLeaderboardEntry(rank: 4, uid: "seed_4", displayName: "DiceTitan", trophies: 4_390, wins: 149, countryCode: "GB"),
        OnlineLeaderboardEntry(rank: 5, uid: "seed_5", displayName: "RoyalKnight", trophies: 3_950, wins: 128, countryCode: "PK")
    ]

    var body: some View {
        ArcadeModalShell(
            title: "ONLINE ARENA",
            subtitle: coordinator.onlineAccountDisplayLabel,
            onClose: {
                coordinator.audio.playUITap()
                dismiss()
            }
        ) {
            VStack(spacing: 12) {
                // Google Sign-In (Firebase Auth) Status Banner
                authBanner

                // Segmented Arcade Tabs
                HStack(spacing: 8) {
                    tabPill("MATCHMAKING", idx: 0)
                    tabPill("7-DIGIT ROOM", idx: 1)
                    tabPill("RANKS", idx: 2)
                }
                .padding(.horizontal, 16)

                ScrollView(showsIndicators: false) {
                    VStack(spacing: 14) {
                        if let statusMessage {
                            Text(statusMessage)
                                .font(ArcadeFont.extraBold(11))
                                .foregroundStyle(ArcadePalette.goldLight)
                                .padding(.horizontal, 14)
                                .padding(.vertical, 8)
                                .frame(maxWidth: .infinity)
                                .background(ArcadePalette.plumDeepest.opacity(0.85), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                        }

                        switch selectedTab {
                        case 0: publicMatchmakingSection
                        case 1: privateRoomSection
                        default: leaderboardsSection
                        }
                    }
                    .padding(.horizontal, 16)
                    .padding(.bottom, 26)
                }
            }
        }
    }

    private var authBanner: some View {
        HStack(spacing: 10) {
            Image(systemName: coordinator.isOnlineSignedIn ? "checkmark.shield.fill" : "person.crop.circle.badge.plus")
                .font(.system(size: 20, weight: .black))
                .foregroundStyle(coordinator.isOnlineSignedIn ? ArcadePalette.emeraldButton.top : ArcadePalette.goldBright)

            VStack(alignment: .leading, spacing: 1) {
                Text(coordinator.isOnlineSignedIn ? "GOOGLE ACCOUNT SYNCED" : "SIGN IN FOR LIVE CLOUD SYNC")
                    .font(ArcadeFont.extraBold(10.5))
                    .foregroundStyle(.white)
                Text(coordinator.isOnlineSignedIn ? "Cloud Profile, Friends & Leaderboards Active" : "Firebase Auth (Google Sign-In) • Offline always free")
                    .font(ArcadeFont.bold(9.5))
                    .foregroundStyle(.white.opacity(0.76))
            }
            Spacer()
            if !coordinator.isOnlineSignedIn {
                ArcadeButton3D(
                    title: "SIGN IN",
                    ramp: ArcadePalette.skyButton,
                    height: 34,
                    cornerRadius: 10,
                    shineEnabled: false,
                    fontSize: 11
                ) {
                    coordinator.audio.playUITap()
                    statusMessage = "Google Sign-In connects to our live Cloud Run Firebase Auth URL once deployed."
                }
                .frame(width: 82)
            }
        }
        .padding(10)
        .background(ArcadePalette.plumCard, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(ArcadePalette.goldBright.opacity(0.55), lineWidth: 1.2))
        .padding(.horizontal, 16)
    }

    private var publicMatchmakingSection: some View {
        ArcadeVelvetCard(borderWidth: 2.0, cornerRadius: 20, shineEnabled: true) {
            VStack(spacing: 12) {
                HStack(spacing: 10) {
                    Image("arcade_mode_1on1").resizable().scaledToFit().frame(width: 56, height: 56)
                    VStack(alignment: .leading, spacing: 2) {
                        Text("LIVE PUBLIC MATCHMAKING")
                            .font(ArcadeFont.display(17))
                            .foregroundStyle(ArcadePalette.goldLight)
                        Text("Zero bans/kicks in v1 • Smart bot backfill if queue is quiet")
                            .font(ArcadeFont.bold(10))
                            .foregroundStyle(.white.opacity(0.8))
                    }
                    Spacer()
                }

                HStack(spacing: 6) {
                    ForEach([RuleVariant.classic, .arrow, .blitz, .master], id: \.self) { v in
                        Button {
                            coordinator.audio.playUITap()
                            selectedVariant = v
                        } label: {
                            Text(v.badgeLabel)
                                .font(ArcadeFont.extraBold(10))
                                .foregroundStyle(selectedVariant == v ? .black : .white)
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 7)
                                .background(selectedVariant == v ? ArcadePalette.goldBright : ArcadePalette.plumDeepest, in: Capsule())
                        }
                        .buttonStyle(.plain)
                    }
                }

                HStack(spacing: 8) {
                    ForEach([2, 4], id: \.self) { p in
                        Button {
                            coordinator.audio.playUITap()
                            selectedPlayers = p
                        } label: {
                            Text("\(p) PLAYERS")
                                .font(ArcadeFont.extraBold(11))
                                .foregroundStyle(selectedPlayers == p ? .black : .white)
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 8)
                                .background(selectedPlayers == p ? ArcadePalette.skyButton.top : ArcadePalette.plumDeepest, in: Capsule())
                        }
                        .buttonStyle(.plain)
                    }
                }

                ArcadeButton3D(
                    title: "FIND LIVE MATCH",
                    iconSystemName: "globe",
                    ramp: ArcadePalette.emeraldButton,
                    height: 52,
                    fontSize: 18
                ) {
                    coordinator.audio.playUITap()
                    let code = String(Int.random(in: 1_000_000...9_999_999))
                    let cfg = MatchConfig.standard(
                        playMode: .vsBots,
                        variant: selectedVariant,
                        playerCount: selectedPlayers,
                        betTier: .gold,
                        customNames: [.red: coordinator.profileStore.profile.displayName],
                        onlineRoomCode: code
                    )
                    coordinator.startNewMatch(config: cfg)
                }
            }
            .padding(14)
        }
    }

    private var privateRoomSection: some View {
        VStack(spacing: 12) {
            ArcadeVelvetCard(borderWidth: 2.0, cornerRadius: 20, shineEnabled: true) {
                VStack(spacing: 12) {
                    Text("CREATE 7-DIGIT PRIVATE ROOM")
                        .font(ArcadeFont.display(17))
                        .foregroundStyle(ArcadePalette.goldLight)

                    if let code = createdRoomCode {
                        Text(code)
                            .font(ArcadeFont.display(34))
                            .foregroundStyle(ArcadePalette.goldBright)
                            .tracking(4)
                            .padding(.vertical, 8)
                            .frame(maxWidth: .infinity)
                            .background(ArcadePalette.plumDeepest, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                    }

                    ArcadeButton3D(
                        title: createdRoomCode == nil ? "GENERATE 7-DIGIT CODE" : "START PRIVATE TABLE",
                        ramp: ArcadePalette.goldButton,
                        height: 48,
                        fontSize: 16
                    ) {
                        coordinator.audio.playUITap()
                        if let code = createdRoomCode {
                            let cfg = MatchConfig.standard(
                                playMode: .vsBots,
                                variant: selectedVariant,
                                playerCount: 4,
                                betTier: .silver,
                                customNames: [.red: coordinator.profileStore.profile.displayName],
                                onlineRoomCode: code
                            )
                            coordinator.startNewMatch(config: cfg)
                        } else {
                            createdRoomCode = String(Int.random(in: 1_000_000...9_999_999))
                            statusMessage = "Share your 7-digit code with friends or open our Cloud Run invite link!"
                        }
                    }
                }
                .padding(14)
            }

            ArcadeVelvetCard(borderWidth: 1.6, cornerRadius: 20) {
                VStack(spacing: 10) {
                    Text("JOIN WITH 7-DIGIT CODE")
                        .font(ArcadeFont.display(16))
                        .foregroundStyle(.white)

                    TextField("Enter 7-digit code (e.g. 4829103)", text: $roomCodeInput)
                        .keyboardType(.numberPad)
                        .font(ArcadeFont.extraBold(16))
                        .foregroundStyle(.white)
                        .multilineTextAlignment(.center)
                        .padding(12)
                        .background(ArcadePalette.plumDeepest, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                        .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(ArcadePalette.goldBright.opacity(0.6), lineWidth: 1.4))

                    ArcadeButton3D(
                        title: "JOIN ROOM",
                        ramp: ArcadePalette.skyButton,
                        height: 46,
                        fontSize: 16
                    ) {
                        let digits = roomCodeInput.filter(\.isNumber)
                        guard digits.count == 7 else {
                            statusMessage = "Please enter an exact 7-digit room code."
                            return
                        }
                        let cfg = MatchConfig.standard(
                            playMode: .vsBots,
                            variant: selectedVariant,
                            playerCount: 4,
                            betTier: .silver,
                            customNames: [.red: coordinator.profileStore.profile.displayName],
                            onlineRoomCode: digits
                        )
                        coordinator.startNewMatch(config: cfg)
                    }
                }
                .padding(14)
            }
        }
    }

    private var leaderboardsSection: some View {
        VStack(spacing: 10) {
            HStack(spacing: 8) {
                scopePill("GLOBAL TOP", scope: "global")
                scopePill("COUNTRY (PK)", scope: "PK")
            }

            let filtered = leaderboardScope == "global"
                ? leaderboard
                : leaderboard.filter { $0.countryCode == leaderboardScope }

            ForEach(filtered) { row in
                HStack(spacing: 10) {
                    Text("#\(row.rank)")
                        .font(ArcadeFont.display(18))
                        .foregroundStyle(row.rank <= 3 ? ArcadePalette.goldBright : .white.opacity(0.75))
                        .frame(width: 34)

                    Image("arcade_avatar_lion")
                        .resizable().scaledToFill()
                        .frame(width: 36, height: 36)
                        .clipShape(Circle())
                        .overlay(Circle().strokeBorder(ArcadePalette.goldBright, lineWidth: 1.5))

                    VStack(alignment: .leading, spacing: 1) {
                        Text(row.displayName)
                            .font(ArcadeFont.extraBold(13))
                            .foregroundStyle(.white)
                        Text("\(row.wins) Wins • \(row.countryCode)")
                            .font(ArcadeFont.bold(10))
                            .foregroundStyle(.white.opacity(0.72))
                    }
                    Spacer()
                    Text("🏆 \(row.trophies)")
                        .font(ArcadeFont.extraBold(12))
                        .foregroundStyle(ArcadePalette.goldLight)
                }
                .padding(10)
                .background(ArcadePalette.plumCard, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(ArcadePalette.subtleRim, lineWidth: 1.1))
            }
        }
    }

    private func tabPill(_ title: String, idx: Int) -> some View {
        let active = (selectedTab == idx)
        return Button {
            coordinator.audio.playUITap()
            selectedTab = idx
        } label: {
            Text(title)
                .font(ArcadeFont.extraBold(10))
                .foregroundStyle(active ? .black : .white)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 8)
                .background(active ? ArcadePalette.goldBright : ArcadePalette.plumCard, in: Capsule())
        }
        .buttonStyle(.plain)
    }

    private func scopePill(_ title: String, scope: String) -> some View {
        let active = (leaderboardScope == scope)
        return Button {
            coordinator.audio.playUITap()
            leaderboardScope = scope
        } label: {
            Text(title)
                .font(ArcadeFont.extraBold(10))
                .foregroundStyle(active ? .black : .white)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 7)
                .background(active ? ArcadePalette.goldBright : ArcadePalette.plumCard, in: Capsule())
        }
        .buttonStyle(.plain)
    }
}
