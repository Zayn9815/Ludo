import Foundation
import Observation
import QuartzCore
import LudoCore

/// Narrow `@Observable` leaf model for high-frequency corner countdown pie-wipe updates (60/120fps).
@MainActor
@Observable
final class TurnTimerModel {
    var progress: Double = 1.0 // 1.0 -> 0.0
    var remainingSeconds: Int = 0
    var isActive: Bool = false
    var activeSeat: Seat = .red

    func reset(for seat: Seat, durationSeconds: Int?) {
        activeSeat = seat
        if let durationSeconds, durationSeconds > 0 {
            remainingSeconds = durationSeconds
            progress = 1.0
            isActive = true
        } else {
            remainingSeconds = 0
            progress = 1.0
            isActive = false
        }
    }

    func clear() {
        isActive = false
        progress = 1.0
        remainingSeconds = 0
    }
}

/// Complete live match coordinator bridging `LudoCore`, RealityKit 3D Board & Corner Dice Pod,
/// `AudioHapticsEngine`, `AppLogger` telemetry, JSON autosave, countdown timers, and Fast-Tap Stage 1 capture.
@MainActor
@Observable
final class MatchViewModel {
    private(set) var matchState: MatchState
    private(set) var legalMoves: [LegalMove] = []
    private(set) var statusBanner: String?
    private(set) var isAnimatingMove: Bool = false
    private(set) var isDiceRolling: Bool = false
    private(set) var isStage1WindowOpen: Bool = false
    private(set) var riskGateStatus: RiskGateStatus = .disarmed

    /// Last rolled face per seat for Ludo Star's dimmed inactive corner speech pods (`IMG_1410.png`).
    private(set) var lastRollBySeat: [Seat: Int] = [:]
    /// Sequence of rolls made during the active seat's current turn chain (`IMG_1409`, `IMG_1411` mini dice strip).
    private(set) var currentTurnRolls: [Int] = []
    /// True when the active player is waiting to roll so the pod displays Ludo Star's Crown ready block (`IMG_1406`, `IMG_1410`).
    private(set) var showIdleCrownInActivePod: Bool = true

    let timerModel = TurnTimerModel()
    let boardController = BoardSceneController()
    let diceAnimator = DiceRollPhysicsAnimator()

    private let settings: SettingsStore
    private let audio: AudioHapticsEngine
    private var systemRNG = SystemRandomNumberGenerator()

    private var activeFastTapSession: FastTapSession?
    private var activeRollUsedManualTap: Bool = false

    private var timerTask: Task<Void, Never>?
    private var botTask: Task<Void, Never>?
    private var bannerTask: Task<Void, Never>?
    private var isPaused: Bool = false
    private var remainingTimerDuration: Double = 0
    private var trackedTurnSeat: Seat

    var isStage1Rolling: Bool {
        isStage1WindowOpen && diceAnimator.phase == .stage1Rolling
    }

    var canHumanRollNow: Bool {
        guard !isPaused, !isDiceRolling, !isAnimatingMove else { return false }
        guard matchState.turnPhase == .awaitingRoll else { return false }
        return matchState.config.seatConfig(for: matchState.activeSeat)?.controller == .human
    }

    var shouldShowRiskMicroTellDot: Bool {
        let cfg = settings.directorConfig
        return cfg.fastTapMode == .psychologicalRiskGated
            && cfg.riskGateTriggers.riskArmedMicroTell
            && !cfg.riskGateTriggers.microTellUsesHaptic
            && riskGateStatus.isArmed
            && matchState.turnPhase == .awaitingRoll
            && matchState.config.seatConfig(for: matchState.activeSeat)?.controller == .human
    }

