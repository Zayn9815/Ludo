import Foundation

public struct BoardThreatSummary: Sendable, Equatable {
    public let exposedChasedPawnIds: Set<Int>
    public let exposedVeteranPawnIds: Set<Int>
    public let hasAnyEnemyAheadInSix: Bool
    public let hasAnySteppingIntoDanger: Bool
    public let hasAnyHomeStretchEntryMove: Bool
    public let isCalmTurn: Bool

    public init(
        exposedChasedPawnIds: Set<Int>,
        exposedVeteranPawnIds: Set<Int>,
        hasAnyEnemyAheadInSix: Bool,
        hasAnySteppingIntoDanger: Bool,
        hasAnyHomeStretchEntryMove: Bool,
        isCalmTurn: Bool
    ) {
        self.exposedChasedPawnIds = exposedChasedPawnIds
        self.exposedVeteranPawnIds = exposedVeteranPawnIds
        self.hasAnyEnemyAheadInSix = hasAnyEnemyAheadInSix
        self.hasAnySteppingIntoDanger = hasAnySteppingIntoDanger
        self.hasAnyHomeStretchEntryMove = hasAnyHomeStretchEntryMove
        self.isCalmTurn = isCalmTurn
    }
}

/// Evaluates Ludo moves and candidate dice faces (`1...6`) strictly from the active roller's perspective
/// on a `[-100, +100]` scale (positive = beneficial to roller, negative = harmful to roller).
public enum TwoTurnEvaluator {
    /// Checks whether an enemy pawn can legally capture a pawn of `defenderSeat` sitting at `globalIndex`
    /// on the enemy's next turn (1...6 squares behind, respecting Master Mode Twin Blockades and 8 Safe Squares).
    public static func threateningEnemies(
        forDefender seat: Seat,
        atGlobalIndex globalIndex: Int,
        in state: MatchState
    ) -> [PawnState] {
        guard !BoardMath.isSafeGlobalIndex(globalIndex) else { return [] }

        var threats: [PawnState] = []
        for enemy in state.pawns {
            guard !state.areAllies(enemy.seat, seat) else { continue }
            guard case .outerTrack(let enemyOffset) = enemy.location else { continue }
            guard let enemyGlobal = enemy.globalTrackIndex else { continue }

            let dist = BoardMath.clockwiseDistance(from: enemyGlobal, to: globalIndex)
            guard (1...6).contains(dist) else { continue }

            // Check that the enemy wouldn't turn into their own Home Stretch BEFORE reaching `globalIndex`
            // (unless Quick Capture-Gate forces them to loop around the outer track).
            let enemyCanEnterHome = state.canEnterHomeStretch(for: enemy.seat)
            if enemyCanEnterHome && enemyOffset <= 50 && (enemyOffset + dist) > 50 {
                continue
            }

            // Respect Master Mode blockades along the enemy's path to `globalIndex`.
            var blocked = false
            if state.config.variant == .master {
                for stepDelta in 1...dist {
                    let midOffset = (enemyOffset + stepDelta) % BoardMath.outerTrackCount
                    let midGlobal = BoardMath.globalTrackIndex(for: enemy.seat, offsetFromStart: midOffset)
                    if let owner = RuleEngine.blockadeOwner(at: midGlobal, in: state),
                       !state.areAllies(owner, enemy.seat) {
                        blocked = true
                        break
                    }
                }
            }
            if !blocked {
                threats.append(enemy)
            }
        }
        return threats
    }

