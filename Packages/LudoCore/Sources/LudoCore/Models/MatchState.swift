import Foundation

public struct PawnState: Codable, Sendable, Hashable, Identifiable {
    public let id: Int
    public let seat: Seat
    public let slotIndex: Int
    public var location: PawnLocation

    public init(seat: Seat, slotIndex: Int, location: PawnLocation = .base) {
        self.id = seat.rawValue * 4 + slotIndex
        self.seat = seat
        self.slotIndex = slotIndex
        self.location = location
    }

    public var globalTrackIndex: Int? {
        BoardMath.globalTrackIndex(for: seat, location: location)
    }

    public var canonicalStep: Int {
        location.canonicalStep
    }
}

public enum TurnPhase: String, Codable, Sendable, Equatable {
    case awaitingRoll
    case awaitingMove
    case matchFinished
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

/// Complete serializable match snapshot saved after every roll and every move (v2 stacked-roll schema).
public struct MatchState: Codable, Sendable, Equatable {
    public var matchId: UUID
    public var schemaVersion: Int
    public var updatedAt: Date
    public var config: MatchConfig
    public var pawns: [PawnState]
    public var activeSeat: Seat
    public var turnPhase: TurnPhase
    /// Authentic Ludo Star multi-roll dice tray (`[6]`, `[6, 4]`, `[6, 6, 3]`).
    public var pendingRolls: [Int]
    /// Currently highlighted die chip index inside `pendingRolls`.
    public var selectedRollIndex: Int
    /// Bonus rolls banked from capturing an enemy or reaching Home Crown (`56`), consumed once `pendingRolls` empties.
    public var earnedBonusRolls: Int
    public var consecutiveSixesCount: Int
    public var capturesBySeat: [Seat: Int]
    public var finishedSeatsOrder: [Seat]
    public var winner: MatchWinner?
    public var turnNumber: Int
    public var suspicionBySeat: [Seat: SeatSuspicionState]

    public static let currentSchemaVersion = 2

    /// Currently selected roll value from `pendingRolls` (or `nil` when `pendingRolls` is empty).
    public var selectedRoll: Int? {
        guard !pendingRolls.isEmpty else { return nil }
        if pendingRolls.indices.contains(selectedRollIndex) {
            return pendingRolls[selectedRollIndex]
        }
        return pendingRolls.first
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
        suspicionBySeat: [Seat: SeatSuspicionState]? = nil
    ) {
        self.matchId = matchId
        self.schemaVersion = schemaVersion
        self.updatedAt = updatedAt
        self.config = config
        if let pawns {
            self.pawns = pawns
        } else {
            // Authentic Ludo Star Quick Mode starts each active seat with 1 token already on their colored Start square (offset 0) and 3 in Base.
            self.pawns = config.activeSeats.flatMap { seat in
                (0..<4).map { slot in
                    let initialLocation: PawnLocation = (config.variant == .quick && slot == 0)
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

    /// True if `seatA` and `seatB` are allies (same seat, or diagonal teammates in 2v2 Team Up).
    public func areAllies(_ seatA: Seat, _ seatB: Seat) -> Bool {
        if seatA == seatB { return true }
        if config.playMode == .teamUp2v2 {
            return seatA.teamIndex == seatB.teamIndex
        }
        return false
    }

    /// Captures credited toward Capture-Gate eligibility (team-shared in 2v2).
    public func captureCountForGate(seat: Seat) -> Int {
        if config.playMode == .teamUp2v2 {
            return (capturesBySeat[seat] ?? 0) + (capturesBySeat[seat.teammate] ?? 0)
        }
        return capturesBySeat[seat] ?? 0
    }

    /// True if `seat` is currently permitted to turn from outer square `50` into Home Stretch `51...55`.
    public func canEnterHomeStretch(for seat: Seat) -> Bool {
        if config.enforcesCaptureGate {
            return captureCountForGate(seat: seat) >= 1
        }
        return true
    }

    /// Seat whose pawns are actually moved on `activeSeat`'s roll.
    /// In 2v2 Team Up, once `activeSeat` finishes their required pawns (`1` in Quick, `4` in Classic/Arrow/Master),
    /// their rolls control their diagonal partner's remaining pawns.
    public func controlledSeatForCurrentTurn() -> Seat {
        if config.playMode == .teamUp2v2 && isSeatCompleted(activeSeat) {
            let partner = activeSeat.teammate
            if !isSeatCompleted(partner) {
                return partner
            }
        }
        return activeSeat
    }

    /// Next active seat in clockwise order, skipping seats that have already finished (except in 2v2 partner rollover).
    public func nextTurnSeat(after seat: Seat) -> Seat {
        let active = config.activeSeats
        guard let currentIndex = active.firstIndex(of: seat), active.count > 1 else {
            return seat
        }
        for step in 1...active.count {
            let candidate = active[(currentIndex + step) % active.count]
            if config.playMode == .teamUp2v2 {
                // In 2v2, even a finished player still takes turns rolling for their partner until the team wins.
                return candidate
            } else if !isSeatCompleted(candidate) {
                return candidate
            }
        }
        return seat
    }

    /// Ordered podium ranking (1st, 2nd, 3rd, 4th) combining `finishedSeatsOrder` with remaining seats sorted by board progress.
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
