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

/// Complete live match coordinator bridging `LudoCore` (Classic, Quick, Arrow, Blitz, Master Joint Token,
/// 2v2 Team-Up + Dice Sharing + Duo Dash, Undo / Special Undo High-Low, 8-Min Timed Tournament,
/// 3-heart non-kicking Auto-Play), persistent RealityKit 3D Board & Dice Pod, 3-layer Dice Auras,
/// 4 cosmetic Token VFX slots, Voice HUD toggles, 21 Quick-Chat Taunts + 8 Super Reactions,
/// and Fast-Tap Stage 1 capture (`T_total = T_lock + 260 ms`).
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

    /// Last rolled face per seat for dimmed inactive corner speech pods.
    private(set) var lastRollBySeat: [Seat: Int] = [:]
    private(set) var showIdleCrownInActivePod: Bool = true

    /// 3-Layer Dice Aura phase & trigger nonce (strictly decoupled from FastTap `T_total`).
    private(set) var diceAuraPhase: DiceAuraPhase = .idle
    private(set) var diceAuraBurstId: Int = 0
    private(set) var turnNudgeNonce: Int = 0
    private(set) var showMatchEntryFX: Bool = true
    private(set) var boardEntered: Bool = false

    /// Active `[6, 6, 6]` crimson burn animation state (`380 ms`).
    private(set) var burningTripleSixSeat: Seat?
    private(set) var burnedTripleSixRolls: [Int] = []

    /// Active social reactions (21 Quick-Chat Taunts, 6 Bot Emotes, 8 Animated 2.5s Super Reactions).
    private(set) var activeReactionBySeat: [Seat: ActiveSeatReaction] = [:]
    var isEmoteBarExpanded: Bool = false

    /// In-match Voice HUD state (wired to `VoiceTransportProtocol` in Online mode; zero mic popups in v1).
    var isVoiceMicMuted: Bool = true
    var isVoiceSpeakerMuted: Bool = false
    private(set) var speakingSeats: Set<Seat> = []

    /// 8-Minute Timed Tournament live countdown seconds.
    private(set) var remainingTournamentSeconds: Int?

    /// Post-roll Undo / Special Undo bar availability.
    var canUndoCurrentRoll: Bool {
        guard !isPaused, !isDiceRolling, !isAnimatingMove else { return false }
        guard matchState.config.undoEnabled,
              matchState.turnPhase == .awaitingMove,
              let snap = matchState.lastRollUndoSnapshot,
              snap.seat == matchState.activeSeat,
              matchState.config.seatConfig(for: matchState.activeSeat)?.controller == .human else { return false }
        return true
    }

    /// Optional Ludo Twist spectator voting preview hook for Club Twist rooms.
    var twistVoteTargetFace: Int? = nil

    private(set) var latestVictoryReward: MatchRewardBreakdown?

    let timerModel = TurnTimerModel()
    let boardController = BoardSceneController()
    let diceAnimator = DiceRollPhysicsAnimator()

    private let settings: SettingsStore
    private let profileStore: OfflineProfileStore
    private let audio: AudioHapticsEngine
    private let moderationPolicy: any ModerationPolicy = PermissiveTestingModerationPolicy()
    private var systemRNG = SystemRandomNumberGenerator()

    private var activeFastTapSession: FastTapSession?
    private var activeRollUsedManualTap: Bool = false
    private var lastTapTimestampMs: Double = 0
    private var lastTickedUrgentSecond: Int = 99

    private var timerTask: Task<Void, Never>?
    private var tournamentClockTask: Task<Void, Never>?
    private var turnNudgeTask: Task<Void, Never>?
    private var botTask: Task<Void, Never>?
    private var bannerTask: Task<Void, Never>?
    private var burnAnimationTask: Task<Void, Never>?
    private var reactionDismissTasks: [Seat: Task<Void, Never>] = [:]
    private var isPaused: Bool = false
    private var remainingTimerDuration: Double = 0

    var isStage1Rolling: Bool {
        isStage1WindowOpen && diceAnimator.phase == .stage1Rolling
    }

    var canHumanRollNow: Bool {
        guard !isPaused, !isDiceRolling, !isAnimatingMove, burningTripleSixSeat == nil else { return false }
        guard matchState.turnPhase == .awaitingRoll else { return false }
        guard !matchState.autoPlaySeats.contains(matchState.activeSeat) else { return false }
        return matchState.config.seatConfig(for: matchState.activeSeat)?.controller == .human
    }

    var isLocalSeatInGentleAutoPlay: Bool {
        matchState.autoPlaySeats.contains(matchState.activeSeat)
            && matchState.config.seatConfig(for: matchState.activeSeat)?.controller == .human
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
        if let clock = initialState.remainingMatchClockSeconds {
            self.remainingTournamentSeconds = max(0, Int(ceil(clock)))
        }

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

        // Play `1.0 s` Match Entry FX + `0.667 s` `startingGameAnim` reveal
        Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(50))
            self?.boardEntered = true
            try? await Task.sleep(for: .milliseconds(Int(AnimationTimingSpec.matchEntryFX * 1000)))
            self?.showMatchEntryFX = false
        }

        startTournamentClockIfNeeded()
        prepareCurrentTurn()
    }

    func setPaused(_ paused: Bool) {
        guard isPaused != paused else { return }
        isPaused = paused
        boardController.isPaused = paused

        if paused {
            timerTask?.cancel()
            turnNudgeTask?.cancel()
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
        tournamentClockTask?.cancel()
        turnNudgeTask?.cancel()
        botTask?.cancel()
        bannerTask?.cancel()
        burnAnimationTask?.cancel()
        for task in reactionDismissTasks.values { task.cancel() }
        boardController.isPaused = true
    }

    func restartMatch() {
        timerTask?.cancel()
        tournamentClockTask?.cancel()
        turnNudgeTask?.cancel()
        botTask?.cancel()
        bannerTask?.cancel()
        burnAnimationTask?.cancel()
        for task in reactionDismissTasks.values { task.cancel() }
        reactionDismissTasks.removeAll()

        let fresh = MatchState(config: matchState.config)
        matchState = fresh
        lastRollBySeat.removeAll()
        burningTripleSixSeat = nil
        burnedTripleSixRolls = []
        activeReactionBySeat.removeAll()
        latestVictoryReward = nil
        showIdleCrownInActivePod = true
        diceAuraPhase = .idle
        legalMoves = []
        isAnimatingMove = false
        isDiceRolling = false
        isStage1WindowOpen = false
        activeFastTapSession = nil
        remainingTournamentSeconds = fresh.remainingMatchClockSeconds.map { Int(ceil($0)) }
        diceAnimator.setRestingFace(6)
        boardController.rebuildPawns(for: fresh, soldierTheme: settings.cosmetics.soldier)
        boardController.clearMoveHighlights()
        settings.saveMatchSnapshot(fresh)
        startTournamentClockIfNeeded()
        prepareCurrentTurn()
    }

    func clearSuspicionHeatOnFairReset() {
        SuspicionTracker.clearAllHeat(in: &matchState)
        evaluateRiskGateForTurn(fireMicroHaptic: false)
        settings.saveMatchSnapshot(matchState)
    }

    func resumeHumanControlFromAutoPlay() {
        let seat = matchState.activeSeat
        matchState = MatchReducer.clearAutoPlayAndResetMisses(for: seat, in: matchState)
        audio.playUITap()
        showBanner("Back in Control!")
        resumeCountdownOrBot()
    }

    func toggleVoiceMic() {
        isVoiceMicMuted.toggle()
        audio.playUITap()
        let humanSeat = primaryHumanSeat
        if isVoiceMicMuted {
            speakingSeats.remove(humanSeat)
        } else {
            speakingSeats.insert(humanSeat)
        }
    }

    func toggleVoiceSpeaker() {
        isVoiceSpeakerMuted.toggle()
        audio.playUITap()
    }

    private var primaryHumanSeat: Seat {
        if matchState.config.seatConfig(for: matchState.activeSeat)?.controller == .human {
            return matchState.activeSeat
        }
        return matchState.config.seats.first(where: { $0.controller == .human })?.seat ?? matchState.activeSeat
    }

    // MARK: - Social: 21 Quick-Chat Taunts + 8 Animated Super Reactions (2.5 s)

    func sendHumanQuickChat(_ taunt: QuickChatTaunt) {
        isEmoteBarExpanded = false
        presentReaction(
            ActiveSeatReaction(text: taunt.text, symbolName: "bubble.left.fill", durationSeconds: 2.4),
            on: primaryHumanSeat,
            playSound: true
        )
    }

    func sendHumanSuperReaction(_ reaction: SuperReaction) {
        isEmoteBarExpanded = false
        presentReaction(
            ActiveSeatReaction(text: reaction.title, superReaction: reaction, durationSeconds: AnimationTimingSpec.superReactionDuration),
            on: primaryHumanSeat,
            playSound: true
        )
    }

    func sendHumanEmote(_ emote: TabletopEmote) {
        isEmoteBarExpanded = false
        presentReaction(
            ActiveSeatReaction(text: emote.shortText, symbolName: emote.systemSymbolName, durationSeconds: 2.3),
            on: primaryHumanSeat,
            playSound: true
        )
    }

    private func presentReaction(_ reaction: ActiveSeatReaction, on seat: Seat, playSound: Bool) {
        if playSound { audio.playEmotePop() }
        activeReactionBySeat[seat] = reaction
        reactionDismissTasks[seat]?.cancel()
        reactionDismissTasks[seat] = Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(Int(reaction.durationSeconds * 1000)))
            guard let self, !Task.isCancelled else { return }
            self.activeReactionBySeat.removeValue(forKey: seat)
        }
    }

    private func scheduleBotReaction(_ emote: TabletopEmote, for seat: Seat, delayMs: Int) {
        guard matchState.config.seatConfig(for: seat)?.controller == .bot else { return }
        Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(delayMs))
            guard let self, !Task.isCancelled, !self.isPaused else { return }
            self.presentReaction(
                ActiveSeatReaction(text: emote.shortText, symbolName: emote.systemSymbolName, durationSeconds: 2.2),
                on: seat,
                playSound: true
            )
        }
    }

    // MARK: - Post-Roll Undo & Special Undo (High 4-6 / Low 1-3)

    func performUndo(kind: UndoRollKind) {
        guard canUndoCurrentRoll else { return }
        timerTask?.cancel()
        botTask?.cancel()
        audio.playUndoWhoosh()

        let range = kind.rollRange
        let rolled = Int.random(in: range, using: &systemRNG)
        guard let result = MatchReducer.applyUndoRoll(kind: kind, replacementRoll: rolled, to: matchState) else {
            return
        }
        profileStore.consumeUndoCardOrFreePreview(kind: kind)
        matchState = result.updatedState
        lastRollBySeat[matchState.activeSeat] = rolled
        diceAnimator.setRestingFace(rolled)
        diceAuraPhase = (rolled == 6) ? .rolledSix : .rollingNormal
        diceAuraBurstId += 1
        audio.playDicePop(isSix: rolled == 6)
        settings.saveMatchSnapshot(matchState)

        showBanner("\(kind.title) → Rolled \(rolled)!")
        handlePostRollEvaluation(transition: result, rollingSeat: matchState.activeSeat, face: rolled)
    }

    // MARK: - Millisecond-Exact Touch-Down Input & Multi-Die Selection

    func handleDicePodTouchDown(atMs timestampMs: Double) {
        guard !isPaused else { return }

        if isStage1Rolling {
            activeFastTapSession?.registerTouchDown(surface: .dicePod, atMs: timestampMs)
            return
        }

        guard moderationPolicy.allowsTapAction(elapsedMsSinceLastTap: timestampMs - lastTapTimestampMs) else {
            return
        }
        lastTapTimestampMs = timestampMs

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

        guard let selection = RuleEngine.resolveMoveForPawnTap(pawnId: pawnId, in: matchState) else { return }
        executeMove(selection.move, consumedRollIndex: selection.rollIndex)
    }

    // MARK: - Core Turn & Stacked-6 Dice Roll Loop

    private func prepareCurrentTurn() {
        guard matchState.turnPhase != .matchFinished else {
            timerModel.clear()
            turnNudgeTask?.cancel()
            return
        }

        if matchState.turnPhase == .awaitingRoll {
            showIdleCrownInActivePod = matchState.pendingRolls.isEmpty
            diceAuraPhase = .idle
            let isHumanTurn = matchState.config.seatConfig(for: matchState.activeSeat)?.controller == .human
            if isHumanTurn {
                audio.playMyTurn()
            } else {
                audio.playOppTurn()
            }
        }

        evaluateRiskGateForTurn(fireMicroHaptic: true)
        lastTickedUrgentSecond = 99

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
        let seat = matchState.activeSeat
        let controller = matchState.config.seatConfig(for: seat)?.controller ?? .human
        let isBotOrAutoPlay = (controller == .bot) || matchState.autoPlaySeats.contains(seat)

        if isBotOrAutoPlay {
            timerTask?.cancel()
            turnNudgeTask?.cancel()
            boardController.clearMoveHighlights()
            scheduleBotAction()
        } else {
            startTurnCountdownIfEnabled()
            startIdleNudgeTimerIfAwaitingRoll()
            if matchState.turnPhase == .awaitingMove {
                if settings.smartAutoMove, let autoSelection = RuleEngine.singleDistinctAutoMove(in: matchState) {
                    boardController.updateMoveHighlights(for: matchState, previewedMove: autoSelection.move)
                    botTask?.cancel()
                    botTask = Task { [weak self] in
                        try? await Task.sleep(for: .milliseconds(210))
                        guard let self, !Task.isCancelled, !self.isPaused else { return }
                        self.executeMove(autoSelection.move, consumedRollIndex: autoSelection.rollIndex)
                    }
                } else {
                    boardController.updateMoveHighlights(for: matchState)
                }
            }
        }
    }

    private func startIdleNudgeTimerIfAwaitingRoll() {
        turnNudgeTask?.cancel()
        guard matchState.turnPhase == .awaitingRoll else { return }
        turnNudgeTask = Task { [weak self] in
            while let self, !Task.isCancelled, !self.isPaused {
                try? await Task.sleep(for: .milliseconds(Int(AnimationTimingSpec.playerTurnNudgeInterval * 1000)))
                guard !Task.isCancelled, !self.isPaused, self.canHumanRollNow else { return }
                self.turnNudgeNonce += 1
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
        turnNudgeTask?.cancel()
        botTask?.cancel()
        showIdleCrownInActivePod = false
        isDiceRolling = true
        isStage1WindowOpen = true
        activeRollUsedManualTap = false
        diceAuraPhase = .rollingNormal
        diceAuraBurstId += 1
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

        // Club Ludo Twist spectator override takes precedence when active
        if let twistFace = twistVoteTargetFace {
            twistVoteTargetFace = nil
            return max(1, min(6, twistFace))
        }

        let director = settings.directorConfig
        let resolution = activeFastTapSession?.resolveAtLock() ?? .normalRoll
        activeFastTapSession = nil

        if case .forcedFace(let forced) = resolution {
            activeRollUsedManualTap = true
            PsychologicalDiceBrain.recordManualTapRoll(face: forced, for: &matchState, directorConfig: director)
            return forced
        } else {
            activeRollUsedManualTap = false
            let result = PsychologicalDiceBrain.rollFace(for: &matchState, directorConfig: director, using: &systemRNG)
            return result.face
        }
    }

    private func handleRollSettled(face: Int) {
        isDiceRolling = false
        isStage1WindowOpen = false

        let rollingSeat = matchState.activeSeat
        lastRollBySeat[rollingSeat] = face

        audio.playDicePop(isSix: face == 6)
        if face == 6 {
            diceAuraPhase = .rolledSix
            diceAuraBurstId += 1
        } else {
            diceAuraPhase = .idle
        }

        let transition = MatchReducer.applyRoll(face, to: matchState)
        matchState = transition.updatedState
        settings.saveMatchSnapshot(matchState)
        handlePostRollEvaluation(transition: transition, rollingSeat: rollingSeat, face: face)
    }

    private func handlePostRollEvaluation(transition: RollTransitionResult, rollingSeat: Seat, face: Int) {
        switch transition.evaluation {
        case .bonusRollQueued:
            legalMoves = []
            boardController.clearMoveHighlights()
            audio.playExtraRoll()
            showBanner("6 BANKED — EXTRA ROLL!")
            prepareCurrentTurn()

        case .tripleSixForfeit(let burned):
            legalMoves = []
            boardController.clearMoveHighlights()
            audio.playTripleSixFizzle()
            boardController.triggerBoardShake(intensity: 0.015, duration: 0.32)
            showBanner("TRIPLE 6 — TURN BURNED!")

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
            legalMoves = []
            boardController.clearMoveHighlights()
            audio.playBlockedShake()
            boardController.triggerBoardShake(intensity: 0.010, duration: 0.24)
            schedulePostNoticeNextTurn(delayMs: 460)

        case .moves(let selectedMoves):
            legalMoves = selectedMoves
            if let selectedDie = matchState.selectedRoll {
                diceAnimator.setRestingFace(selectedDie)
            }
            resumeCountdownOrBot()
        }
    }

    private func executeMove(_ move: LegalMove, consumedRollIndex: Int?) {
        timerTask?.cancel()
        turnNudgeTask?.cancel()
        botTask?.cancel()
        isAnimatingMove = true
        legalMoves = []
        boardController.clearMoveHighlights()

        let movingPawnSlot = matchState.pawn(id: move.pawnId)?.slotIndex ?? 0
        let hopDuration = settings.gameSpeed.pawnHopSeconds
        let glideDuration = settings.gameSpeed.arrowGlideSeconds
        let transition = MatchReducer.applyMove(move, consumedRollIndex: consumedRollIndex, to: matchState)

        // If this is a Master Authentic Joint Token move, animate the linked partner in lockstep!
        if let partnerId = move.jointPartnerPawnId,
           let partnerPawn = matchState.pawn(id: partnerId) {
            boardController.animatePawnHop(
                pawnId: partnerId,
                seat: move.seat,
                slotIndex: partnerPawn.slotIndex,
                fromLocation: move.fromLocation,
                path: move.path,
                stepDuration: hopDuration,
                didTakeArrowShortcut: move.didTakeArrowShortcut,
                arrowGlideDuration: glideDuration,
                isCaptureZip: false,
                onStep: { _, _ in },
                onComplete: {}
            )
        }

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
            boardController.triggerHomeCrownFX(at: .finished, for: move.seat, slotIndex: pawnSlot)
            showBanner("CROWN REACHED — BONUS ROLL!")
            scheduleBotReaction(.crownFlex, for: previousState.activeSeat, delayMs: 320)
        } else if move.formsBlockade {
            audio.playBlockadeClink()
            showBanner(matchState.config.usesAuthenticJointTokens ? "JOINT KING TOKEN FORMED!" : "TWIN BLOCKADE FORMED!")
            scheduleBotReaction(.shieldUp, for: previousState.activeSeat, delayMs: 340)
        } else if move.didTakeArrowShortcut && !move.isCapture {
            audio.playExtraRoll()
            showBanner("ARROW EXPRESS +10 — EXTRA ROLL!")
        } else if move.landsOnSafeSquare && !move.exitsBase && !move.toLocation.isInHomeStretch {
            audio.playSafeStarChime()
            boardController.triggerSafeShieldFX(at: move.toLocation, for: move.seat, slotIndex: pawnSlot, theme: settings.cosmetics.safeFX)
        }

        if move.isCapture, let firstCapturedId = move.capturedPawnIds.first,
           let victimBefore = previousState.pawn(id: firstCapturedId),
           let zipPath = transition.capturedPaths[firstCapturedId] {
            audio.playCaptureImpact()
            boardController.triggerKillFX(at: move.toLocation, for: move.seat, slotIndex: pawnSlot, theme: settings.cosmetics.killFX)
            if move.didTakeArrowShortcut {
                showBanner("ARROW CAPTURE — BONUS ROLL!")
            } else {
                showBanner(didUnlockGate ? "CAPTURED — HOME GATE UNLOCKED!" : "CAPTURED — BONUS ROLL!")
            }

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
            finalizeVictoryAudioAndRewards(winner: win)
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

    private func finalizeVictoryAudioAndRewards(winner: MatchWinner) {
        timerModel.clear()
        timerTask?.cancel()
        tournamentClockTask?.cancel()
        turnNudgeTask?.cancel()
        boardController.clearMoveHighlights()
        let breakdown = profileStore.recordMatchFinished(state: matchState)
        latestVictoryReward = breakdown
        if breakdown.didWin {
            audio.playVictoryFanfare()
            audio.playFirework()
        } else {
            audio.playDefeatCue()
        }
        AppLogger.shared.game("Victory", "Match ended: \(winner) (didWin=\(breakdown.didWin))")
    }

    private func startTournamentClockIfNeeded() {
        tournamentClockTask?.cancel()
        guard let initial = matchState.remainingMatchClockSeconds, initial > 0 else { return }
        remainingTournamentSeconds = Int(ceil(initial))
        tournamentClockTask = Task { [weak self] in
            while let self, !Task.isCancelled {
                try? await Task.sleep(for: .seconds(1))
                guard !Task.isCancelled, !self.isPaused, self.matchState.turnPhase != .matchFinished else { continue }
                let nextClock = max(0, (self.matchState.remainingMatchClockSeconds ?? 0) - 1)
                self.matchState.remainingMatchClockSeconds = nextClock
                self.remainingTournamentSeconds = Int(ceil(nextClock))
                if nextClock <= 0 {
                    self.matchState = MatchReducer.finalizeTimedTournament(state: self.matchState)
                    self.settings.saveMatchSnapshot(self.matchState)
                    if let winner = self.matchState.winner {
                        self.finalizeVictoryAudioAndRewards(winner: winner)
                    }
                    return
                }
            }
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
                let wholeSec = max(0, Int(ceil(self.remainingTimerDuration)))
                self.timerModel.remainingSeconds = wholeSec

                // Authentic `last_sec` tick on final 5 seconds
                if wholeSec <= 5 && wholeSec >= 1 && wholeSec < self.lastTickedUrgentSecond {
                    self.lastTickedUrgentSecond = wholeSec
                    self.audio.playLastSecondTick()
                }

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
        let seat = matchState.activeSeat
        let timeoutRes = MatchReducer.recordTurnTimeout(for: seat, policy: moderationPolicy, in: matchState)
        matchState = timeoutRes.updatedState
        if timeoutRes.action == .enableGentleAutoPlay {
            showBanner("Gentle Auto-Play Enabled (Tap to Resume)")
        }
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
