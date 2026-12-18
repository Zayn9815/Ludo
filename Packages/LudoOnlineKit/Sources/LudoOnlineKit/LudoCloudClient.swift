import Foundation

/// Zero-dependency pure Swift 6 HTTPS + WebSocket client connecting `LudoRoyaleApp` to our
/// live Google Cloud Run Node.js 22 backend (verified with Firebase Auth Google Sign-In ID tokens).
public actor LudoCloudClient: OnlineMatchTransportProtocol {
    public static let defaultServerURLKey = "ludo.online.serverBaseURL"
    public static let storedTokenKey = "ludo.online.firebaseIdToken"
    public static let storedUidKey = "ludo.online.uid"
    public static let storedDisplayNameKey = "ludo.online.displayName"

    private var baseURL: URL
    private var idToken: String?
    private let session: URLSession
    private var webSocketTask: URLSessionWebSocketTask?
    private var isSocketConnected: Bool = false

    public init(baseURL: URL) {
        self.baseURL = baseURL
        let config = URLSessionConfiguration.default
        config.timeoutIntervalForRequest = 15
        self.session = URLSession(configuration: config)
    }

    public func updateEndpoint(baseURL: URL, idToken: String?) {
        self.baseURL = baseURL
        self.idToken = idToken
    }

    public func connect(serverBaseURL: URL, idToken: String) async throws {
        self.baseURL = serverBaseURL
        self.idToken = idToken

        var comps = URLComponents(url: serverBaseURL, resolvingAgainstBaseURL: false)
        comps?.scheme = (serverBaseURL.scheme == "http") ? "ws" : "wss"
        comps?.path = "/ws"
        guard let wsURL = comps?.url else {
            throw URLError(.badURL)
        }

        var request = URLRequest(url: wsURL)
        request.setValue("Bearer \(idToken)", forHTTPHeaderField: "Authorization")

        let task = session.webSocketTask(with: request)
        self.webSocketTask = task
        task.resume()
        self.isSocketConnected = true

        let authPayload = try JSONSerialization.data(withJSONObject: ["type": "auth", "idToken": idToken])
        if let text = String(data: authPayload, encoding: .utf8) {
            try await task.send(.string(text))
        }
    }

    public func disconnect() async {
        webSocketTask?.cancel(with: .normalClosure, reason: nil)
        webSocketTask = nil
        isSocketConnected = false
    }

    public func fetchHealth() async -> Bool {
        let url = baseURL.appendingPathComponent("healthz")
        do {
            let (_, response) = try await session.data(from: url)
            return (response as? HTTPURLResponse)?.statusCode == 200
        } catch {
            return false
        }
    }

    public func createPrivateRoom(variant: String, playerCount: Int, stakeTier: String) async throws -> OnlineRoomInfo {
        let body: [String: Any] = [
            "variant": variant,
            "playerCount": playerCount,
            "stakeTier": stakeTier
        ]
        return try await postJSON(path: "/api/v1/rooms/private", body: body)
    }

    public func joinPrivateRoom(code: String) async throws -> OnlineRoomInfo {
        let normalized = code.filter(\.isNumber)
        return try await postJSON(path: "/api/v1/rooms/join", body: ["roomCode": normalized])
    }

    public func fetchLeaderboard(scope: String = "global") async throws -> [OnlineLeaderboardEntry] {
        return try await getJSON(path: "/api/v1/leaderboards/\(scope)")
    }

    public func fetchClubs() async throws -> [OnlineClubSummary] {
        return try await getJSON(path: "/api/v1/clubs")
    }

    public func sendClubMessage(clubId: String, text: String, giftKind: String? = nil) async throws -> OnlineClubMessage {
        var payload: [String: Any] = ["text": text]
        if let giftKind { payload["giftKind"] = giftKind }
        return try await postJSON(path: "/api/v1/clubs/\(clubId)/messages", body: payload)
    }

    public func sendRoll(roomId: String, preferredFace: Int?) async throws {
        guard let webSocketTask else { return }
        var obj: [String: Any] = ["type": "match.roll", "roomId": roomId]
        if let preferredFace { obj["preferredFace"] = preferredFace }
        let data = try JSONSerialization.data(withJSONObject: obj)
        if let text = String(data: data, encoding: .utf8) {
            try await webSocketTask.send(.string(text))
        }
    }

    public func sendTwistVote(clubId: String, face: Int) async throws {
        let _: [String: Int] = try await postJSON(path: "/api/v1/clubs/\(clubId)/twist-vote", body: ["face": face])
    }

    public func syncProfile(displayName: String, coins: Int, gems: Int, trophies: Int) async throws -> OnlineUserProfile {
        let body: [String: Any] = [
            "displayName": displayName,
            "coins": coins,
            "gems": gems,
            "trophies": trophies
        ]
        return try await postJSON(path: "/api/v1/profile/sync", body: body)
    }

    // MARK: - Typed JSON Helpers

    private func getJSON<T: Decodable>(path: String) async throws -> T {
        let url = baseURL.appendingPathComponent(path.trimmingCharacters(in: CharacterSet(charactersIn: "/")))
        var req = URLRequest(url: url)
        req.httpMethod = "GET"
        if let idToken {
            req.setValue("Bearer \(idToken)", forHTTPHeaderField: "Authorization")
        }
        let (data, response) = try await session.data(for: req)
        guard let http = response as? HTTPURLResponse, (200...299).contains(http.statusCode) else {
            throw URLError(.badServerResponse)
        }
        return try JSONDecoder().decode(T.self, from: data)
    }

    private func postJSON<T: Decodable>(path: String, body: [String: Any]) async throws -> T {
        let url = baseURL.appendingPathComponent(path.trimmingCharacters(in: CharacterSet(charactersIn: "/")))
        var req = URLRequest(url: url)
        req.httpMethod = "POST"
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        if let idToken {
            req.setValue("Bearer \(idToken)", forHTTPHeaderField: "Authorization")
        }
        req.httpBody = try JSONSerialization.data(withJSONObject: body)
        let (data, response) = try await session.data(for: req)
        guard let http = response as? HTTPURLResponse, (200...299).contains(http.statusCode) else {
            throw URLError(.badServerResponse)
        }
        return try JSONDecoder().decode(T.self, from: data)
    }
}
