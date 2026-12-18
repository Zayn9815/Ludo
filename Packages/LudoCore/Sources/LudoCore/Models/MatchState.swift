import Foundation

public struct PawnState: Codable, Sendable, Hashable, Identifiable {
    public let id: Int
    public let seat: Seat
    public let slotIndex: Int
    public var location: PawnLocation
    /// When non-nil in Master Authentic Joint Token mode, links this pawn to its paired same-seat partner pawn.
    public var jointPartnerId: Int?

    public init(seat: Seat, slotIndex: Int, location: PawnLocation = .base, jointPartnerId: Int? = nil) {
        self.id = seat.rawValue * 4 + slotIndex
        self.seat = seat
        self.slotIndex = slotIndex
        self.location = location
        self.jointPartnerId = jointPartnerId
    }

    public var globalTrackIndex: Int? {
        BoardMath.globalTrackIndex(for: seat, location: location)
    }

    public var canonicalStep: Int {
        location.canonicalStep
    }

    public var isJointToken: Bool {
        jointPartnerId != nil
    }
}

public enum TurnPhase: String, Codable, Sendable, Equatable {
    case awaitingRoll
    case awaitingMove
    case matchFinished
}

public enum UndoRollKind: String, Codable, Sendable, CaseIterable, Identifiable {
    case normal     // Re-roll 1...6
    case highDice   // Special Undo: guaranteed 4...6
    case lowDice    // Special Undo: guaranteed 1...3

    public var id: String { rawValue }

    public var rollRange: ClosedRange<Int> {
        switch self {
        case .normal:   return 1...6
        case .highDice: return 4...6
        case .lowDice:  return 1...3
        }
    }

    public var title: String {
        switch self {
        case .normal:   return "UNDO"
        case .highDice: return "HIGH 4-6"
        case .lowDice:  return "LOW 1-3"
        }
    }
}

/// Snapshot of pre-roll dice queue state enabling deterministic post-roll Undo & Special Undo.
public struct UndoRollSnapshot: Codable, Sendable, Equatable {
    public let seat: Seat
    public let previousPendingRolls: [Int]
    public let previousSelectedRollIndex: Int
    public let previousConsecutiveSixes: Int
    public let previousEarnedBonusRolls: Int
    public let rolledFace: Int

    public init(
        seat: Seat,
        previousPendingRolls: [Int],
        previousSelectedRollIndex: Int,
        previousConsecutiveSixes: Int,
        previousEarnedBonusRolls: Int,
        rolledFace: Int
    ) {
        self.seat = seat
        self.previousPendingRolls = previousPendingRolls
        self.previousSelectedRollIndex = previousSelectedRollIndex
        self.previousConsecutiveSixes = previousConsecutiveSixes
        self.previousEarnedBonusRolls = previousEarnedBonusRolls
        self.rolledFace = rolledFace
    }
}

/// Hidden per-seat psychological telemetry persisted inside MatchState for seamless autosave/resume.
public struct SeatSuspicionState: Codable, Sendable, Equatable {
    public var heat: Double
    public var alibiTurnsRemaining: Int
    public var recentRolls: [Int]
    public var totalRolls: Int
    public var rollSum: Int
    public var consecutiveClutchRolls: Int

    public init(
        heat: Double = 0,
        alibiTurnsRemaining: Int = 0,
        recentRolls: [Int] = [],
        totalRolls: Int = 0,
        rollSum: Int = 0,
        consecutiveClutchRolls: Int = 0
    ) {
        self.heat = heat
        self.alibiTurnsRemaining = alibiTurnsRemaining
        self.recentRolls = recentRolls
        self.totalRolls = totalRolls
        self.rollSum = rollSum
        self.consecutiveClutchRolls = consecutiveClutchRolls
    }

    public var rollingAverage: Double {
        guard !recentRolls.isEmpty else { return 3.5 }
        return Double(recentRolls.reduce(0, +)) / Double(recentRolls.count)
    }

    public var lifetimeAverage: Double {
        guard totalRolls > 0 else { return 3.5 }
        return Double(rollSum) / Double(totalRolls)
    }

