import Foundation

public struct LegalMove: Codable, Sendable, Hashable, Identifiable {
    public let pawnId: Int
    public let seat: Seat
    public let roll: Int
    public let fromLocation: PawnLocation
    public let toLocation: PawnLocation
    /// Ordered step-by-step path locations for tile-by-tile hop animation (and final cross-arm Arrow glide waypoint when `didTakeArrowShortcut` is true).
    public let path: [PawnLocation]
    /// Enemy pawn IDs captured on landing.
    public let capturedPawnIds: [Int]
    /// True when landing forms a Master Mode Twin Blockade (`>= 2` same-seat pawns on non-Safe square).
    public let formsBlockade: Bool
    /// True when leaving an existing Master Mode Twin Blockade.
    public let splitsBlockade: Bool
    /// True when final destination is a Safe Square (`0, 8, 13, 21, 26, 34, 39, 47`), Home Stretch, or Crown.
    public let landsOnSafeSquare: Bool
    /// True when landing exact on an Arrow Mode shortcut tail triggered a +10 cross-arm slide.
    public let didTakeArrowShortcut: Bool

    public var id: Int { pawnId * 16 + roll }
    public var isCapture: Bool { !capturedPawnIds.isEmpty }
    public var reachesHome: Bool { toLocation.isFinished }
    public var exitsBase: Bool { fromLocation.isInBase && !toLocation.isInBase }

    public init(
        pawnId: Int,
        seat: Seat,
        roll: Int = 0,
        fromLocation: PawnLocation,
        toLocation: PawnLocation,
        path: [PawnLocation],
        capturedPawnIds: [Int],
        formsBlockade: Bool,
        splitsBlockade: Bool,
        landsOnSafeSquare: Bool,
        didTakeArrowShortcut: Bool = false
    ) {
        self.pawnId = pawnId
        self.seat = seat
        self.roll = roll
        self.fromLocation = fromLocation
        self.toLocation = toLocation
        self.path = path
        self.capturedPawnIds = capturedPawnIds
        self.formsBlockade = formsBlockade
        self.splitsBlockade = splitsBlockade
        self.landsOnSafeSquare = landsOnSafeSquare
        self.didTakeArrowShortcut = didTakeArrowShortcut
    }
}

public struct QueuedMoveSelection: Sendable, Equatable {
    public let rollIndex: Int
    public let move: LegalMove

    public init(rollIndex: Int, move: LegalMove) {
        self.rollIndex = rollIndex
        self.move = move
    }
}

public enum RollEvaluation: Sendable, Equatable {
    /// Rolled a `6` (`consecutiveSixesCount` is 1 or 2): `6` is banked in `pendingRolls` and player rolls again immediately.
    case bonusRollQueued(queuedRolls: [Int])
    /// Rolled three consecutive `6`s (`[6, 6, 6]`): entire stack burns before any token moves and turn passes.
    case tripleSixForfeit(burnedRolls: [Int])
    /// Zero dice in `pendingRolls` can legally move on the current board.
    case noLegalMoves
    /// Ready to move (`turnPhase == .awaitingMove`); associated moves belong to `selectedRollIndex`.
    case moves([LegalMove])
}

/// Pure, deterministic Ludo Star rule evaluator for Classic, Quick (1 token outside + Capture Gate),
/// Arrow (cross-arm +10 bridges), Master (Twin Blockades + Mandatory Capture + Capture Gate),
/// 1v1 diagonal seating, Pass & Play, and 2v2 Team Up.
public enum RuleEngine {
    /// Returns the seat owning a Master Mode Twin Blockade at `globalIndex`, or `nil` if none exists.
    /// Safe Squares (`0, 8, 13, 21, 26, 34, 39, 47`) NEVER form blockades.
    public static func blockadeOwner(at globalIndex: Int, in state: MatchState) -> Seat? {
        guard state.config.variant == .master else { return nil }
        guard !BoardMath.isSafeGlobalIndex(globalIndex) else { return nil }

        var counts: [Seat: Int] = [:]
        for pawn in state.pawns {
            if let g = pawn.globalTrackIndex, g == globalIndex {
                counts[pawn.seat, default: 0] += 1
                if let count = counts[pawn.seat], count >= 2 {
                    return pawn.seat
                }
            }
        }
        return nil
    }