    /// Checks whether an enemy pawn or enemy blockade sits 1...6 squares ahead of `pawn`.
    public static func hasEnemyOrBlockadeAhead(of pawn: PawnState, in state: MatchState) -> Bool {
        guard case .outerTrack(let offset) = pawn.location else { return false }
        let canEnterHome = state.canEnterHomeStretch(for: pawn.seat)

        for delta in 1...6 {
            if canEnterHome && offset <= 50 && (offset + delta) > 50 {
                break
            }
            let aheadOffset = (offset + delta) % BoardMath.outerTrackCount
            let aheadGlobal = BoardMath.globalTrackIndex(for: pawn.seat, offsetFromStart: aheadOffset)

            // Enemy blockade ahead?
            if let owner = RuleEngine.blockadeOwner(at: aheadGlobal, in: state),
               !state.areAllies(owner, pawn.seat) {
                return true
            }
            // Enemy pawn ahead?
            let hasEnemyPawn = state.pawns.contains { other in
                !state.areAllies(other.seat, pawn.seat) && other.globalTrackIndex == aheadGlobal
            }
            if hasEnemyPawn {
                return true
            }
        }
        return false
    }

    /// Computes board danger & tactical state for `controlledSeat` before rolling.
    public static func analyzeThreats(for seat: Seat, in state: MatchState) -> BoardThreatSummary {
        let myPawns = state.pawns(for: seat)
        var chasedIds: Set<Int> = []
        var exposedVeterans: Set<Int> = []
        var enemyAhead = false
        var steppingIntoDanger = false
        var homeEntry = false
        var anyCaptureOrHome = false

        for pawn in myPawns {
            if let g = pawn.globalTrackIndex, !BoardMath.isSafeGlobalIndex(g) {
                let threats = threateningEnemies(forDefender: seat, atGlobalIndex: g, in: state)
                if !threats.isEmpty {
                    chasedIds.insert(pawn.id)
                }
                if pawn.canonicalStep >= 30 {
                    exposedVeterans.insert(pawn.id)
                }
            }
            if hasEnemyOrBlockadeAhead(of: pawn, in: state) {
                enemyAhead = true
            }
        }

        // Check rolls 1...6 for stepping into danger, captures, or Home Stretch entry
        for face in 1...6 {
            let moves = RuleEngine.legalMoves(for: seat, roll: face, in: state)
            for move in moves {
                if move.isCapture || move.reachesHome {
                    anyCaptureOrHome = true
                }
                if !move.fromLocation.isInHomeStretch && (move.toLocation.isInHomeStretch || move.toLocation.isFinished) {
                    homeEntry = true
                }
                if case .outerTrack(let destOffset) = move.toLocation {
                    let destGlobal = BoardMath.globalTrackIndex(for: seat, offsetFromStart: destOffset)
                    if !BoardMath.isSafeGlobalIndex(destGlobal) {
                        var simulated = state
                        if let idx = simulated.pawns.firstIndex(where: { $0.id == move.pawnId }) {
                            simulated.pawns[idx].location = move.toLocation
                        }
                        for capId in move.capturedPawnIds {
                            if let idx = simulated.pawns.firstIndex(where: { $0.id == capId }) {
                                simulated.pawns[idx].location = .base
                            }
                        }
                        let nextThreats = threateningEnemies(forDefender: seat, atGlobalIndex: destGlobal, in: simulated)
                        if !nextThreats.isEmpty {
                            steppingIntoDanger = true
                        }
                    }
                }
            }
        }

        let pawnsOnBoard = myPawns.filter { !$0.location.isInBase && !$0.location.isFinished }.count
        let isCalm = chasedIds.isEmpty && !anyCaptureOrHome && !homeEntry && pawnsOnBoard > 0

        return BoardThreatSummary(
            exposedChasedPawnIds: chasedIds,
            exposedVeteranPawnIds: exposedVeterans,
            hasAnyEnemyAheadInSix: enemyAhead,
            hasAnySteppingIntoDanger: steppingIntoDanger,
            hasAnyHomeStretchEntryMove: homeEntry,
            isCalmTurn: isCalm
        )
    }

