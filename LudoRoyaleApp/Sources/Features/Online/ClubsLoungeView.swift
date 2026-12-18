import SwiftUI
import LudoCore
import LudoOnlineKit

/// Brand-new Royal Clubs & Ludo Twist Lounge (`06_clubs_and_other_modes`):
/// - Club Chat & Gift Celebrations
/// - Royal Rivalries Dragon Boss mini-event (Flame Ball strikes!)
/// - Live **Ludo Twist** Spectator Dice-Gift Voting ("Send 4", "Send 5", "Send 6") + Launch Club Twist Table.
struct ClubsLoungeView: View {
    @Environment(\.dismiss) private var dismiss

    let coordinator: AppCoordinator

    @State private var chatInput: String = ""
    @State private var dragonHP: Int = 720
    private let dragonMaxHP: Int = 1000
    @State private var twistVotes: [Int: Int] = [4: 5, 5: 8, 6: 14]
    @State private var messages: [OnlineClubMessage] = [
        OnlineClubMessage(id: "m1", senderName: "RoyalLeader", text: "Welcome to Imperial Crown Club! Let's raid the Dragon Boss!"),
        OnlineClubMessage(id: "m2", senderName: "CrownQueen", text: "Sent a Golden Rose Gift to the Club!", giftKind: "Golden Rose 🌹"),
        OnlineClubMessage(id: "m3", senderName: "BlitzMaster", text: "Vote 6 in Ludo Twist to boost our live table!")
    ]