    public mutating func recordRoll(_ face: Int, windowSize: Int = 16) {
        totalRolls += 1
        rollSum += face
        recentRolls.append(face)
        if recentRolls.count > windowSize {
            recentRolls.removeFirst(recentRolls.count - windowSize)
        }
    }
}

public enum MatchWinner: Codable, Sendable, Equatable {
    case seat(Seat)
    case team(Int) // 0 = Red + Yellow, 1 = Green + Blue
}

/// Complete serializable match snapshot saved after every roll and every move (v3 schema).
public struct MatchState: Codable, Sendable, Equatable {
    public var matchId: UUID
    public var schemaVersion: Int
    public var updatedAt: Date
    public var config: MatchConfig
    public var pawns: [PawnState]
    public var activeSeat: Seat
    public var turnPhase: TurnPhase
    public var pendingRolls: [Int]
    public var selectedRollIndex: Int
    public var earnedBonusRolls: Int
    public var consecutiveSixesCount: Int
    public var capturesBySeat: [Seat: Int]
    public var finishedSeatsOrder: [Seat]
    public var winner: MatchWinner?
    public var turnNumber: Int
    public var suspicionBySeat: [Seat: SeatSuspicionState]

    // Phase 1+ Upgrades (v3 schema)
    public var missedTurnsBySeat: [Seat: Int]
    public var autoPlaySeats: Set<Seat>
    public var duoDashStreakByTeam: [Int: Int]
    public var undoUsedThisMatchBySeat: [Seat: Int]
    public var undoMeterProgressBySeat: [Seat: Int]
    public var lastRollUndoSnapshot: UndoRollSnapshot?
    public var remainingMatchClockSeconds: Double?

    public static let currentSchemaVersion = 3

    public var selectedRoll: Int? {
        guard !pendingRolls.isEmpty else { return nil }
        if pendingRolls.indices.contains(selectedRollIndex) {
            return pendingRolls[selectedRollIndex]
        }
        return pendingRolls.first
    }

    public var isDiceSharingActive: Bool {
        config.playMode == .teamUp2v2 && controlledSeatForCurrentTurn() != activeSeat
    }

    public init(
        matchId: UUID = UUID(),
        schemaVersion: Int = MatchState.currentSchemaVersion,
        updatedAt: Date = Date(),
        config: MatchConfig,
        pawns: [PawnState]? = nil,
        activeSeat: Seat? = nil,
        turnPhase: TurnPhase = .awaitingRoll,
        pendingRolls: [Int] = [],
        selectedRollIndex: Int = 0,
        earnedBonusRolls: Int = 0,
        consecutiveSixesCount: Int = 0,
        capturesBySeat: [Seat: Int]? = nil,
        finishedSeatsOrder: [Seat] = [],
        winner: MatchWinner? = nil,
        turnNumber: Int = 1,
        suspicionBySeat: [Seat: SeatSuspicionState]? = nil,
        missedTurnsBySeat: [Seat: Int]? = nil,
        autoPlaySeats: Set<Seat> = [],
        duoDashStreakByTeam: [Int: Int] = [0: 0, 1: 0],
        undoUsedThisMatchBySeat: [Seat: Int]? = nil,
        undoMeterProgressBySeat: [Seat: Int]? = nil,
        lastRollUndoSnapshot: UndoRollSnapshot? = nil,
        remainingMatchClockSeconds: Double? = nil
    ) {
        self.matchId = matchId
        self.schemaVersion = schemaVersion
        self.updatedAt = updatedAt
        self.config = config
        if let pawns {
            self.pawns = pawns
        } else {
            self.pawns = config.activeSeats.flatMap { seat in
                (0..<4).map { slot in
                    let initialLocation: PawnLocation = (config.variant.startsWithOneTokenOut && slot == 0)
                        ? .outerTrack(offsetFromStart: 0)
                        : .base
                    return PawnState(seat: seat, slotIndex: slot, location: initialLocation)
                }
            }
        }
        self.activeSeat = activeSeat ?? config.activeSeats.first ?? .red
        self.turnPhase = turnPhase
        self.pendingRolls = pendingRolls
        self.selectedRollIndex = pendingRolls.isEmpty ? 0 : max(0, min(pendingRolls.count - 1, selectedRollIndex))
        self.earnedBonusRolls = max(0, earnedBonusRolls)
        self.consecutiveSixesCount = consecutiveSixesCount
        self.capturesBySeat = capturesBySeat ?? Dictionary(uniqueKeysWithValues: config.activeSeats.map { ($0, 0) })
        self.finishedSeatsOrder = finishedSeatsOrder
        self.winner = winner
        self.turnNumber = turnNumber
        self.suspicionBySeat = suspicionBySeat ?? Dictionary(uniqueKeysWithValues: config.activeSeats.map { ($0, SeatSuspicionState()) })
        self.missedTurnsBySeat = missedTurnsBySeat ?? Dictionary(uniqueKeysWithValues: config.activeSeats.map { ($0, 0) })
        self.autoPlaySeats = autoPlaySeats
        self.duoDashStreakByTeam = duoDashStreakByTeam
        self.undoUsedThisMatchBySeat = undoUsedThisMatchBySeat ?? Dictionary(uniqueKeysWithValues: config.activeSeats.map { ($0, 0) })
        self.undoMeterProgressBySeat = undoMeterProgressBySeat ?? Dictionary(uniqueKeysWithValues: config.activeSeats.map { ($0, 0) })
        self.lastRollUndoSnapshot = lastRollUndoSnapshot
        if let explicitClock = remainingMatchClockSeconds {
            self.remainingMatchClockSeconds = explicitClock
        } else if let timed = config.timedDurationSeconds {
            self.remainingMatchClockSeconds = Double(timed)
        } else {
            self.remainingMatchClockSeconds = nil
        }
    }