    /// Scores a single legal move from the active roller's POV in `[-100, +100]` using 2-turn lookahead.
    public static func scoreMove(
        _ move: LegalMove,
        in state: MatchState,
        enemyInFrontMode: EnemyInFrontMode,
        allowDecoySacrifice: Bool,
        lessFavorableOptions: LessFavorableOptions? = nil
    ) -> Double {
        let seat = move.seat
        var score: Double = 0.0

        // Simulate post-move board state for Turn-2 lookahead.
        var after = state
        if let idx = after.pawns.firstIndex(where: { $0.id == move.pawnId }) {
            after.pawns[idx].location = move.toLocation
        }
        var maxCapturedVictimStep = 0
        for capId in move.capturedPawnIds {
            if let idx = after.pawns.firstIndex(where: { $0.id == capId }) {
                maxCapturedVictimStep = max(maxCapturedVictimStep, after.pawns[idx].canonicalStep)
                after.pawns[idx].location = .base
            }
        }

        let startStep = move.fromLocation.canonicalStep
        let endStep = move.toLocation.canonicalStep

        // Was this pawn currently chased on an unsafe square before moving?
        let threatsBefore: [PawnState]
        if let gBefore = BoardMath.globalTrackIndex(for: seat, location: move.fromLocation),
           !BoardMath.isSafeGlobalIndex(gBefore) {
            threatsBefore = threateningEnemies(forDefender: seat, atGlobalIndex: gBefore, in: state)
        } else {
            threatsBefore = []
        }

        // Turn-2 danger after moving
        let threatsAfter: [PawnState]
        var formsSafeBlockadeAfter = false
        if let gAfter = BoardMath.globalTrackIndex(for: seat, location: move.toLocation),
           !BoardMath.isSafeGlobalIndex(gAfter) {
            if after.config.variant == .master,
               let owner = RuleEngine.blockadeOwner(at: gAfter, in: after),
               owner == seat {
                // Own Master Twin Blockade protects against capture
                formsSafeBlockadeAfter = true
                threatsAfter = []
            } else {
                threatsAfter = threateningEnemies(forDefender: seat, atGlobalIndex: gAfter, in: after)
            }
        } else {
            threatsAfter = []
        }

        // 1. Immediate gains
        if move.reachesHome {
            score += 72.0
            let willWin = (after.finishedCount(for: seat) >= after.config.variant.pawnsRequiredToWin)
            if willWin {
                score += 24.0
            }
            if let lf = lessFavorableOptions, lf.delayExactHomeEntry {
                // Higher positive score -> lower probability under negative beta for Less Favorable.
                score += 18.0
            }
        }

        if move.isCapture {
            score += 54.0 + min(18.0, Double(maxCapturedVictimStep) * 0.4)
            if state.config.enforcesCaptureGate && state.captureCountForGate(seat: seat) == 0 {
                // Unlocking the Quick/Master Capture Gate is massive
                score += 26.0
            }
            if enemyInFrontMode == .smartSnipe {
                // Boost snipe ONLY when Turn-2 lookahead confirms we won't get immediately revenge-killed.
                if threatsAfter.isEmpty {
                    score += 26.0
                } else {
                    score -= 10.0
                }
            }
        }

        // Arrow Mode cross-arm +10 shortcut jump
        if move.didTakeArrowShortcut {
            score += 20.0
        }

        // Entering private Home Stretch (`51...55`) from outer track
        if !move.fromLocation.isInHomeStretch && move.toLocation.isInHomeStretch {
            score += 44.0
        }

        // Exiting Base Yard (`-1 -> 0` on a 6)
        if move.exitsBase {
            let activeOnBoard = state.pawns(for: seat).filter { !$0.location.isInBase && !$0.location.isFinished }.count
            score += (activeOnBoard == 0) ? 54.0 : 32.0
        }

        // Landing on a Safe Square (Star or Start)
        if move.landsOnSafeSquare && !move.exitsBase && !move.toLocation.isInHomeStretch && !move.toLocation.isFinished {
            score += threatsBefore.isEmpty ? 18.0 : 34.0
        }

        // Escaping active chase
        if !threatsBefore.isEmpty && threatsAfter.isEmpty {
            let investmentBonus = Double(max(0, startStep)) * 0.55
            score += 34.0 + min(26.0, investmentBonus)
        }

        // Master Mode Twin Blockade formation
        if move.formsBlockade && formsSafeBlockadeAfter {
            score += 24.0
        }

        // Safe Leapfrog mode: jumping past an enemy pawn/blockade ahead onto a safe/unthreatened square
        if enemyInFrontMode == .safeLeapfrog && !move.isCapture && threatsAfter.isEmpty {
            if let originPawn = state.pawn(id: move.pawnId),
               hasEnemyOrBlockadeAhead(of: originPawn, in: state),
               let gBefore = BoardMath.globalTrackIndex(for: seat, location: move.fromLocation),
               let gAfter = BoardMath.globalTrackIndex(for: seat, location: move.toLocation) {
                let jumpedDistance = BoardMath.clockwiseDistance(from: gBefore, to: gAfter)
                let passedEnemy = state.pawns.contains { other in
                    guard !state.areAllies(other.seat, seat), let eg = other.globalTrackIndex else { return false }
                    let d = BoardMath.clockwiseDistance(from: gBefore, to: eg)
                    return d > 0 && d < jumpedDistance
                }
                if passedEnemy {
                    score += 24.0
                }
            }
        }

        // Forward progress reward
        if endStep > startStep && !move.exitsBase {
            score += Double(endStep - startStep) * 1.8
        }

        // 2. Turn-2 Lookahead Danger Penalties
        let isCheapEarlyDecoy = allowDecoySacrifice && (1...8).contains(max(startStep, endStep))
        if !threatsAfter.isEmpty {
            let threatMultiplier = min(1.6, 1.0 + Double(threatsAfter.count - 1) * 0.35)
            let investmentLoss = 16.0 + Double(max(0, endStep)) * 0.95
            var dangerPenalty = min(68.0, investmentLoss * threatMultiplier)

            if isCheapEarlyDecoy {
                // Ease off protecting a cheap early pawn while veterans are safe so an occasional capture looks natural.
                dangerPenalty *= 0.25
            }
            score -= dangerPenalty

            // Less Favorable option: parking 2-4 squares ahead of an enemy
            if let lf = lessFavorableOptions, lf.parkInEnemyRange,
               let gAfter = BoardMath.globalTrackIndex(for: seat, location: move.toLocation) {
                let inPrimeRange = threatsAfter.contains { enemy in
                    guard let eg = enemy.globalTrackIndex else { return false }
                    let d = BoardMath.clockwiseDistance(from: eg, to: gAfter)
                    return (2...4).contains(d)
                }
                if inPrimeRange {
                    score -= 14.0
                }
            }
        }

        // Leaving a Safe Star into danger
        if let gBefore = BoardMath.globalTrackIndex(for: seat, location: move.fromLocation),
           BoardMath.isStarGlobalIndex(gBefore),
           !threatsAfter.isEmpty {
            score -= 22.0
            if let lf = lessFavorableOptions, lf.splitSafeStarsAndBlockades {
                score -= 18.0
            }
        }

        // Splitting a Master Twin Blockade when chased
        if move.splitsBlockade,
           let gBefore = BoardMath.globalTrackIndex(for: seat, location: move.fromLocation) {
            let remainingThreats = threateningEnemies(forDefender: seat, atGlobalIndex: gBefore, in: after)
            if !remainingThreats.isEmpty {
                score -= 26.0
                if let lf = lessFavorableOptions, lf.splitSafeStarsAndBlockades {
                    score -= 18.0
                }
            }
        }

        return max(-100.0, min(100.0, score))
    }