    /// Returns all global outer-track indices currently holding a Master Mode Twin Blockade and their owners.
    public static func activeBlockades(in state: MatchState) -> [Int: Seat] {
        guard state.config.variant == .master else { return [:] }
        var countsByGlobal: [Int: [Seat: Int]] = [:]
        for pawn in state.pawns {
            guard let g = pawn.globalTrackIndex, !BoardMath.isSafeGlobalIndex(g) else { continue }
            countsByGlobal[g, default: [:]][pawn.seat, default: 0] += 1
        }
        var result: [Int: Seat] = [:]
        for (globalIdx, seatCounts) in countsByGlobal {
            if let (seat, _) = seatCounts.first(where: { $0.value >= 2 }) {
                result[globalIdx] = seat
            }
        }
        return result
    }

    /// Evaluates a newly rolled face (`1...6`) against `state` under Ludo Star's stacked-6 dice queue rules.
    public static func evaluateRoll(_ roll: Int, in state: MatchState) -> RollEvaluation {
        guard (1...6).contains(roll), state.turnPhase != .matchFinished else {
            return .noLegalMoves
        }

        let candidateQueue = state.pendingRolls + [roll]

        if roll == 6 {
            if state.consecutiveSixesCount >= 2 {
                return .tripleSixForfeit(burnedRolls: candidateQueue)
            }
            return .bonusRollQueued(queuedRolls: candidateQueue)
        }

        let controlledSeat = state.controlledSeatForCurrentTurn()
        for queuedDie in candidateQueue {
            let dieMoves = legalMoves(for: controlledSeat, roll: queuedDie, in: state)
            if !dieMoves.isEmpty {
                return .moves(dieMoves)
            }
        }
        return .noLegalMoves
    }

    /// Indices inside `state.pendingRolls` that currently have at least 1 legal move on the live board.
    public static func playableRollIndices(in state: MatchState) -> [Int] {
        guard !state.pendingRolls.isEmpty, state.turnPhase != .matchFinished else { return [] }
        let controlledSeat = state.controlledSeatForCurrentTurn()
        var indices: [Int] = []
        for (idx, die) in state.pendingRolls.enumerated() {
            if !legalMoves(for: controlledSeat, roll: die, in: state).isEmpty {
                indices.append(idx)
            }
        }
        return indices
    }

    /// Legal moves for the currently selected die in `state.pendingRolls` (falling back to the first playable die if needed).
    public static func legalMovesForSelectedRoll(in state: MatchState) -> [LegalMove] {
        guard !state.pendingRolls.isEmpty, state.turnPhase == .awaitingMove else { return [] }
        let controlledSeat = state.controlledSeatForCurrentTurn()
        if state.pendingRolls.indices.contains(state.selectedRollIndex) {
            let selectedMoves = legalMoves(for: controlledSeat, roll: state.pendingRolls[state.selectedRollIndex], in: state)
            if !selectedMoves.isEmpty {
                return selectedMoves
            }
        }
        for die in state.pendingRolls {
            let fallbackMoves = legalMoves(for: controlledSeat, roll: die, in: state)
            if !fallbackMoves.isEmpty {
                return fallbackMoves
            }
        }
        return []
    }

