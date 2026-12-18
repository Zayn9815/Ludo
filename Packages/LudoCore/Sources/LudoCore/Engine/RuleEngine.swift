import Foundation

public struct LegalMove: Codable, Sendable, Hashable, Identifiable {
    public let pawnId: Int
    public let seat: Seat
    public let roll: Int
    public let fromLocation: PawnLocation
    public let toLocation: PawnLocation
    /// Ordered step-by-step path locations for tile-by-tile hop animation (and final cross-arm Arrow glide waypoint when `didTakeArrowShortcut` is true).
    public let path: [PawnLocation]
    /// All enemy pawn IDs captured on landing (tail + head in Arrow/Blitz, or enemy Joint pair in Master).
    public let capturedPawnIds: [Int]
    /// Enemy pawns captured at the arrow tail before gliding `+10`.
    public let tailCapturedPawnIds: [Int]
    /// Enemy pawns captured at the arrow head after gliding `+10`.
    public let headCapturedPawnIds: [Int]
    /// When non-nil, Master Authentic Joint Token moves this partner pawn together with `pawnId`.
    public let jointPartnerPawnId: Int?
    /// True when landing forms a Master Mode Joint Token / Twin Blockade (`>= 2` same-seat pawns on non-Safe square).
    public let formsBlockade: Bool
    /// True when leaving or auto-splitting an existing Master Mode Joint Token / Twin Blockade.
    public let splitsBlockade: Bool
    /// True when final destination is a Safe Square (`0, 8, 13, 21, 26, 34, 39, 47`), Home Stretch, or Crown.
    public let landsOnSafeSquare: Bool
    /// True when landing exact on an Arrow / Blitz shortcut tail triggered a +10 cross-arm slide.
    public let didTakeArrowShortcut: Bool
    /// True when an Arrow / Blitz slide grants an immediate extra dice roll (`eventExtraDiceRoll`).
    public let grantsArrowBonusRoll: Bool

    public var id: Int { pawnId * 16 + roll }
    public var isCapture: Bool { !capturedPawnIds.isEmpty }
    public var reachesHome: Bool { toLocation.isFinished }
    public var exitsBase: Bool { fromLocation.isInBase && !toLocation.isInBase }
    public var isJointMove: Bool { jointPartnerPawnId != nil }

    public init(
        pawnId: Int,
        seat: Seat,
        roll: Int = 0,
        fromLocation: PawnLocation,
        toLocation: PawnLocation,
        path: [PawnLocation],
        capturedPawnIds: [Int],
        tailCapturedPawnIds: [Int] = [],
        headCapturedPawnIds: [Int] = [],
        jointPartnerPawnId: Int? = nil,
        formsBlockade: Bool,
        splitsBlockade: Bool,
        landsOnSafeSquare: Bool,
        didTakeArrowShortcut: Bool = false,
        grantsArrowBonusRoll: Bool = false
    ) {
        self.pawnId = pawnId
        self.seat = seat
        self.roll = roll
        self.fromLocation = fromLocation
        self.toLocation = toLocation
        self.path = path
        self.capturedPawnIds = capturedPawnIds
        self.tailCapturedPawnIds = tailCapturedPawnIds
        self.headCapturedPawnIds = headCapturedPawnIds
        self.jointPartnerPawnId = jointPartnerPawnId
        self.formsBlockade = formsBlockade
        self.splitsBlockade = splitsBlockade
        self.landsOnSafeSquare = landsOnSafeSquare
        self.didTakeArrowShortcut = didTakeArrowShortcut
        self.grantsArrowBonusRoll = grantsArrowBonusRoll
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
    case bonusRollQueued(queuedRolls: [Int])
    case tripleSixForfeit(burnedRolls: [Int])
    case noLegalMoves
    case moves([LegalMove])
}

/// Pure, deterministic Ludo Star rule evaluator supporting:
/// - Classic (4 home), Quick (1 out + 1 home + Capture Gate)
/// - Arrow Mode (tail capture -> +10 glide -> head capture + extra dice roll)
/// - Blitz / Quick Arrow (1 out + 1 home + Capture Gate + Arrow extra roll + safe same-color pairs without blocking)
/// - Master Mode (Authentic Joint Token moving on EVEN 2/4/6 by roll/2 + joint capture + safe/home auto-split, OR Classic Twin Blockade toggle)
/// - 8-Minute Timed Tournament (deterministic kills -> closest-to-home tiebreaker)
/// - 2v2 Team-Up partner sharing & rollover.
public enum RuleEngine {