    /// Evaluates all 6 candidate faces (`1...6`) from the active roller's POV (`[-100, +100]`),
    /// accounting for any already-banked `pendingRolls` (`[6]` or `[6, 6]`) so two-die synergy (`6` exit + `X` advance/capture) is scored accurately.
    public static func scoreAllFaces(
        for state: MatchState,
        enemyInFrontMode: EnemyInFrontMode,
        allowDecoySacrifice: Bool,
        lessFavorableOptions: LessFavorableOptions? = nil
    ) -> [Double] {
        let evaluationStates = projectedBoardStatesForPendingSixes(
            from: state,
            enemyInFrontMode: enemyInFrontMode
        )

        var scores = Array(repeating: 0.0, count: 6)
        var targetBestFaces: Set<Int> = []

        for face in 1...6 {
            // Triple-6 forfeit penalty
            if state.consecutiveSixesCount >= 2 && face == 6 {
                scores[5] = -48.0
                continue
            }

            var bestAcrossProjections: Double?
            var hitsKeyTarget = false

            for evalState in evaluationStates {
                let controlledSeat = evalState.controlledSeatForCurrentTurn()
                let moves = RuleEngine.legalMoves(for: controlledSeat, roll: face, in: evalState)
                guard !moves.isEmpty else { continue }

                for move in moves {
                    var moveScore = scoreMove(
                        move,
                        in: evalState,
                        enemyInFrontMode: enemyInFrontMode,
                        allowDecoySacrifice: allowDecoySacrifice,
                        lessFavorableOptions: lessFavorableOptions
                    )
                    // Bonus roll value for rolling 6 (when not 3rd six)
                    if face == 6 && state.consecutiveSixesCount < 2 {
                        moveScore += 10.0
                    }
                    if move.isCapture || move.reachesHome || move.landsOnSafeSquare || move.didTakeArrowShortcut {
                        hitsKeyTarget = true
                    }
                    if let currentBest = bestAcrossProjections {
                        bestAcrossProjections = max(currentBest, moveScore)
                    } else {
                        bestAcrossProjections = moveScore
                    }
                }
            }

            if let bestMoveScore = bestAcrossProjections {
                if hitsKeyTarget {
                    targetBestFaces.insert(face)
                }
                scores[face - 1] = max(-100.0, min(100.0, bestMoveScore))
            } else {
                let controlledSeat = state.controlledSeatForCurrentTurn()
                let allInBase = state.pawns(for: controlledSeat).allSatisfy { $0.location.isInBase }
                scores[face - 1] = allInBase ? -18.0 : -35.0
            }
        }

        // Less Favorable option: near-miss 1-square overshoots past a Star/Capture/Home face into worse squares.
        if let lf = lessFavorableOptions, lf.nearMissOvershoots {
            for targetFace in targetBestFaces where targetFace < 6 {
                let overshootFace = targetFace + 1
                if !targetBestFaces.contains(overshootFace) && scores[overshootFace - 1] < scores[targetFace - 1] {
                    scores[overshootFace - 1] = max(-100.0, scores[overshootFace - 1] - 14.0)
                }
            }
        }

        return scores
    }