    /// Partitions pawns movable by `selectedRollIndex` (primary bright halo) vs. pawns movable by another queued die in `pendingRolls` (secondary ring).
    public static func movablePawnBuckets(in state: MatchState) -> (
        primarySelectedPawnIds: Set<Int>,
        secondaryQueuedPawnIds: Set<Int>,
        selectedMoves: [LegalMove],
        allPlayableMoves: [LegalMove]
    ) {
        guard !state.pendingRolls.isEmpty, state.turnPhase == .awaitingMove else {
            return ([], [], [], [])
        }
        let controlledSeat = state.controlledSeatForCurrentTurn()
        let selectedMoves = legalMovesForSelectedRoll(in: state)
        let primaryIds = Set(selectedMoves.map(\.pawnId))

        var secondaryIds: Set<Int> = []
        var allMoves: [LegalMove] = selectedMoves
        var seenPawnRoll: Set<Int> = Set(selectedMoves.map(\.id))

        for (idx, die) in state.pendingRolls.enumerated() where idx != state.selectedRollIndex {
            let moves = legalMoves(for: controlledSeat, roll: die, in: state)
            for m in moves {
                if !primaryIds.contains(m.pawnId) {
                    secondaryIds.insert(m.pawnId)
                }
                if seenPawnRoll.insert(m.id).inserted {
                    allMoves.append(m)
                }
            }
        }

        return (primaryIds, secondaryIds, selectedMoves, allMoves)
    }

    /// Resolves a player tap on `pawnId`:
    /// 1. Checks `state.selectedRollIndex` first.
    /// 2. If the selected die cannot legally move `pawnId`, automatically searches `state.pendingRolls` in order
    ///    and consumes the first queued die that CAN move `pawnId` (e.g. tapping a `.base` token while `[4]` is selected in `[6, 4]` spends `[6]`).
    public static func resolveMoveForPawnTap(pawnId: Int, in state: MatchState) -> QueuedMoveSelection? {
        guard !state.pendingRolls.isEmpty, state.turnPhase == .awaitingMove else { return nil }
        let controlledSeat = state.controlledSeatForCurrentTurn()

        if state.pendingRolls.indices.contains(state.selectedRollIndex) {
            let selectedDie = state.pendingRolls[state.selectedRollIndex]
            if let direct = legalMoves(for: controlledSeat, roll: selectedDie, in: state).first(where: { $0.pawnId == pawnId }) {
                return QueuedMoveSelection(rollIndex: state.selectedRollIndex, move: direct)
            }
        }

        for (idx, die) in state.pendingRolls.enumerated() {
            if let matched = legalMoves(for: controlledSeat, roll: die, in: state).first(where: { $0.pawnId == pawnId }) {
                return QueuedMoveSelection(rollIndex: idx, move: matched)
            }
        }
        return nil
    }

    /// Returns a `QueuedMoveSelection` for Smart Auto-Move ONLY when across all currently playable dice in `state.pendingRolls`,
    /// there is strictly 1 distinct `(fromLocation, toLocation)` outcome on the board.
    public static func singleDistinctAutoMove(in state: MatchState) -> QueuedMoveSelection? {
        guard !state.pendingRolls.isEmpty, state.turnPhase == .awaitingMove else { return nil }
        let controlledSeat = state.controlledSeatForCurrentTurn()

        struct DistinctOutcome: Hashable {
            let from: PawnLocation
            let to: PawnLocation
        }

        var firstChoice: QueuedMoveSelection?
        var distinctOutcomes: Set<DistinctOutcome> = []

        // Prefer selectedRollIndex first if playable
        let orderedIndices: [Int] = {
            var arr = Array(state.pendingRolls.indices)
            if state.pendingRolls.indices.contains(state.selectedRollIndex),
               let pos = arr.firstIndex(of: state.selectedRollIndex) {
                arr.remove(at: pos)
                arr.insert(state.selectedRollIndex, at: 0)
            }
            return arr
        }()

        for idx in orderedIndices {
            let die = state.pendingRolls[idx]
            let moves = legalMoves(for: controlledSeat, roll: die, in: state)
            for m in moves {
                if firstChoice == nil {
                    firstChoice = QueuedMoveSelection(rollIndex: idx, move: m)
                }
                distinctOutcomes.insert(DistinctOutcome(from: m.fromLocation, to: m.toLocation))
                if distinctOutcomes.count > 1 {
                    return nil
                }
            }
        }

        return distinctOutcomes.count == 1 ? firstChoice : nil
    }