    /// Returns the partner pawn ID if `pawn` is currently part of an active Master Authentic Joint Token pair
    /// on a non-safe outer tile (checks explicit `jointPartnerId` first, then falls back to exact same-tile pair detection).
    public static func jointPartnerId(for pawn: PawnState, in state: MatchState) -> Int? {
        guard state.config.usesAuthenticJointTokens,
              let g = pawn.globalTrackIndex,
              !BoardMath.isSafeGlobalIndex(g) else { return nil }

        if let linked = pawn.jointPartnerId,
           let partner = state.pawn(id: linked),
           partner.seat == pawn.seat,
           partner.globalTrackIndex == g {
            return linked
        }

        // Deterministic fallback if pawns share a non-safe tile (pair slots 0..1, 2..3 in ascending ID order)
        let sameTilePawns = state.pawns
            .filter { $0.seat == pawn.seat && $0.globalTrackIndex == g }
            .sorted { $0.id < $1.id }
        guard sameTilePawns.count >= 2 else { return nil }
        // Pair in groups of 2: (0,1), (2,3)
        if let idx = sameTilePawns.firstIndex(where: { $0.id == pawn.id }) {
            let pairStart = (idx / 2) * 2
            if pairStart + 1 < sameTilePawns.count {
                let partnerIdx = (idx % 2 == 0) ? (idx + 1) : (idx - 1)
                return sameTilePawns[partnerIdx].id
            }
        }
        return nil
    }

    /// Returns true if `pawn` is protected by Blitz's safe same-color stacking (`>= 2` same-seat pawns on the same outer tile).
    public static func isProtectedByBlitzSafeStack(_ pawn: PawnState, in state: MatchState) -> Bool {
        guard state.config.variant == .blitz,
              let g = pawn.globalTrackIndex else { return false }
        let count = state.pawns.filter { $0.seat == pawn.seat && $0.globalTrackIndex == g }.count
        return count >= 2
    }

    /// Returns the seat owning a Master Mode blockade / Joint Token at `globalIndex`, or `nil` if none exists.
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
        var primaryIds = Set(selectedMoves.map(\.pawnId))
        for m in selectedMoves {
            if let partner = m.jointPartnerPawnId { primaryIds.insert(partner) }
        }

        var secondaryIds: Set<Int> = []
        var allMoves: [LegalMove] = selectedMoves
        var seenPawnRoll: Set<Int> = Set(selectedMoves.map(\.id))

        for (idx, die) in state.pendingRolls.enumerated() where idx != state.selectedRollIndex {
            let moves = legalMoves(for: controlledSeat, roll: die, in: state)
            for m in moves {
                if !primaryIds.contains(m.pawnId) {
                    secondaryIds.insert(m.pawnId)
                }
                if let partner = m.jointPartnerPawnId, !primaryIds.contains(partner) {
                    secondaryIds.insert(partner)
                }
                if seenPawnRoll.insert(m.id).inserted {
                    allMoves.append(m)
                }
            }
        }

        return (primaryIds, secondaryIds, selectedMoves, allMoves)
    }