    /// Builds `[state]` plus simulated post-`pendingRolls` board states when `[6]` or `[6, 6]` are already banked in the tray.
    private static func projectedBoardStatesForPendingSixes(
        from state: MatchState,
        enemyInFrontMode: EnemyInFrontMode
    ) -> [MatchState] {
        guard !state.pendingRolls.isEmpty else { return [state] }
        var states: [MatchState] = [state]
        var cursor = state

        for queuedDie in state.pendingRolls {
            let controlled = cursor.controlledSeatForCurrentTurn()
            let moves = RuleEngine.legalMoves(for: controlled, roll: queuedDie, in: cursor)
            guard let best = BotAI.chooseBestMove(from: moves, in: cursor, enemyInFrontMode: enemyInFrontMode) else {
                break
            }
            var next = cursor
            if let idx = next.pawns.firstIndex(where: { $0.id == best.pawnId }) {
                next.pawns[idx].location = best.toLocation
            }
            for capId in best.capturedPawnIds {
                if let idx = next.pawns.firstIndex(where: { $0.id == capId }) {
                    next.pawns[idx].location = .base
                }
            }
            if best.isCapture {
                next.capturesBySeat[state.activeSeat, default: 0] += best.capturedPawnIds.count
            }
            states.append(next)
            cursor = next
        }
        return states
    }
}