    private enum CodingKeys: String, CodingKey {
        case matchId, schemaVersion, updatedAt, config, pawns, activeSeat, turnPhase
        case pendingRolls, selectedRollIndex, earnedBonusRolls, consecutiveSixesCount
        case capturesBySeat, finishedSeatsOrder, winner, turnNumber, suspicionBySeat
        case missedTurnsBySeat, autoPlaySeats, duoDashStreakByTeam
        case undoUsedThisMatchBySeat, undoMeterProgressBySeat, lastRollUndoSnapshot, remainingMatchClockSeconds
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let config = try c.decode(MatchConfig.self, forKey: .config)
        self.matchId = try c.decode(UUID.self, forKey: .matchId)
        self.schemaVersion = try c.decodeIfPresent(Int.self, forKey: .schemaVersion) ?? Self.currentSchemaVersion
        self.updatedAt = try c.decodeIfPresent(Date.self, forKey: .updatedAt) ?? Date()
        self.config = config
        self.pawns = try c.decode([PawnState].self, forKey: .pawns)
        self.activeSeat = try c.decode(Seat.self, forKey: .activeSeat)
        self.turnPhase = try c.decode(TurnPhase.self, forKey: .turnPhase)
        self.pendingRolls = try c.decode([Int].self, forKey: .pendingRolls)
        self.selectedRollIndex = try c.decode(Int.self, forKey: .selectedRollIndex)
        self.earnedBonusRolls = try c.decode(Int.self, forKey: .earnedBonusRolls)
        self.consecutiveSixesCount = try c.decode(Int.self, forKey: .consecutiveSixesCount)
        self.capturesBySeat = try c.decode([Seat: Int].self, forKey: .capturesBySeat)
        self.finishedSeatsOrder = try c.decode([Seat].self, forKey: .finishedSeatsOrder)
        self.winner = try c.decodeIfPresent(MatchWinner.self, forKey: .winner)
        self.turnNumber = try c.decode(Int.self, forKey: .turnNumber)
        self.suspicionBySeat = try c.decode([Seat: SeatSuspicionState].self, forKey: .suspicionBySeat)
        self.missedTurnsBySeat = try c.decodeIfPresent([Seat: Int].self, forKey: .missedTurnsBySeat)
            ?? Dictionary(uniqueKeysWithValues: config.activeSeats.map { ($0, 0) })
        self.autoPlaySeats = try c.decodeIfPresent(Set<Seat>.self, forKey: .autoPlaySeats) ?? []
        self.duoDashStreakByTeam = try c.decodeIfPresent([Int: Int].self, forKey: .duoDashStreakByTeam) ?? [0: 0, 1: 0]
        self.undoUsedThisMatchBySeat = try c.decodeIfPresent([Seat: Int].self, forKey: .undoUsedThisMatchBySeat)
            ?? Dictionary(uniqueKeysWithValues: config.activeSeats.map { ($0, 0) })
        self.undoMeterProgressBySeat = try c.decodeIfPresent([Seat: Int].self, forKey: .undoMeterProgressBySeat)
            ?? Dictionary(uniqueKeysWithValues: config.activeSeats.map { ($0, 0) })
        self.lastRollUndoSnapshot = try c.decodeIfPresent(UndoRollSnapshot.self, forKey: .lastRollUndoSnapshot)
        self.remainingMatchClockSeconds = try c.decodeIfPresent(Double.self, forKey: .remainingMatchClockSeconds)
    }

