import Foundation

public struct LegalMove: Codable, Sendable, Hashable, Identifiable {
    public let pawnId: Int
    public let seat: Seat
    public let fromLocation: PawnLocation
    public let toLocation: PawnLocation
    /// Ordered step-by-step path locations for tile-by-tile hop animation.
    public let path: [PawnLocation]
    /// Enemy pawn IDs captured on landing.
    public let capturedPawnIds: [Int]
    /// True when landing forms a Master Mode Twin Blockade (`>= 2` same-seat pawns on non-Safe square).
    public let formsBlockade: Bool
    /// True when leaving an existing Master Mode Twin Blockade.
    public let splitsBlockade: Bool
    /// True when entering a Safe Square (`0, 8, 13, 21, 26, 34, 39, 47`).
    public let landsOnSafeSquare: Bool

    public var id: Int { pawnId }
    public var isCapture: Bool { !capturedPawnIds.isEmpty }
    public var reachesHome: Bool { toLocation.isFinished }
    public var exitsBase: Bool { fromLocation.isInBase && !toLocation.isInBase }

    public init(
        pawnId: Int,
        seat: Seat,
        fromLocation: PawnLocation,
        toLocation: PawnLocation,
        path: [PawnLocation],
        capturedPawnIds: [Int],
        formsBlockade: Bool,
        splitsBlockade: Bool,
        landsOnSafeSquare: Bool
    ) {
        self.pawnId = pawnId
        self.seat = seat
        self.fromLocation = fromLocation
        self.toLocation = toLocation
        self.path = path
        self.capturedPawnIds = capturedPawnIds
        self.formsBlockade = formsBlockade
        self.splitsBlockade = splitsBlockade
        self.landsOnSafeSquare = landsOnSafeSquare
    }
}

public enum RollEvaluation: Sendable, Equatable {
    case tripleSixForfeit
    case noLegalMoves
    case moves([LegalMove])
}

/// Pure, deterministic Ludo Star rule evaluator for Classic, Quick (with optional Capture Gate),
/// Master (Twin Blockades + Mandatory Capture), 1v1, Pass & Play, and 2v2 Team Up.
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

    /// Evaluates a rolled face (`1...6`) for `state.activeSeat` (or their 2v2 partner on rollover).
    public static func evaluateRoll(_ roll: Int, in state: MatchState) -> RollEvaluation {
        guard (1...6).contains(roll), state.turnPhase != .matchFinished else {
            return .noLegalMoves
        }

        // Three consecutive 6s immediately forfeit the 3rd move and pass the turn.
        if state.consecutiveSixesCount >= 2 && roll == 6 {
            return .tripleSixForfeit
        }

        let controlledSeat = state.controlledSeatForCurrentTurn()
        let moves = legalMoves(for: controlledSeat, roll: roll, in: state)
        if moves.isEmpty {
            return .noLegalMoves
        }
        return .moves(moves)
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
                fromLocation: .base,
                toLocation: dest,
                path: [dest],
                capturedPawnIds: [],
                formsBlockade: false,
                splitsBlockade: false,
                landsOnSafeSquare: true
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
                fromLocation: pawn.location,
                toLocation: destination,
                path: path,
                capturedPawnIds: [],
                formsBlockade: false,
                splitsBlockade: false,
                landsOnSafeSquare: true
            )

        case .outerTrack(let startOffsetFromSeat):
            let canEnterHome = state.canEnterHomeStretch(for: seat)
            var path: [PawnLocation] = []
            path.reserveCapacity(roll)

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

            guard let destination = path.last else { return nil }

            // Check capture, Safe Square, and blockade formation/splitting on landing.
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
                fromLocation: pawn.location,
                toLocation: destination,
                path: path,
                capturedPawnIds: captured,
                formsBlockade: formsBlockade,
                splitsBlockade: splitsBlockade,
                landsOnSafeSquare: landsOnSafe
            )
        }
    }

    /// Returns the sole move if Smart Auto-Move should automatically execute without asking the user.
    /// True when only 1 soldier can legally move, or when all legal moves start from identical base/board locations.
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