    var body: some View {
        ArcadeModalShell(
            title: "ROYAL CLUBS & TWIST",
            subtitle: "IMPERIAL CROWN [ROY] • 28 MEMBERS ONLINE",
            ribbonColors: [ArcadePalette.amethystButton.top, ArcadePalette.plumMagenta],
            onClose: {
                coordinator.audio.playUITap()
                dismiss()
            }
        ) {
            ScrollView(showsIndicators: false) {
                VStack(spacing: 14) {
                    // 1. Ludo Twist Live Spectator Dice Voting ("Send 4 / 5 / 6")
                    ArcadeVelvetCard(topColor: ArcadePalette.plumMagenta, bottomColor: ArcadePalette.plumCard, borderWidth: 2.2, cornerRadius: 20, shineEnabled: true) {
                        VStack(spacing: 10) {
                            HStack {
                                Image("arcade_mode_clubs").resizable().scaledToFit().frame(width: 52, height: 52)
                                VStack(alignment: .leading, spacing: 2) {
                                    Text("LUDO TWIST SPECTATOR VOTE")
                                        .font(ArcadeFont.display(16))
                                        .foregroundStyle(ArcadePalette.goldLight)
                                    Text("Send a Dice Gift to boost the next roll at the Club table!")
                                        .font(ArcadeFont.bold(10))
                                        .foregroundStyle(.white.opacity(0.84))
                                }
                                Spacer()
                            }

                            HStack(spacing: 8) {
                                ForEach([4, 5, 6], id: \.self) { face in
                                    ArcadeButton3D(
                                        title: "SEND \(face)",
                                        subtitle: "\(twistVotes[face] ?? 0) votes",
                                        ramp: face == 6 ? ArcadePalette.goldButton : ArcadePalette.skyButton,
                                        height: 46,
                                        cornerRadius: 14,
                                        fontSize: 14
                                    ) {
                                        twistVotes[face, default: 0] += 1
                                        coordinator.audio.playCoinCollect()
                                        messages.append(
                                            OnlineClubMessage(
                                                id: UUID().uuidString,
                                                senderName: coordinator.profileStore.profile.displayName,
                                                text: "Voted SEND \(face) in Ludo Twist!",
                                                giftKind: "Twist Die \(face)"
                                            )
                                        )
                                    }
                                }
                            }

                            ArcadeButton3D(
                                title: "LAUNCH CLUB LUDO TWIST TABLE",
                                ramp: ArcadePalette.emeraldButton,
                                height: 46,
                                fontSize: 15
                            ) {
                                coordinator.audio.playUITap()
                                let cfg = MatchConfig.standard(
                                    playMode: .vsBots,
                                    variant: .arrow,
                                    playerCount: 4,
                                    betTier: .gold,
                                    customNames: [.red: coordinator.profileStore.profile.displayName]
                                )
                                coordinator.startNewMatch(config: cfg)
                            }
                        }
                        .padding(14)
                    }

                    // 2. Royal Rivalries Dragon Boss Mini-Event
                    ArcadeVelvetCard(topColor: Color(red: 0.62, green: 0.14, blue: 0.18), bottomColor: ArcadePalette.plumDeepest, borderWidth: 2.0, cornerRadius: 20) {
                        VStack(spacing: 8) {
                            HStack {
                                Image(systemName: "flame.fill")
                                    .font(.system(size: 20, weight: .black))
                                    .foregroundStyle(ArcadePalette.goldBright)
                                Text("ROYAL RIVALRIES • DRAGON RAID")
                                    .font(ArcadeFont.display(15))
                                    .foregroundStyle(ArcadePalette.goldLight)
                                Spacer()
                                Text("\(dragonHP)/\(dragonMaxHP) HP")
                                    .font(ArcadeFont.extraBold(10))
                                    .foregroundStyle(.white)
                                    .monospacedDigit()
                            }

                            GeometryReader { geo in
                                ZStack(alignment: .leading) {
                                    Capsule().fill(Color.black.opacity(0.5))
                                    Capsule()
                                        .fill(LinearGradient(colors: [ArcadePalette.rubyButton.top, ArcadePalette.goldBright], startPoint: .leading, endPoint: .trailing))
                                        .frame(width: max(8, geo.size.width * CGFloat(dragonHP) / CGFloat(dragonMaxHP)))
                                }
                            }
                            .frame(height: 12)

                            ArcadeButton3D(
                                title: "FIRE FLAME BALL (-50 HP)",
                                ramp: ArcadePalette.rubyButton,
                                height: 42,
                                fontSize: 14
                            ) {
                                coordinator.audio.playFirework()
                                dragonHP = max(0, dragonHP - 50)
                                if dragonHP == 0 {
                                    dragonHP = dragonMaxHP
                                    coordinator.profileStore.applyMiniGameReward(coins: 15_000, gems: 50, shards: 2, isLuckySpin: false)
                                    messages.append(OnlineClubMessage(id: UUID().uuidString, senderName: "CLUB BOSS", text: "Dragon Defeated! +15,000 Coins & +50 Gems!"))
                                }
                            }
                        }
                        .padding(14)
                    }

                    // 3. Live Club Chat & Gifts
                    ArcadeVelvetCard(borderWidth: 1.6, cornerRadius: 20) {
                        VStack(alignment: .leading, spacing: 8) {
                            Text("CLUB LOUNGE CHAT")
                                .font(ArcadeFont.extraBold(11))
                                .foregroundStyle(ArcadePalette.goldLight)

                            ForEach(messages.suffix(6)) { msg in
                                VStack(alignment: .leading, spacing: 2) {
                                    HStack {
                                        Text(msg.senderName)
                                            .font(ArcadeFont.extraBold(10.5))
                                            .foregroundStyle(ArcadePalette.goldBright)
                                        if let gift = msg.giftKind {
                                            Text(gift)
                                                .font(ArcadeFont.extraBold(9))
                                                .foregroundStyle(.white)
                                                .padding(.horizontal, 6)
                                                .padding(.vertical, 1)
                                                .background(ArcadePalette.rubyButton.top, in: Capsule())
                                        }
                                    }
                                    Text(msg.text)
                                        .font(ArcadeFont.bold(11.5))
                                        .foregroundStyle(.white.opacity(0.92))
                                }
                                .padding(8)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .background(ArcadePalette.plumDeepest.opacity(0.7), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                            }

                            HStack(spacing: 8) {
                                TextField("Say hi to your club...", text: $chatInput)
                                    .font(ArcadeFont.bold(12))
                                    .foregroundStyle(.white)
                                    .padding(10)
                                    .background(ArcadePalette.plumDeepest, in: RoundedRectangle(cornerRadius: 12, style: .continuous))

                                ArcadeButton3D(title: "SEND", ramp: ArcadePalette.skyButton, height: 38, cornerRadius: 10, shineEnabled: false, fontSize: 12) {
                                    let trimmed = chatInput.trimmingCharacters(in: .whitespacesAndNewlines)
                                    guard !trimmed.isEmpty else { return }
                                    messages.append(OnlineClubMessage(id: UUID().uuidString, senderName: coordinator.profileStore.profile.displayName, text: trimmed))
                                    chatInput = ""
                                    coordinator.audio.playEmotePop()
                                }
                                .frame(width: 72)
                            }
                        }
                        .padding(14)
                    }
                }
                .padding(.horizontal, 16)
                .padding(.bottom, 26)
            }
        }
    }
}