    init(initialState: MatchState, settings: SettingsStore, audio: AudioHapticsEngine) {
        self.matchState = initialState
        self.settings = settings
        self.audio = audio
        self.trackedTurnSeat = initialState.activeSeat

        diceAnimator.onPhysicalBounce = { [weak self] bounceIdx, intensity in
            guard let self else { return }
            self.audio.playDiceBounce(
                surface: self.settings.cosmetics.board.surfaceAcoustic,
                bounceIndex: bounceIdx,
                intensity: intensity
            )
        }

        diceAnimator.onLockWindowReached = { [weak self] in
            self?.resolveLockedDiceFace() ?? 6
        }

        diceAnimator.onRollCompleted = { [weak self] face in
            self?.handleRollSettled(face: face)
        }

        if initialState.turnPhase == .awaitingMove, let roll = initialState.pendingRoll {
            showIdleCrownInActivePod = false
            lastRollBySeat[initialState.activeSeat] = roll
            currentTurnRolls = [roll]
            diceAnimator.setRestingFace(roll)
            if case .moves(let moves) = RuleEngine.evaluateRoll(roll, in: initialState) {
                legalMoves = moves
                boardController.updateMoveHighlights(legalMoves: moves)
            }
        } else {
            showIdleCrownInActivePod = true
            diceAnimator.setRestingFace(6)
        }

        AppLogger.shared.game(
            "MatchInit",
            "Match active (\(initialState.config.variant.title), \(initialState.config.playMode.title), \(initialState.config.activeSeats.count)P)",
            details: "Turn \(initialState.turnNumber), ActiveSeat: \(initialState.activeSeat.defaultName)"
        )

        prepareCurrentTurn()
    }

    func setPaused(_ paused: Bool) {
        guard isPaused != paused else { return }
        isPaused = paused
        boardController.isPaused = paused

        if paused {
            timerTask?.cancel()
            botTask?.cancel()
            settings.saveMatchSnapshot(matchState)
        } else {
            evaluateRiskGateForTurn(fireMicroHaptic: false)
            if !isDiceRolling && !isAnimatingMove && matchState.turnPhase != .matchFinished {
                resumeCountdownOrBot()
            }
        }
    }

    func pauseForExit() {
        isPaused = true
        timerTask?.cancel()
        botTask?.cancel()
        bannerTask?.cancel()
        boardController.isPaused = true
    }

    func restartMatch() {
        timerTask?.cancel()
        botTask?.cancel()
        bannerTask?.cancel()
        let fresh = MatchState(config: matchState.config)
        matchState = fresh
        trackedTurnSeat = fresh.activeSeat
        lastRollBySeat.removeAll()
        currentTurnRolls.removeAll()
        showIdleCrownInActivePod = true
        legalMoves = []
        isAnimatingMove = false
        isDiceRolling = false
        isStage1WindowOpen = false
        activeFastTapSession = nil
        diceAnimator.setRestingFace(6)
        boardController.rebuildPawns(for: fresh, soldierTheme: settings.cosmetics.soldier)
        boardController.updateMoveHighlights(legalMoves: [])
        settings.saveMatchSnapshot(fresh)
        AppLogger.shared.game("MatchRestart", "Started fresh rematch")
        prepareCurrentTurn()
    }

    func clearSuspicionHeatOnFairReset() {
        SuspicionTracker.clearAllHeat(in: &matchState)
        evaluateRiskGateForTurn(fireMicroHaptic: false)
        settings.saveMatchSnapshot(matchState)
        AppLogger.shared.info("Settings", "Applied baseline profile reset")
    }

    // MARK: - Millisecond-Exact Touch-Down Input (`touchesBegan`)

    func handleDicePodTouchDown(atMs timestampMs: Double) {
        guard !isPaused else { return }

        if isStage1Rolling {
            activeFastTapSession?.registerTouchDown(surface: .dicePod, atMs: timestampMs)
            return
        }

        guard canHumanRollNow else { return }
        beginRoll(atMs: timestampMs, isHumanInitiated: true)
    }

    func handleStealthEdgeTouchDown(atMs timestampMs: Double) {
        guard !isPaused, isStage1Rolling else { return }
        activeFastTapSession?.registerTouchDown(surface: .stealthEdgeZone, atMs: timestampMs)
    }

    func handleTapPawn(_ pawnId: Int) {
        guard !isPaused, !isDiceRolling, !isAnimatingMove else { return }
        guard matchState.turnPhase == .awaitingMove else { return }
        guard matchState.config.seatConfig(for: matchState.activeSeat)?.controller == .human else { return }

        guard let move = legalMoves.first(where: { $0.pawnId == pawnId }) else { return }
        executeMove(move)
    }

