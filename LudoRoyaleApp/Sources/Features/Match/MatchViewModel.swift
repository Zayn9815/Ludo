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

/// Complete live match coordinator bridging `LudoCore` (stacked-6 `pendingRolls` queue + 4 variations),
/// persistent RealityKit 3D Board & Corner Dice Pod, `AudioHapticsEngine`, `OfflineProfileStore`,
/// `AppLogger` telemetry, JSON autosave, tabletop emotes, countdown timers, and Fast-Tap Stage 1 capture.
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

    /// Last rolled face per seat for Ludo Star's dimmed inactive corner speech pods.
    private(set) var lastRollBySeat: [Seat: Int] = [:]
    /// True when the active player is waiting to roll so the pod displays Ludo Star's Crown ready block via `.opacity`.
    private(set) var showIdleCrownInActivePod: Bool = true

    /// Active `[6, 6, 6]` crimson burn animation state (`380 ms` shake + fade before clearing).
    private(set) var burningTripleSixSeat: Seat?
    private(set) var burnedTripleSixRolls: [Int] = []

    /// Active tabletop emote speech bubbles per corner seat + collapsible emote tray state.
    private(set) var activeEmoteBySeat: [Seat: TabletopEmote] = [:]
    var isEmoteBarExpanded: Bool = false

    /// Offline progression reward computed once when the match reaches `.matchFinished`.
    private(set) var latestVictoryReward: MatchRewardBreakdown?

    let timerModel = TurnTimerModel()
    let boardController = BoardSceneController()
    let diceAnimator = DiceRollPhysicsAnimator()

    private let settings: SettingsStore
    private let profileStore: OfflineProfileStore
    private let audio: AudioHapticsEngine
    private var systemRNG = SystemRandomNumberGenerator()

    private var activeFastTapSession: FastTapSession?
    private var activeRollUsedManualTap: Bool = false

    private var timerTask: Task<Void, Never>?
    private var botTask: Task<Void, Never>?
    private var bannerTask: Task<Void, Never>?
    private var burnAnimationTask: Task<Void, Never>?
    private var emoteDismissTasks: [Seat: Task<Void, Never>] = [:]
    private var isPaused: Bool = false
    private var remainingTimerDuration: Double = 0

    var isStage1Rolling: Bool {
        isStage1WindowOpen && diceAnimator.phase == .stage1Rolling
    }

    var canHumanRollNow: Bool {
        guard !isPaused, !isDiceRolling, !isAnimatingMove, burningTripleSixSeat == nil else { return false }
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

    init(
        initialState: MatchState,
        settings: SettingsStore,
        profileStore: OfflineProfileStore,
        audio: AudioHapticsEngine
    ) {
        self.matchState = initialState
        self.settings = settings
        self.profileStore = profileStore
        self.audio = audio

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

        if initialState.turnPhase == .awaitingMove, !initialState.pendingRolls.isEmpty {
            showIdleCrownInActivePod = false
            let face = initialState.selectedRoll ?? initialState.pendingRolls.last ?? 6
            lastRollBySeat[initialState.activeSeat] = face
            diceAnimator.setRestingFace(face)
            legalMoves = RuleEngine.legalMovesForSelectedRoll(in: initialState)
            boardController.updateMoveHighlights(for: initialState)
        } else {
            showIdleCrownInActivePod = true
            if let banked = initialState.pendingRolls.last {
                lastRollBySeat[initialState.activeSeat] = banked
                diceAnimator.setRestingFace(banked)
            } else {
                diceAnimator.setRestingFace(6)
            }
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
        burnAnimationTask?.cancel()
        for task in emoteDismissTasks.values { task.cancel() }
        boardController.isPaused = true
    }

    func restartMatch() {
        timerTask?.cancel()
        botTask?.cancel()
        bannerTask?.cancel()
        burnAnimationTask?.cancel()
        for task in emoteDismissTasks.values { task.cancel() }
        emoteDismissTasks.removeAll()

        let fresh = MatchState(config: matchState.config)
        matchState = fresh
        lastRollBySeat.removeAll()
        burningTripleSixSeat = nil
        burnedTripleSixRolls = []
        activeEmoteBySeat.removeAll()
        latestVictoryReward = nil
        showIdleCrownInActivePod = true
        legalMoves = []
        isAnimatingMove = false
        isDiceRolling = false
        isStage1WindowOpen = false
        activeFastTapSession = nil
        diceAnimator.setRestingFace(6)
        boardController.rebuildPawns(for: fresh, soldierTheme: settings.cosmetics.soldier)
        boardController.clearMoveHighlights()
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

    // MARK: - Tabletop Quick-Emote Reactions

    func sendHumanEmote(_ emote: TabletopEmote) {
        let senderSeat: Seat
        if matchState.config.seatConfig(for: matchState.activeSeat)?.controller == .human {
            senderSeat = matchState.activeSeat
        } else {
            senderSeat = matchState.config.seats.first(where: { $0.controller == .human })?.seat
                ?? matchState.activeSeat
        }
        isEmoteBarExpanded = false
        presentEmote(emote, on: senderSeat, playSound: true)
    }

    private func presentEmote(_ emote: TabletopEmote, on seat: Seat, playSound: Bool) {
        if playSound {
            audio.playEmotePop()
        }
        activeEmoteBySeat[seat] = emote
        emoteDismissTasks[seat]?.cancel()
        emoteDismissTasks[seat] = Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(2300))
            guard let self, !Task.isCancelled else { return }
            self.activeEmoteBySeat.removeValue(forKey: seat)
        }
    }

    private func scheduleBotReaction(_ emote: TabletopEmote, for seat: Seat, delayMs: Int) {
        guard matchState.config.seatConfig(for: seat)?.controller == .bot else { return }
        Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(delayMs))
            guard let self, !Task.isCancelled, !self.isPaused else { return }
            self.presentEmote(emote, on: seat, playSound: true)
        }
    }

    // MARK: - Millisecond-Exact Touch-Down Input (`touchesBegan`) & Multi-Die Selection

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

    func handleSelectPendingRollChip(at index: Int) {
        guard !isPaused, !isDiceRolling, !isAnimatingMove else { return }
        guard matchState.turnPhase == .awaitingMove else { return }
        guard matchState.config.seatConfig(for: matchState.activeSeat)?.controller == .human else { return }
        guard matchState.pendingRolls.indices.contains(index) else { return }

        audio.playUITap()
        matchState = MatchReducer.selectPendingRoll(at: index, in: matchState)
        legalMoves = RuleEngine.legalMovesForSelectedRoll(in: matchState)
        boardController.updateMoveHighlights(for: matchState)
        if let face = matchState.selectedRoll {
            diceAnimator.setRestingFace(face)
        }
        settings.saveMatchSnapshot(matchState)
    }

    func handleTapPawn(_ pawnId: Int) {
        guard !isPaused, !isDiceRolling, !isAnimatingMove else { return }
        guard matchState.turnPhase == .awaitingMove else { return }
        guard matchState.config.seatConfig(for: matchState.activeSeat)?.controller == .human else { return }

        // Multi-die auto-selection: checks `selectedRollIndex` first; if unable, searches `pendingRolls` for the first matching die!
        guard let selection = RuleEngine.resolveMoveForPawnTap(pawnId: pawnId, in: matchState) else { return }
        executeMove(selection.move, consumedRollIndex: selection.rollIndex)
    }

    // MARK: - Core Turn & Stacked-6 Dice Roll Loop

    private func prepareCurrentTurn() {
        guard matchState.turnPhase != .matchFinished else {
            timerModel.clear()
            return
        }

        if matchState.turnPhase == .awaitingRoll {
            // Show Crown Ready block when starting a fresh turn; keep rolled 6 visible briefly or ready for bonus roll
            showIdleCrownInActivePod = matchState.pendingRolls.isEmpty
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
            boardController.clearMoveHighlights()
            scheduleBotAction()
        } else {
            startTurnCountdownIfEnabled()
            if matchState.turnPhase == .awaitingMove {
                if settings.smartAutoMove, let autoSelection = RuleEngine.singleDistinctAutoMove(in: matchState) {
                    boardController.updateMoveHighlights(for: matchState, previewedMove: autoSelection.move)
                    botTask?.cancel()
                    botTask = Task { [weak self] in
                        try? await Task.sleep(for: .milliseconds(190))
                        guard let self, !Task.isCancelled, !self.isPaused else { return }
                        self.executeMove(autoSelection.move, consumedRollIndex: autoSelection.rollIndex)
                    }
                } else {
                    boardController.updateMoveHighlights(for: matchState)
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
        boardController.clearMoveHighlights()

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

        let transition = MatchReducer.applyRoll(face, to: matchState)
        matchState = transition.updatedState
        settings.saveMatchSnapshot(matchState)

        switch transition.evaluation {
        case .bonusRollQueued(let queued):
            AppLogger.shared.game("Roll", "\(rollingSeat.defaultName) banked 6 (Queued: \(queued))")
            legalMoves = []
            boardController.clearMoveHighlights()
            showBanner("6 Banked — Roll Again!")
            prepareCurrentTurn()

        case .tripleSixForfeit(let burned):
            AppLogger.shared.game("Roll", "\(rollingSeat.defaultName) rolled 3rd 6 (Stack Burned: \(burned))")
            legalMoves = []
            boardController.clearMoveHighlights()
            audio.playTripleSixFizzle()
            boardController.triggerBoardShake(intensity: 0.015, duration: 0.32)
            showBanner("Three 6s — Stack Burned!")

            burningTripleSixSeat = rollingSeat
            burnedTripleSixRolls = burned
            burnAnimationTask?.cancel()
            burnAnimationTask = Task { [weak self] in
                try? await Task.sleep(for: .milliseconds(380))
                guard let self, !Task.isCancelled else { return }
                self.burningTripleSixSeat = nil
                self.burnedTripleSixRolls = []
            }
            scheduleBotReaction(.closeCall, for: rollingSeat, delayMs: 280)
            schedulePostNoticeNextTurn(delayMs: 520)

        case .noLegalMoves:
            AppLogger.shared.game("Roll", "\(rollingSeat.defaultName) rolled \(face) (No Legal Moves)")
            legalMoves = []
            boardController.clearMoveHighlights()
            audio.playBlockedShake()
            boardController.triggerBoardShake(intensity: 0.010, duration: 0.24)
            schedulePostNoticeNextTurn(delayMs: 460)

        case .moves(let selectedMoves):
            AppLogger.shared.game(
                "Roll",
                "\(rollingSeat.defaultName) rolled \(face) (Queue: \(matchState.pendingRolls), \(selectedMoves.count) moves on selected)"
            )
            legalMoves = selectedMoves
            if let selectedDie = matchState.selectedRoll {
                diceAnimator.setRestingFace(selectedDie)
            }
            resumeCountdownOrBot()
        }
    }

    private func executeMove(_ move: LegalMove, consumedRollIndex: Int?) {
        timerTask?.cancel()
        botTask?.cancel()
        isAnimatingMove = true
        legalMoves = []
        boardController.clearMoveHighlights()

        let movingPawnSlot = matchState.pawn(id: move.pawnId)?.slotIndex ?? 0
        let hopDuration = settings.gameSpeed.pawnHopSeconds
        let glideDuration = settings.gameSpeed.arrowGlideSeconds
        let transition = MatchReducer.applyMove(move, consumedRollIndex: consumedRollIndex, to: matchState)

        AppLogger.shared.game(
            "Move",
            "\(move.seat.defaultName) pawn #\(movingPawnSlot + 1) (die \(move.roll)) -> step \(move.toLocation.canonicalStep)",
            details: "PathSteps=\(move.path.count), Capture=\(move.isCapture), Arrow=\(move.didTakeArrowShortcut), RemainingQueue=\(transition.updatedState.pendingRolls)"
        )

        boardController.animatePawnHop(
            pawnId: move.pawnId,
            seat: move.seat,
            slotIndex: movingPawnSlot,
            fromLocation: move.fromLocation,
            path: move.path,
            stepDuration: hopDuration,
            didTakeArrowShortcut: move.didTakeArrowShortcut,
            arrowGlideDuration: glideDuration,
            isCaptureZip: false,
            onStep: { [weak self] stepIdx, isArrowGlide in
                if isArrowGlide {
                    self?.audio.playArrowSlide()
                } else {
                    self?.audio.playPawnHop(stepIndex: stepIdx)
                }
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
        let wasGateLocked = !previousState.canEnterHomeStretch(for: move.seat)
        matchState = transition.updatedState
        settings.saveMatchSnapshot(matchState)
        let didUnlockGate = wasGateLocked && matchState.canEnterHomeStretch(for: move.seat)

        let pawnSlot = matchState.pawn(id: move.pawnId)?.slotIndex ?? 0

        if move.reachesHome {
            audio.playHomeFanfare()
            boardController.triggerBurstRing(at: .finished, for: move.seat, slotIndex: pawnSlot, isCapture: false)
            showBanner("Crown Reached — Bonus Roll!")
            scheduleBotReaction(.crownFlex, for: previousState.activeSeat, delayMs: 320)
        } else if move.formsBlockade {
            audio.playBlockadeClink()
            showBanner("Twin Blockade Formed")
            scheduleBotReaction(.shieldUp, for: previousState.activeSeat, delayMs: 340)
        } else if move.didTakeArrowShortcut && !move.isCapture {
            showBanner("Arrow Shortcut! +10")
        } else if move.landsOnSafeSquare && !move.exitsBase && !move.toLocation.isInHomeStretch {
            audio.playSafeStarChime()
        }

        if move.isCapture, let firstCapturedId = move.capturedPawnIds.first,
           let victimBefore = previousState.pawn(id: firstCapturedId),
           let zipPath = transition.capturedPaths[firstCapturedId] {
            audio.playCaptureImpact()
            boardController.triggerBurstRing(at: move.toLocation, for: move.seat, slotIndex: pawnSlot, isCapture: true)
            showBanner(didUnlockGate ? "Captured — Home Gate Unlocked!" : "Captured — Bonus Roll!")

            scheduleBotReaction(.snipeAlert, for: previousState.activeSeat, delayMs: 360)
            scheduleBotReaction(.closeCall, for: victimBefore.seat, delayMs: 520)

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
                onStep: { [weak self] stepIdx, _ in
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
            boardController.clearMoveHighlights()
            latestVictoryReward = profileStore.recordMatchFinished(state: matchState)
            audio.playVictoryFanfare()
            AppLogger.shared.game("Victory", "Match won: \(win)")
            return
        }

        if matchState.turnPhase == .awaitingMove, !matchState.pendingRolls.isEmpty {
            legalMoves = RuleEngine.legalMovesForSelectedRoll(in: matchState)
            if let nextFace = matchState.selectedRoll {
                diceAnimator.setRestingFace(nextFace)
            }
            resumeCountdownOrBot()
        } else {
            prepareCurrentTurn()
        }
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
                      let chosen = BotAI.chooseBestQueuedMove(
                        in: self.matchState,
                        enemyInFrontMode: self.settings.directorConfig.enemyInFrontMode
                      ) {
                self.executeMove(chosen.move, consumedRollIndex: chosen.rollIndex)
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
                  let fallback = BotAI.chooseBestQueuedMove(in: matchState) {
            executeMove(fallback.move, consumedRollIndex: fallback.rollIndex)
        }
    }

    private func showBanner(_ message: String) {
        statusBanner = message
        bannerTask?.cancel()
        bannerTask = Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(1600))
            guard let self, !Task.isCancelled else { return }
            self.statusBanner = nil
        }
    }
}
