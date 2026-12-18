import Foundation

/// Pluggable in-match Voice Chat transport interface.
/// v1 ships `StubVoiceTransport` (full mic/speaker HUD + speaking indicators with zero microphone permission prompts);
/// v2 drops in Agora or LiveKit RTC with zero UI changes.
public protocol VoiceTransportProtocol: Sendable {
    var isConnected: Bool { get async }
    func joinChannel(roomId: String, uid: String) async throws
    func leaveChannel() async
    func setMicMuted(_ muted: Bool) async
    func setSpeakerMuted(_ muted: Bool) async
}

public actor StubVoiceTransport: VoiceTransportProtocol {
    private var connectedRoomId: String?
    private var micMuted: Bool = true
    private var speakerMuted: Bool = false

    public init() {}

    public var isConnected: Bool { connectedRoomId != nil }

    public func joinChannel(roomId: String, uid: String) async throws {
        connectedRoomId = roomId
    }

    public func leaveChannel() async {
        connectedRoomId = nil
    }

    public func setMicMuted(_ muted: Bool) async {
        micMuted = muted
    }

    public func setSpeakerMuted(_ muted: Bool) async {
        speakerMuted = muted
    }
}

/// Real-time match & social wire models matching our Cloud Run Node.js 22 WebSocket + REST server.
public struct OnlineUserProfile: Codable, Sendable, Equatable, Identifiable {
    public let uid: String
    public var displayName: String
    public var photoURL: String?
    public var coins: Int
    public var gems: Int
    public var trophies: Int
    public var countryCode: String

    public var id: String { uid }

    public init(
        uid: String,
        displayName: String,
        photoURL: String? = nil,
        coins: Int = 25_000,
        gems: Int = 250,
        trophies: Int = 120,
        countryCode: String = "PK"
    ) {
        self.uid = uid
        self.displayName = displayName
        self.photoURL = photoURL
        self.coins = coins
        self.gems = gems
        self.trophies = trophies
        self.countryCode = countryCode
    }
}

public struct OnlineRoomInfo: Codable, Sendable, Equatable, Identifiable {
    public let roomId: String
    public let roomCode: String
    public let variant: String
    public let playerCount: Int
    public let stakeTier: String
    public let status: String
    public let memberNames: [String]

    public var id: String { roomId }
}

public struct OnlineLeaderboardEntry: Codable, Sendable, Equatable, Identifiable {
    public let rank: Int
    public let uid: String
    public let displayName: String
    public let trophies: Int
    public let wins: Int
    public let countryCode: String

    public var id: String { uid }

    public init(rank: Int, uid: String, displayName: String, trophies: Int, wins: Int, countryCode: String) {
        self.rank = rank
        self.uid = uid
        self.displayName = displayName
        self.trophies = trophies
        self.wins = wins
        self.countryCode = countryCode
    }
}

public struct OnlineClubSummary: Codable, Sendable, Equatable, Identifiable {
    public let id: String
    public let name: String
    public let tag: String
    public let memberCount: Int
    public let dragonBossHP: Int
    public let dragonBossMaxHP: Int
    public let activeTwistVotes: [String: Int]

    public init(
        id: String,
        name: String,
        tag: String,
        memberCount: Int,
        dragonBossHP: Int,
        dragonBossMaxHP: Int,
        activeTwistVotes: [String: Int]
    ) {
        self.id = id
        self.name = name
        self.tag = tag
        self.memberCount = memberCount
        self.dragonBossHP = dragonBossHP
        self.dragonBossMaxHP = dragonBossMaxHP
        self.activeTwistVotes = activeTwistVotes
    }
}

public struct OnlineClubMessage: Codable, Sendable, Equatable, Identifiable {
    public let id: String
    public let senderName: String
    public let text: String
    public let giftKind: String?
    public let createdAtISO: String

    public init(id: String, senderName: String, text: String, giftKind: String? = nil, createdAtISO: String = "") {
        self.id = id
        self.senderName = senderName
        self.text = text
        self.giftKind = giftKind
        self.createdAtISO = createdAtISO
    }
}

public enum OnlineWireEvent: Sendable, Equatable {
    case connected
    case disconnected(String?)
    case roomJoined(OnlineRoomInfo)
    case rollBroadcast(seatIndex: Int, face: Int)
    case moveBroadcast(seatIndex: Int, pawnId: Int, roll: Int)
    case twistVoteTriggered(targetFace: Int, voterName: String)
    case clubMessageReceived(OnlineClubMessage)
}

public protocol OnlineMatchTransportProtocol: Sendable {
    func connect(serverBaseURL: URL, idToken: String) async throws
    func disconnect() async
    func createPrivateRoom(variant: String, playerCount: Int, stakeTier: String) async throws -> OnlineRoomInfo
    func joinPrivateRoom(code: String) async throws -> OnlineRoomInfo
    func sendRoll(roomId: String, preferredFace: Int?) async throws
    func sendTwistVote(clubId: String, face: Int) async throws
}