    /// Computes all legal moves for `seat` given `roll` (`1...6`), honoring Master Mode Twin Blockades
    /// and mandatory capture priority.
    public static func legalMoves(for seat: Seat, roll: Int, in state: MatchState) -> [LegalMove] {
        guard (1...6).contains(roll) else { return [] }

        let seatPawns = state.pawns(for: seat)
        var candidates: [LegalMove] = []
        candidates.reserveCapacity(seatPawns.count)

        for pawn in seatPawns {
            if let move = computeMove(for: pawn, roll: roll, in: state) {
                candidates.append(move)
            }
        }

        // Master Mode: mandatory capture whenever any legal capture exists (takes priority over Base exit on 6).
        if state.config.variant == .master {
            let captureMoves = candidates.filter(\.isCapture)
            if !captureMoves.isEmpty {
                return captureMoves
            }
        }

        return candidates
    }

    /// Evaluates whether a single pawn can legally move by `roll` (`1...6`).
    public static func computeMove(for pawn: PawnState, roll: Int, in state: MatchState) -> LegalMove? {
        guard (1...6).contains(roll) else { return nil }

        let seat = pawn.seat
        switch pawn.location {
        case .finished:
            return nil

        case .base:
            guard roll == 6 else { return nil }
            let dest = PawnLocation.outerTrack(offsetFromStart: 0)
            // Start square (0, 13, 26, 39) is always a Safe Square: never blocked, never captures.
            return LegalMove(
                pawnId: pawn.id,
                seat: seat,
                roll: roll,
                fromLocation: .base,
                toLocation: dest,
                path: [dest],
                capturedPawnIds: [],
                formsBlockade: false,
                splitsBlockade: false,
                landsOnSafeSquare: true,
                didTakeArrowShortcut: false
            )

        case .homeStretch(let laneIndex):
            let destLane = laneIndex + roll
            guard destLane <= BoardMath.homeStretchLength else { return nil }
            var path: [PawnLocation] = []
            path.reserveCapacity(roll)
            for stepDelta in 1...roll {
                let idx = laneIndex + stepDelta
                if idx == BoardMath.homeStretchLength {
                    path.append(.finished)
                } else {
                    path.append(.homeStretch(laneIndex: idx))
                }
            }
            guard let destination = path.last else { return nil }
            return LegalMove(
                pawnId: pawn.id,
                seat: seat,
                roll: roll,
                fromLocation: pawn.location,
                toLocation: destination,
                path: path,
                capturedPawnIds: [],
                formsBlockade: false,
                splitsBlockade: false,
                landsOnSafeSquare: true,
                didTakeArrowShortcut: false
            )

        case .outerTrack(let startOffsetFromSeat):
            let canEnterHome = state.canEnterHomeStretch(for: seat)
            var path: [PawnLocation] = []
            path.reserveCapacity(roll + 1)

            for stepDelta in 1...roll {
                let rawSum = startOffsetFromSeat + stepDelta

                // Turning inward into private Home Stretch:
                // Only allowed if `canEnterHome` is true AND pawn started at or before turning square `50`.
                if canEnterHome && startOffsetFromSeat <= 50 && rawSum > 50 {
                    let homeLane = rawSum - 51
                    if homeLane > BoardMath.homeStretchLength {
                        // Overshoots Center Crown (`56`): illegal move.
                        return nil
                    } else if homeLane == BoardMath.homeStretchLength {
                        path.append(.finished)
                    } else {
                        path.append(.homeStretch(laneIndex: homeLane))
                    }
                } else {
                    // Continuing along the 52-square outer track (including wrap square `51` -> `0`).
                    let wrappedOffset = rawSum % BoardMath.outerTrackCount
                    let globalIdx = BoardMath.globalTrackIndex(for: seat, offsetFromStart: wrappedOffset)

                    // Master Mode: enemies cannot pass over OR land on an enemy Twin Blockade (even on 6).
                    // Friendly pawns and 2v2 diagonal teammates CAN pass through and land on allied blockades.
                    if let owner = blockadeOwner(at: globalIdx, in: state), !state.areAllies(owner, seat) {
                        return nil
                    }

                    path.append(.outerTrack(offsetFromStart: wrappedOffset))
                }
            }

            guard var destination = path.last else { return nil }
            var didTakeArrow = false

            // Arrow Mode: exact landing on an Arrow tail (`6->16`, `19->29`, `32->42`, `45->3`) glides +10 steps across the arm
            // provided `landedOffset + 10 <= 50` (never skipping own Home Stretch turn) and no enemy blockade sits at `headGlobal`.
            if state.config.variant == .arrow,
               case .outerTrack(let landedOffset) = destination {
                let landedGlobal = BoardMath.globalTrackIndex(for: seat, offsetFromStart: landedOffset)
                if let shortcut = BoardMath.arrowShortcut(atTailGlobal: landedGlobal),
                   (landedOffset + shortcut.jumpDistance) <= 50 {
                    let headBlocked: Bool
                    if let owner = blockadeOwner(at: shortcut.headGlobal, in: state), !state.areAllies(owner, seat) {
                        headBlocked = true
                    } else {
                        headBlocked = false
                    }
                    if !headBlocked {
                        let jumpedOffset = landedOffset + shortcut.jumpDistance
                        let headLocation = PawnLocation.outerTrack(offsetFromStart: jumpedOffset)
                        path.append(headLocation)
                        destination = headLocation
                        didTakeArrow = true
                    }
                }
            }

            // Check capture, Safe Square, and blockade formation/splitting on final destination.
            var captured: [Int] = []
            var formsBlockade = false
            var landsOnSafe = true

            if case .outerTrack(let destOffset) = destination {
                let destGlobal = BoardMath.globalTrackIndex(for: seat, offsetFromStart: destOffset)
                landsOnSafe = BoardMath.isSafeGlobalIndex(destGlobal)
                if !landsOnSafe {
                    for other in state.pawns where other.id != pawn.id {
                        guard other.globalTrackIndex == destGlobal else { continue }
                        if !state.areAllies(other.seat, seat) {
                            captured.append(other.id)
                        }
                    }
                    if state.config.variant == .master {
                        let friendlyCountOnDest = state.pawns.filter {
                            $0.id != pawn.id && $0.seat == seat && $0.globalTrackIndex == destGlobal
                        }.count
                        formsBlockade = (friendlyCountOnDest >= 1)
                    }
                }
            }

            let splitsBlockade: Bool
            if state.config.variant == .master,
               let startGlobal = BoardMath.globalTrackIndex(for: seat, location: pawn.location),
               !BoardMath.isSafeGlobalIndex(startGlobal) {
                let sameSeatCountAtOrigin = state.pawns.filter {
                    $0.seat == seat && $0.globalTrackIndex == startGlobal
                }.count
                splitsBlockade = (sameSeatCountAtOrigin >= 2)
            } else {
                splitsBlockade = false
            }

            return LegalMove(
                pawnId: pawn.id,
                seat: seat,
                roll: roll,
                fromLocation: pawn.location,
                toLocation: destination,
                path: path,
                capturedPawnIds: captured,
                formsBlockade: formsBlockade,
                splitsBlockade: splitsBlockade,
                landsOnSafeSquare: landsOnSafe,
                didTakeArrowShortcut: didTakeArrow
            )
        }
    }

    /// Returns the sole move from a single-die list if all options share identical `(fromLocation, toLocation)`.
    public static func singleDistinctMove(from moves: [LegalMove]) -> LegalMove? {
        guard let first = moves.first else { return nil }
        if moves.count == 1 { return first }
        let allSameOrigin = moves.allSatisfy { $0.fromLocation == first.fromLocation && $0.toLocation == first.toLocation }
        return allSameOrigin ? first : nil
    }

    /// Backward tile-by-tile path from a captured pawn's outer-track position back to its Start square (`offset = 0`),
    /// followed by `.base`, used for the fast capture-zip animation.
    public static func backwardCaptureZipPath(from location: PawnLocation) -> [PawnLocation] {
        guard case .outerTrack(let offset) = location else {
            return [.base]
        }
        var steps: [PawnLocation] = []
        if offset > 0 {
            for idx in stride(from: offset - 1, through: 0, by: -1) {
                steps.append(.outerTrack(offsetFromStart: idx))
            }
        }
        steps.append(.base)
        return steps
    }
}