    public func pawns(for seat: Seat) -> [PawnState] {
        pawns.filter { $0.seat == seat }
    }

    public func pawn(id: Int) -> PawnState? {
        pawns.first { $0.id == id }
    }

    public func finishedCount(for seat: Seat) -> Int {
        pawns.filter { $0.seat == seat && $0.location.isFinished }.count
    }

    public func isSeatCompleted(_ seat: Seat) -> Bool {
        finishedCount(for: seat) >= config.variant.pawnsRequiredToWin
    }

    public func areAllies(_ seatA: Seat, _ seatB: Seat) -> Bool {
        if seatA == seatB { return true }
        if config.playMode == .teamUp2v2 {
            return seatA.teamIndex == seatB.teamIndex
        }
        return false
    }

    public func captureCountForGate(seat: Seat) -> Int {
        if config.playMode == .teamUp2v2 {
            return (capturesBySeat[seat] ?? 0) + (capturesBySeat[seat.teammate] ?? 0)
        }
        return capturesBySeat[seat] ?? 0
    }

    public func canEnterHomeStretch(for seat: Seat) -> Bool {
        if config.enforcesCaptureGate {
            return captureCountForGate(seat: seat) >= 1
        }
        return true
    }

    public func controlledSeatForCurrentTurn() -> Seat {
        if config.playMode == .teamUp2v2 && isSeatCompleted(activeSeat) {
            let partner = activeSeat.teammate
            if !isSeatCompleted(partner) {
                return partner
            }
        }
        return activeSeat
    }

    public func nextTurnSeat(after seat: Seat) -> Seat {
        let active = config.activeSeats
        guard let currentIndex = active.firstIndex(of: seat), active.count > 1 else {
            return seat
        }
        for step in 1...active.count {
            let candidate = active[(currentIndex + step) % active.count]
            if config.playMode == .teamUp2v2 {
                return candidate
            } else if !isSeatCompleted(candidate) {
                return candidate
            }
        }
        return seat
    }

    /// Ordered podium ranking combining finished seats, captures, and board progress (matches Timed Tournament tiebreaker).
    public var podiumRanking: [Seat] {
        var ordered = finishedSeatsOrder
        let remaining = config.activeSeats.filter { !ordered.contains($0) }.sorted { a, b in
            let finA = finishedCount(for: a)
            let finB = finishedCount(for: b)
            if finA != finB { return finA > finB }
            let capA = capturesBySeat[a] ?? 0
            let capB = capturesBySeat[b] ?? 0
            if capA != capB { return capA > capB }
            let progA = pawns(for: a).reduce(0) { $0 + max(0, $1.canonicalStep) }
            let progB = pawns(for: b).reduce(0) { $0 + max(0, $1.canonicalStep) }
            if progA != progB { return progA > progB }
            return a.rawValue < b.rawValue
        }
        ordered.append(contentsOf: remaining)
        return ordered
    }
}
