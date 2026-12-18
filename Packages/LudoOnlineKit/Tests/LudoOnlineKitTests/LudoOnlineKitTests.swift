import XCTest
@testable import LudoOnlineKit

final class LudoOnlineKitTests: XCTestCase {
    func testStubVoiceTransportLifecycle() async throws {
        let voice = StubVoiceTransport()
        let before = await voice.isConnected
        XCTAssertFalse(before)
        try await voice.joinChannel(roomId: "room_1234567", uid: "user_1")
        let during = await voice.isConnected
        XCTAssertTrue(during)
        await voice.setMicMuted(false)
        await voice.setSpeakerMuted(true)
        await voice.leaveChannel()
        let after = await voice.isConnected
        XCTAssertFalse(after)
    }

    func testOnlineModelsCodableRoundTrip() throws {
        let club = OnlineClubSummary(
            id: "club_royal",
            name: "Imperial Crown Club",
            tag: "ROY",
            memberCount: 28,
            dragonBossHP: 720,
            dragonBossMaxHP: 1000,
            activeTwistVotes: ["6": 9, "5": 3]
        )
        let data = try JSONEncoder().encode(club)
        let decoded = try JSONDecoder().decode(OnlineClubSummary.self, from: data)
        XCTAssertEqual(decoded, club)
    }
}
