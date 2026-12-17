import Foundation
import Observation
import LudoCore

/// Atomic JSON + UserDefaults offline player profile store (Display Name, 8 Royal Avatar emblems, XP/Level, Coins, Gems, & Lifetime Stats).
@MainActor
@Observable
final class OfflineProfileStore {
    private static let backupDefaultsKey = "ludo.offlinePlayerProfile.v1"

    private(set) var profile: OfflinePlayerProfile
    private let fileURL: URL

    init() {
        let docs = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first
            ?? FileManager.default.temporaryDirectory
        self.fileURL = docs.appendingPathComponent("ludo_royale_offline_profile.json")

        if FileManager.default.fileExists(atPath: fileURL.path) {
            self.profile = MatchPersistence.loadOfflineProfile(from: fileURL)
        } else if let backupData = UserDefaults.standard.data(forKey: Self.backupDefaultsKey),
                  let decoded = try? MatchPersistence.decodeOfflineProfile(from: backupData) {
            self.profile = decoded
            try? MatchPersistence.saveOfflineProfile(decoded, to: fileURL)
        } else {
            self.profile = OfflinePlayerProfile()
        }
    }

    func updateDisplayName(_ rawName: String) {
        let trimmed = rawName.trimmingCharacters(in: .whitespacesAndNewlines)
        profile.displayName = trimmed.isEmpty ? "Player 1" : String(trimmed.prefix(18))
        persist()
    }

    func selectAvatar(_ avatar: RoyalAvatarEmblem) {
        profile.avatar = avatar
        persist()
    }

    @discardableResult
    func recordMatchFinished(state: MatchState) -> MatchRewardBreakdown {
        let primaryHumanSeat = state.config.seats.first(where: { $0.controller == .human })?.seat
            ?? state.config.activeSeats.first
            ?? .red
        let breakdown = profile.recordCompletedMatch(state: state, profileSeat: primaryHumanSeat)
        persist()
        return breakdown
    }

    private func persist() {
        try? MatchPersistence.saveOfflineProfile(profile, to: fileURL)
        if let data = try? MatchPersistence.encodeOfflineProfile(profile) {
            UserDefaults.standard.set(data, forKey: Self.backupDefaultsKey)
        }
    }
}
