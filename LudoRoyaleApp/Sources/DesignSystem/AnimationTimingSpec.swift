import SwiftUI

/// Measured 60 fps animation durations and easing vocabulary derived from the technical study pack.
/// All timings respect `FastTap` invariance: dice aura & pod animations NEVER alter `T_total = T_lock + 260 ms`.
enum AnimationTimingSpec {
    // MARK: - Tactile Button Press (`1.0 -> 0.94 (0.06s) -> 1.0 (0.12s backOut)`)
    static let buttonPressDown: Double = 0.060
    static let buttonPressUp: Double = 0.120

    // MARK: - Dice Pod Choreography (`ludo_game_dice_layer_Timeline`, 60 fps)
    static let diceActive: Double = 0.083
    static let diceInactive: Double = 0.167
    static let diceDisable: Double = 0.433
    static let playerTurnNudge: Double = 0.333
    static let playerTurnNudgeInterval: Double = 3.000
    static let extraDiceRollFX: Double = 0.433
    static let extraDiceChipPop: Double = 0.217

    // MARK: - 3-Layer Dice Aura (`slb_dice_aura_1..4`)
    static let diceAuraIdleCycle: Double = 1.000
    static let diceAuraRollFront: Double = 0.600
    static let diceAuraRollSixFront: Double = 1.400

    // MARK: - Undo & Special Undo
    static let undoAnim: Double = 0.917
    static let undoNudge: Double = 0.250
    static let highLowTap: Double = 0.333

    // MARK: - Board, Token & Match Entry VFX
    static let startingGameAnim: Double = 0.667
    static let tokenArrowBounce: Double = 0.100
    static let tokenHighlightPulse: Double = 0.683
    static let safeShieldPulse: Double = 0.500
    static let matchEntryFX: Double = 1.000
    static let superReactionDuration: Double = 2.500

    // MARK: - Victory, Chest & Fusion Theatres
    static let victoryCountUp: Double = 0.800
    static let confettiDuration: Double = 4.833
    static let fireworksDuration: Double = 5.067
    static let chestEntryDuration: Double = 3.533
    static let chestCardFlip: Double = 0.500
    static let fusionMergeDuration: Double = 2.883

    // MARK: - Easing Vocabulary
    static var backOutPop: Animation {
        .timingCurve(0.34, 1.56, 0.64, 1.0, duration: 0.250)
    }

    static func backOut(duration: Double) -> Animation {
        .timingCurve(0.34, 1.56, 0.64, 1.0, duration: duration)
    }

    static func elasticReveal(duration: Double = startingGameAnim) -> Animation {
        .spring(response: duration * 0.72, dampingFraction: 0.58, blendDuration: 0)
    }

    static func idleSineLoop(duration: Double = 1.35) -> Animation {
        .easeInOut(duration: duration).repeatForever(autoreverses: true)
    }

    static func quadOut(duration: Double) -> Animation {
        .timingCurve(0.25, 0.46, 0.45, 0.94, duration: duration)
    }
}
