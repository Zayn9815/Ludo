import Foundation

/// Action taken when a player's turn countdown expires.
public enum TimeoutAction: String, Codable, Sendable, Equatable {
    case autoMoveOnly
    case enableGentleAutoPlay
    case forfeitSeat // Reserved for v2 strict competitive mode; never triggered in v1.
}

/// Pluggable moderation & session-safety interface.
/// v1 ships `PermissiveTestingModerationPolicy` (zero bans, zero cheater flags, zero turn-miss kicks);
/// v2 can inject server-backed anti-cheat / ban enforcement cleanly with zero UI rewrites.
public protocol ModerationPolicy: Sendable {
    var enforcesBans: Bool { get }
    var enforcesTurnMissKick: Bool { get }
    var maxVisualMissedHearts: Int { get }
    func actionOnTurnMiss(consecutiveMisses: Int, isOnline: Bool) -> TimeoutAction
    func allowsTapAction(elapsedMsSinceLastTap: Double) -> Bool
}

/// v1 policy: zero bans, zero kicks, gentle non-kicking Auto-Play after 3 visual missed hearts,
/// plus 140 ms duplicate-tap debounce for rock-solid session stability.
public struct PermissiveTestingModerationPolicy: ModerationPolicy, Equatable {
    public let enforcesBans: Bool = false
    public let enforcesTurnMissKick: Bool = false
    public let maxVisualMissedHearts: Int = 3

    public init() {}

    public func actionOnTurnMiss(consecutiveMisses: Int, isOnline: Bool) -> TimeoutAction {
        consecutiveMisses >= maxVisualMissedHearts ? .enableGentleAutoPlay : .autoMoveOnly
    }

    public func allowsTapAction(elapsedMsSinceLastTap: Double) -> Bool {
        elapsedMsSinceLastTap >= 140.0
    }
}
