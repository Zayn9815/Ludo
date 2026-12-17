import Foundation

public struct RiskGateStatus: Sendable, Equatable {
    public let isArmed: Bool
    public let chasedFromBehind: Bool
    public let steppingIntoDanger: Bool
    public let enemyInFront: Bool
    public let exposedVeteranPawn: Bool
    public let homeStretchEntry: Bool

    public init(
        isArmed: Bool,
        chasedFromBehind: Bool,
        steppingIntoDanger: Bool,
        enemyInFront: Bool,
        exposedVeteranPawn: Bool,
        homeStretchEntry: Bool
    ) {
        self.isArmed = isArmed
        self.chasedFromBehind = chasedFromBehind
        self.steppingIntoDanger = steppingIntoDanger
        self.enemyInFront = enemyInFront
        self.exposedVeteranPawn = exposedVeteranPawn
        self.homeStretchEntry = homeStretchEntry
    }

    public static let disarmed = RiskGateStatus(
        isArmed: false,
        chasedFromBehind: false,
        steppingIntoDanger: false,
        enemyInFront: false,
        exposedVeteranPawn: false,
        homeStretchEntry: false
    )
}

/// Evaluates whether Fast-Tap Dice Control is armed for the active human seat's turn.
/// Strictly excludes pawns resting on any of the 8 Safe Squares (`0, 8, 13, 21, 26, 34, 39, 47`)
/// from `Chased From Behind` and `Exposed Veteran Pawn`.
public enum RiskGateEvaluator {
    public static func evaluate(
        for state: MatchState,
        directorConfig: DirectorConfig
    ) -> RiskGateStatus {
        let activeSeat = state.activeSeat

        // Fast-tap only applies to human-controlled seats enabled in DirectorConfig.
        guard state.config.seatConfig(for: activeSeat)?.controller == .human else {
            return .disarmed
        }
        guard directorConfig.fastTapEnabledSeats.contains(activeSeat) else {
            return .disarmed
        }

        switch directorConfig.fastTapMode {
        case .off:
            return .disarmed

        case .alwaysActive:
            return RiskGateStatus(
                isArmed: true,
                chasedFromBehind: false,
                steppingIntoDanger: false,
                enemyInFront: false,
                exposedVeteranPawn: false,
                homeStretchEntry: false
            )

        case .psychologicalRiskGated:
            let controlledSeat = state.controlledSeatForCurrentTurn()
            let threats = TwoTurnEvaluator.analyzeThreats(for: controlledSeat, in: state)
            let triggers = directorConfig.riskGateTriggers

            let chased = triggers.chasedFromBehind && !threats.exposedChasedPawnIds.isEmpty
            let stepping = triggers.steppingIntoDanger && threats.hasAnySteppingIntoDanger
            let enemyFrontEnabled = triggers.enemyInFront || (directorConfig.enemyInFrontMode == .autoArmFastTaps)
            let enemyFront = enemyFrontEnabled && threats.hasAnyEnemyAheadInSix
            let veteran = triggers.exposedVeteranPawn && !threats.exposedVeteranPawnIds.isEmpty
            let homeEntry = triggers.homeStretchEntry && threats.hasAnyHomeStretchEntryMove

            let armed = chased || stepping || enemyFront || veteran || homeEntry
            return RiskGateStatus(
                isArmed: armed,
                chasedFromBehind: chased,
                steppingIntoDanger: stepping,
                enemyInFront: enemyFront,
                exposedVeteranPawn: veteran,
                homeStretchEntry: homeEntry
            )
        }
    }
}