    // MARK: - Core Turn & Dice Roll Loop

    private func prepareCurrentTurn() {
        guard matchState.turnPhase != .matchFinished else {
            timerModel.clear()
            return
        }

        if matchState.activeSeat != trackedTurnSeat {
            trackedTurnSeat = matchState.activeSeat
            currentTurnRolls.removeAll()
        }

        if matchState.turnPhase == .awaitingRoll {
            showIdleCrownInActivePod = true
        }

        evaluateRiskGateForTurn(fireMicroHaptic: true)

        if let seconds = matchState.config.turnTimer.seconds {
            remainingTimerDuration = Double(seconds)
            timerModel.reset(for: matchState.activeSeat, durationSeconds: seconds)
        } else {
            remainingTimerDuration = 0
            timerModel.reset(for: matchState.activeSeat, durationSeconds: nil)
        }

        resumeCountdownOrBot()
    }

    private func resumeCountdownOrBot() {
        guard !isPaused, matchState.turnPhase != .matchFinished else { return }
        let controller = matchState.config.seatConfig(for: matchState.activeSeat)?.controller ?? .human

        if controller == .bot {
            timerTask?.cancel()
            scheduleBotAction()
        } else {
            startTurnCountdownIfEnabled()
            if matchState.turnPhase == .awaitingMove,
               settings.smartAutoMove,
               let autoMove = RuleEngine.singleDistinctMove(from: legalMoves) {
                botTask?.cancel()
                botTask = Task { [weak self] in
                    try? await Task.sleep(for: .milliseconds(200))
                    guard let self, !Task.isCancelled, !self.isPaused else { return }
                    self.executeMove(autoMove)
                }
            }
        }
    }

    private func evaluateRiskGateForTurn(fireMicroHaptic: Bool) {
        let status = RiskGateEvaluator.evaluate(for: matchState, directorConfig: settings.directorConfig)
        riskGateStatus = status

        if fireMicroHaptic
            && status.isArmed
            && settings.directorConfig.fastTapMode == .psychologicalRiskGated
            && settings.directorConfig.riskGateTriggers.riskArmedMicroTell
            && settings.directorConfig.riskGateTriggers.microTellUsesHaptic
            && matchState.turnPhase == .awaitingRoll {
            audio.playRiskArmedMicroHaptic()
        }
    }

    private func beginRoll(atMs timestampMs: Double, isHumanInitiated: Bool) {
        timerTask?.cancel()
        botTask?.cancel()
        showIdleCrownInActivePod = false
        isDiceRolling = true
        isStage1WindowOpen = true
        activeRollUsedManualTap = false
        boardController.updateMoveHighlights(legalMoves: [])

        let director = settings.directorConfig
        let timing = director.tapTiming

        if isHumanInitiated {
            let riskStatus = RiskGateEvaluator.evaluate(for: matchState, directorConfig: director)
            riskGateStatus = riskStatus
            activeFastTapSession = FastTapSession(
                timing: timing,
                inputSurface: director.tapInputSurface,
                isArmed: riskStatus.isArmed,
                startTimeMs: timestampMs
            )
        } else {
            activeFastTapSession = nil
        }

        audio.playDiceShake()
        diceAnimator.startRoll(timing: timing)
    }

    private func resolveLockedDiceFace() -> Int {
        isStage1WindowOpen = false
        let director = settings.directorConfig
        let resolution = activeFastTapSession?.resolveAtLock() ?? .normalRoll
        activeFastTapSession = nil

        if case .forcedFace(let forced) = resolution {
            activeRollUsedManualTap = true
            PsychologicalDiceBrain.recordManualTapRoll(
                face: forced,
                for: &matchState,
                directorConfig: director
            )
            return forced
        } else {
            activeRollUsedManualTap = false
            let result = PsychologicalDiceBrain.rollFace(
                for: &matchState,
                directorConfig: director,
                using: &systemRNG
            )
            return result.face
        }
    }

