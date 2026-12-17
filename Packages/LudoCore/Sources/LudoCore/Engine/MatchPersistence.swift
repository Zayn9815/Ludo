import Foundation

/// JSON persistence codec for automatic local match save/resume and Director Panel settings.
public enum MatchPersistence {
    private static func makeEncoder() -> JSONEncoder {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        encoder.dateEncodingStrategy = .iso8601
        return encoder
    }

    private static func makeDecoder() -> JSONDecoder {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return decoder
    }

    public static func encodeMatch(_ state: MatchState) throws -> Data {
        try makeEncoder().encode(state)
    }

    public static func decodeMatch(from data: Data) throws -> MatchState {
        try makeDecoder().decode(MatchState.self, from: data)
    }

    public static func saveMatch(_ state: MatchState, to url: URL) throws {
        let data = try encodeMatch(state)
        let dir = url.deletingLastPathComponent()
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        try data.write(to: url, options: [.atomic])
    }

    public static func loadMatch(from url: URL) throws -> MatchState? {
        guard FileManager.default.fileExists(atPath: url.path) else {
            return nil
        }
        let data = try Data(contentsOf: url)
        return try decodeMatch(from: data)
    }

    public static func deleteSavedMatch(at url: URL) {
        try? FileManager.default.removeItem(at: url)
    }

    public static func encodeDirectorConfig(_ config: DirectorConfig) throws -> Data {
        try makeEncoder().encode(config)
    }

    public static func decodeDirectorConfig(from data: Data) throws -> DirectorConfig {
        try makeDecoder().decode(DirectorConfig.self, from: data)
    }

    public static func saveDirectorConfig(_ config: DirectorConfig, to url: URL) throws {
        let data = try encodeDirectorConfig(config)
        let dir = url.deletingLastPathComponent()
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        try data.write(to: url, options: [.atomic])
    }

    public static func loadDirectorConfig(from url: URL) -> DirectorConfig {
        guard FileManager.default.fileExists(atPath: url.path),
              let data = try? Data(contentsOf: url),
              let decoded = try? decodeDirectorConfig(from: data) else {
            return DirectorConfig()
        }
        return decoded
    }
}