    public static func resolveMoveForPawnTap(pawnId: Int, in state: MatchState) -> QueuedMoveSelection? {
        guard !state.pendingRolls.isEmpty, state.turnPhase == .awaitingMove else { return nil }
        let controlledSeat = state.controlledSeatForCurrentTurn()

        if state.pendingRolls.indices.contains(state.selectedRollIndex) {
            let selectedDie = state.pendingRolls[state.selectedRollIndex]
            let moves = legalMoves(for: controlledSeat, roll: selectedDie, in: state)
            if let direct = moves.first(where: { $0.pawnId == pawnId || $0.jointPartnerPawnId == pawnId }) {
                return QueuedMoveSelection(rollIndex: state.selectedRollIndex, move: direct)
            }
        }

        for (idx, die) in state.pendingRolls.enumerated() {
            let moves = legalMoves(for: controlledSeat, roll: die, in: state)
            if let matched = moves.first(where: { $0.pawnId == pawnId || $0.jointPartnerPawnId == pawnId }) {
                return QueuedMoveSelection(rollIndex: idx, move: matched)
            }
        }
        return nil
    }

    public static func singleDistinctAutoMove(in state: MatchState) -> QueuedMoveSelection? {
        guard !state.pendingRolls.isEmpty, state.turnPhase == .awaitingMove else { return nil }
        let controlledSeat = state.controlledSeatForCurrentTurn()

        struct DistinctOutcome: Hashable {
            let from: PawnLocation
            let to: PawnLocation
            let isJoint: Bool
        }

        var firstChoice: QueuedMoveSelection?
        var distinctOutcomes: Set<DistinctOutcome> = []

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
                distinctOutcomes.insert(DistinctOutcome(from: m.fromLocation, to: m.toLocation, isJoint: m.isJointMove))
                if distinctOutcomes.count > 1 {
                    return nil
                }
            }
        }

        return distinctOutcomes.count == 1 ? firstChoice : nil
    }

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

        // Master Mode: mandatory capture whenever any legal capture exists.
        if state.config.variant == .master {
            let captureMoves = candidates.filter(\.isCapture)
            if !captureMoves.isEmpty {
                return captureMoves
            }
        }

        return candidates
    }

    public static func computeMove(for pawn: PawnState, roll: Int, in state: MatchState) -> LegalMove? {
        guard (1...6).contains(roll) else { return nil }

        let seat = pawn.seat
        switch pawn.location {
        case .finished:
            return nil

        case .base:
            guard roll == 6 else { return nil }
            let dest = PawnLocation.outerTrack(offsetFromStart: 0)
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
                didTakeArrowShortcut: false,
                grantsArrowBonusRoll: false
            )

        case .homeStretch(let laneIndex):
            let destLane = laneIndex + roll
            guard destLane <= BoardMath.homeStretchLength else { return nil }
            var path: [PawnLocation] = []
            path.reserveCapacity(roll)
            for stepDelta in 1...roll {
                let idx = laneIndex + stepDelta
                path.append(idx == BoardMath.homeStretchLength ? .finished : .homeStretch(laneIndex: idx))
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
                didTakeArrowShortcut: false,
                grantsArrowBonusRoll: false
            )

        case .outerTrack(let startOffsetFromSeat):
            // Authentic Master Joint Token check:
            // Paired tokens ONLY move on EVEN rolls (2, 4, 6), advancing `roll / 2` steps together.
            let jointPartner = jointPartnerId(for: pawn, in: state)
            let isJointMove = (jointPartner != nil)
            if isJointMove && (roll % 2 != 0) {
                return nil
            }
            let effectiveSteps = isJointMove ? (roll / 2) : roll

            let canEnterHome = state.canEnterHomeStretch(for: seat)
            var path: [PawnLocation] = []
            path.reserveCapacity(effectiveSteps + 1)

            for stepDelta in 1...effectiveSteps {
                let rawSum = startOffsetFromSeat + stepDelta
                let isFinalStep = (stepDelta == effectiveSteps)

                if canEnterHome && startOffsetFromSeat <= 50 && rawSum > 50 {
                    let homeLane = rawSum - 51
                    if homeLane > BoardMath.homeStretchLength {
                        return nil
                    } else if homeLane == BoardMath.homeStretchLength {
                        path.append(.finished)
                    } else {
                        path.append(.homeStretch(laneIndex: homeLane))
                    }
                } else {
                    let wrappedOffset = rawSum % BoardMath.outerTrackCount
                    let globalIdx = BoardMath.globalTrackIndex(for: seat, offsetFromStart: wrappedOffset)

                    if let owner = blockadeOwner(at: globalIdx, in: state), !state.areAllies(owner, seat) {
                        // Authentic Master Joint Token CAN land on an enemy Joint Token on its final step to capture both!
                        // Single pawns NEVER land on or pass enemy blockades; Joint Tokens still cannot pass OVER an enemy blockade.
                        if !(isJointMove && isFinalStep) {
                            return nil
                        }
                    }

                    path.append(.outerTrack(offsetFromStart: wrappedOffset))
                }
            }

            guard var destination = path.last else { return nil }
            var didTakeArrow = false
            var grantsArrowBonus = false
            var tailCaptured: [Int] = []
            var headCaptured: [Int] = []

            // Arrow Mode & Blitz Mode:
            // Exact landing on an Arrow tail checks capture at tail -> glides +10 -> checks capture at head -> grants extra roll!
            if state.config.variant.usesArrowShortcuts,
               case .outerTrack(let landedOffset) = destination {
                let landedGlobal = BoardMath.globalTrackIndex(for: seat, offsetFromStart: landedOffset)
                if let shortcut = BoardMath.arrowShortcut(atTailGlobal: landedGlobal),
                   (landedOffset + shortcut.jumpDistance) <= 50 {
                    let headBlocked: Bool
                    if let owner = blockadeOwner(at: shortcut.headGlobal, in: state), !state.areAllies(owner, seat) {
                        headBlocked = !isJointMove
                    } else {
                        headBlocked = false
                    }
                    if !headBlocked {
                        // 1. Capture check at arrow tail before gliding
                        tailCaptured = capturableEnemyPawnIds(
                            atGlobal: landedGlobal,
                            bySeat: seat,
                            excludingPawnIds: Set([pawn.id, jointPartner].compactMap { $0 }),
                            in: state
                        )
                        // 2. Glide +10 steps to arrow head
                        let jumpedOffset = landedOffset + shortcut.jumpDistance
                        let headLocation = PawnLocation.outerTrack(offsetFromStart: jumpedOffset)
                        path.append(headLocation)
                        destination = headLocation
                        didTakeArrow = true
                        grantsArrowBonus = true
                    }
                }
            }

            // Final destination capture, safe square, and blockade/joint evaluation
            var formsBlockade = false
            var landsOnSafe = true
            let movingIds = Set([pawn.id, jointPartner].compactMap { $0 })

            if case .outerTrack(let destOffset) = destination {
                let destGlobal = BoardMath.globalTrackIndex(for: seat, offsetFromStart: destOffset)
                landsOnSafe = BoardMath.isSafeGlobalIndex(destGlobal)
                if !landsOnSafe {
                    let destCaptured = capturableEnemyPawnIds(
                        atGlobal: destGlobal,
                        bySeat: seat,
                        excludingPawnIds: movingIds,
                        in: state
                    )
                    if didTakeArrow {
                        headCaptured = destCaptured
                    } else {
                        headCaptured = destCaptured
                    }

                    if state.config.variant == .master {
                        let friendlyOnDest = state.pawns.filter {
                            !movingIds.contains($0.id) && $0.seat == seat && $0.globalTrackIndex == destGlobal
                        }.count
                        // Authentic Joint Token stays paired unless landing on safe/home; a single pawn joining a single friendly forms a new Joint Token.
                        if state.config.usesAuthenticJointTokens {
                            formsBlockade = (!isJointMove && friendlyOnDest == 1)
                        } else {
                            formsBlockade = (friendlyOnDest >= 1)
                        }
                    }
                }
            }

            // Combine unique tail + head captures preserving order
            var captured: [Int] = []
            for cid in tailCaptured + headCaptured where !captured.contains(cid) {
                captured.append(cid)
            }

            let splitsBlockade: Bool
            if state.config.variant == .master {
                if state.config.usesAuthenticJointTokens {
                    // Authentic Joint Token auto-splits when landing on a Safe square or entering Home Stretch / Finished.
                    splitsBlockade = isJointMove && (landsOnSafe || destination.isInHomeStretch || destination.isFinished)
                } else if let startGlobal = BoardMath.globalTrackIndex(for: seat, location: pawn.location),
                          !BoardMath.isSafeGlobalIndex(startGlobal) {
                    let sameSeatCountAtOrigin = state.pawns.filter {
                        $0.seat == seat && $0.globalTrackIndex == startGlobal
                    }.count
                    splitsBlockade = (sameSeatCountAtOrigin >= 2)
                } else {
                    splitsBlockade = false
                }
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
                tailCapturedPawnIds: didTakeArrow ? tailCaptured : [],
                headCapturedPawnIds: didTakeArrow ? headCaptured : [],
                jointPartnerPawnId: jointPartner,
                formsBlockade: formsBlockade,
                splitsBlockade: splitsBlockade,
                landsOnSafeSquare: landsOnSafe,
                didTakeArrowShortcut: didTakeArrow,
                grantsArrowBonusRoll: grantsArrowBonus
            )
        }
    }

    private static func capturableEnemyPawnIds(
        atGlobal globalIdx: Int,
        bySeat moverSeat: Seat,
        excludingPawnIds: Set<Int>,
        in state: MatchState
    ) -> [Int] {
        guard !BoardMath.isSafeGlobalIndex(globalIdx) else { return [] }
        var ids: [Int] = []
        for other in state.pawns where !excludingPawnIds.contains(other.id) {
            guard other.globalTrackIndex == globalIdx else { continue }
            guard !state.areAllies(other.seat, moverSeat) else { continue }
            // Blitz rule (`LS_BLITZ_RULES6`): 2+ same-color enemy tokens stacked on the same box are safe from capture!
            if isProtectedByBlitzSafeStack(other, in: state) {
                continue
            }
            ids.append(other.id)
        }
        return ids
    }

    public static func singleDistinctMove(from moves: [LegalMove]) -> LegalMove? {
        guard let first = moves.first else { return nil }
        if moves.count == 1 { return first }
        let allSameOrigin = moves.allSatisfy { $0.fromLocation == first.fromLocation && $0.toLocation == first.toLocation }
        return allSameOrigin ? first : nil
    }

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

    /// Deterministic 8-Minute Timed Tournament tiebreaker:
    /// 1) Finished Crowns -> 2) Most Captures -> 3) Closest Total Distance to Home -> 4) Seat Index.
    public static func resolveTimedTournamentWinner(in state: MatchState) -> MatchWinner {
        if state.config.playMode == .teamUp2v2 {
            let team0Score = teamTimedScore(teamIndex: 0, in: state)
            let team1Score = teamTimedScore(teamIndex: 1, in: state)
            return team0Score >= team1Score ? .team(0) : .team(1)
        }
        return .seat(state.podiumRanking.first ?? state.activeSeat)
    }

    private static func teamTimedScore(teamIndex: Int, in state: MatchState) -> (Int, Int, Int) {
        let seats = state.config.activeSeats.filter { $0.teamIndex == teamIndex }
        let crowns = seats.reduce(0) { $0 + state.finishedCount(for: $1) }
        let captures = seats.reduce(0) { $0 + (state.capturesBySeat[$1] ?? 0) }
        let steps = seats.reduce(0) { acc, s in
            acc + state.pawns(for: s).reduce(0) { $0 + max(0, $1.canonicalStep) }
        }
        return (crowns, captures, steps)
    }
}