    private func handleRollSettled(face: Int) {
        isDiceRolling = false
        isStage1WindowOpen = false

        let rollingSeat = matchState.activeSeat
        lastRollBySeat[rollingSeat] = face
        currentTurnRolls.append(face)

        let transition = MatchReducer.applyRoll(face, to: matchState)
        matchState = transition.updatedState
        settings.saveMatchSnapshot(matchState)

        switch transition.evaluation {
        case .tripleSixForfeit:
            AppLogger.shared.game("Roll", "\(rollingSeat.defaultName) rolled 6 (Triple-6 Forfeit)")
            legalMoves = []
            boardController.updateMoveHighlights(legalMoves: [])
            audio.playTripleSixFizzle()
            boardController.triggerBoardShake(intensity: 0.014, duration: 0.30)
            showBanner("Three 6s — Turn Forfeited")
            schedulePostNoticeNextTurn(delayMs: 560)

        case .noLegalMoves:
            AppLogger.shared.game("Roll", "\(rollingSeat.defaultName) rolled \(face) (No Legal Moves)")
            legalMoves = []
            boardController.updateMoveHighlights(legalMoves: [])
            audio.playBlockedShake()
            boardController.triggerBoardShake(intensity: 0.010, duration: 0.24)
            schedulePostNoticeNextTurn(delayMs: 460)

        case .moves(let moves):
            AppLogger.shared.game("Roll", "\(rollingSeat.defaultName) rolled \(face) (\(moves.count) legal moves)")
            legalMoves = moves
            let isHuman = matchState.config.seatConfig(for: matchState.activeSeat)?.controller == .human

            if !isHuman {
                boardController.updateMoveHighlights(legalMoves: [])
                scheduleBotAction()
            } else if settings.smartAutoMove, let autoMove = RuleEngine.singleDistinctMove(from: moves) {
                boardController.updateMoveHighlights(legalMoves: [autoMove], previewedMove: autoMove)
                botTask?.cancel()
                botTask = Task { [weak self] in
                    try? await Task.sleep(for: .milliseconds(190))
                    guard let self, !Task.isCancelled, !self.isPaused else { return }
                    self.executeMove(autoMove)
                }
            } else {
                boardController.updateMoveHighlights(legalMoves: moves)
                startTurnCountdownIfEnabled()
            }
        }
    }

    private func executeMove(_ move: LegalMove) {
        timerTask?.cancel()
        botTask?.cancel()
        isAnimatingMove = true
        legalMoves = []
        boardController.updateMoveHighlights(legalMoves: [])

        let movingPawnSlot = matchState.pawn(id: move.pawnId)?.slotIndex ?? 0
        let hopDuration = settings.gameSpeed.pawnHopSeconds
        let transition = MatchReducer.applyMove(move, to: matchState)

        AppLogger.shared.game(
            "Move",
            "\(move.seat.defaultName) pawn #\(movingPawnSlot + 1) -> step \(move.toLocation.canonicalStep)",
            details: "PathSteps=\(move.path.count), Capture=\(move.isCapture), Blockade=\(move.formsBlockade)"
        )

        boardController.animatePawnHop(
            pawnId: move.pawnId,
            seat: move.seat,
            slotIndex: movingPawnSlot,
            fromLocation: move.fromLocation,
            path: move.path,
            stepDuration: hopDuration,
            isCaptureZip: false,
            onStep: { [weak self] stepIdx in
                self?.audio.playPawnHop(stepIndex: stepIdx)
            },
            onComplete: { [weak self] in
                guard let self else { return }
                self.finishMoveAfterForwardHops(transition: transition)
            }
        )
    }

    private func finishMoveAfterForwardHops(transition: MoveTransitionResult) {
        let move = transition.move
        let previousState = matchState
        matchState = transition.updatedState
        settings.saveMatchSnapshot(matchState)

        if move.formsBlockade {
            audio.playBlockadeClink()
            showBanner("Twin Blockade Formed")
        } else if move.reachesHome {
            audio.playHomeFanfare()
            showBanner("Crown Reached — Bonus Roll")
        } else if move.landsOnSafeSquare && !move.exitsBase && !move.toLocation.isInHomeStretch {
            audio.playSafeStarChime()
        }

        if move.isCapture, let firstCapturedId = move.capturedPawnIds.first,
           let victimBefore = previousState.pawn(id: firstCapturedId),
           let zipPath = transition.capturedPaths[firstCapturedId] {
            audio.playCaptureImpact()
            showBanner("Captured — Bonus Roll")

            boardController.syncBoardPositions(from: matchState, excludingPawnIds: Set(move.capturedPawnIds))

            let zipStepSeconds = settings.gameSpeed.captureZipStepSeconds
            boardController.animatePawnHop(
                pawnId: victimBefore.id,
                seat: victimBefore.seat,
                slotIndex: victimBefore.slotIndex,
                fromLocation: victimBefore.location,
                path: zipPath,
                stepDuration: zipStepSeconds,
                isCaptureZip: true,
                onStep: { [weak self] stepIdx in
                    if stepIdx % 2 == 0 {
                        self?.audio.playCaptureZipTick()
                    }
                },
                onComplete: { [weak self] in
                    guard let self else { return }
                    self.boardController.syncBoardPositions(from: self.matchState)
                    self.completeMoveLifecycle(transition: transition)
                }
            )
        } else {
            boardController.syncBoardPositions(from: matchState)
            completeMoveLifecycle(transition: transition)
        }
    }

    private func completeMoveLifecycle(transition: MoveTransitionResult) {
        isAnimatingMove = false

        if let win = transition.winner {
            timerModel.clear()
            audio.playVictoryFanfare()
            AppLogger.shared.game("Victory", "Match won: \(win)")
            return
        }

        prepareCurrentTurn()
    }

    private func schedulePostNoticeNextTurn(delayMs: Int) {
        botTask?.cancel()
        botTask = Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(delayMs))
            guard let self, !Task.isCancelled, !self.isPaused else { return }
            self.prepareCurrentTurn()
        }
    }

    private func scheduleBotAction() {
        botTask?.cancel()
        let thinkSeconds = BotAI.thinkingDelaySeconds(speed: settings.gameSpeed, using: &systemRNG)
        botTask = Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(Int(thinkSeconds * 1000)))
            guard let self, !Task.isCancelled, !self.isPaused else { return }
            if self.matchState.turnPhase == .awaitingRoll {
                self.beginRoll(atMs: CACurrentMediaTime() * 1000.0, isHumanInitiated: false)
            } else if self.matchState.turnPhase == .awaitingMove,
                      let chosen = BotAI.chooseBestMove(
                        from: self.legalMoves,
                        in: self.matchState,
                        enemyInFrontMode: self.settings.directorConfig.enemyInFrontMode
                      ) {
                self.executeMove(chosen)
            }
        }
    }

    private func startTurnCountdownIfEnabled() {
        timerTask?.cancel()
        guard let totalSeconds = matchState.config.turnTimer.seconds, totalSeconds > 0 else {
            timerModel.clear()
            return
        }
        if remainingTimerDuration <= 0.1 {
            remainingTimerDuration = Double(totalSeconds)
        }
        let fullDuration = Double(totalSeconds)
        timerModel.activeSeat = matchState.activeSeat
        timerModel.isActive = true

        timerTask = Task { [weak self] in
            let tickInterval = 0.08
            while let self, !Task.isCancelled, !self.isPaused {
                self.timerModel.progress = max(0, min(1, self.remainingTimerDuration / fullDuration))
                self.timerModel.remainingSeconds = max(0, Int(ceil(self.remainingTimerDuration)))

                if self.remainingTimerDuration <= 0 {
                    self.handleTurnTimerExpired()
                    return
                }
                try? await Task.sleep(for: .milliseconds(Int(tickInterval * 1000)))
                self.remainingTimerDuration -= tickInterval
            }
        }
    }

    private func handleTurnTimerExpired() {
        guard !isPaused, !isDiceRolling, !isAnimatingMove else { return }
        if matchState.turnPhase == .awaitingRoll {
            beginRoll(atMs: CACurrentMediaTime() * 1000.0, isHumanInitiated: false)
        } else if matchState.turnPhase == .awaitingMove,
                  let fallback = BotAI.chooseBestMove(from: legalMoves, in: matchState) {
            executeMove(fallback)
        }
    }

    private func showBanner(_ message: String) {
        statusBanner = message
        bannerTask?.cancel()
        bannerTask = Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(1700))
            guard let self, !Task.isCancelled else { return }
            self.statusBanner = nil
        }
    }
}
