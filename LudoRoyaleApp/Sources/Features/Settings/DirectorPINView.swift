import SwiftUI

/// Optional 4-digit PIN lock keypad supporting both covert entry verification and PIN setup/removal.
struct DirectorPINView: View {
    @Environment(\.dismiss) private var dismiss

    enum Mode {
        case verify(expectedPIN: String, onUnlocked: () -> Void)
        case setNew(onSaved: (String) -> Void)
    }

    let mode: Mode
    let disguised: Bool

    @State private var digits: String = ""
    @State private var firstEntryForConfirm: String?
    @State private var errorMessage: String?

    var body: some View {
        VStack(spacing: RoyalTokens.Spacing.xxl) {
            VStack(spacing: RoyalTokens.Spacing.sm) {
                Image(systemName: "lock.shield.fill")
                    .font(.system(size: 36, weight: .semibold))
                    .foregroundStyle(RoyalTokens.burnishedGold)
                    .accessibilityHidden(true)

                Text(headerTitle)
                    .font(.title3.weight(.bold))
                    .foregroundStyle(RoyalTokens.champagneText)

                Text(subtitleText)
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
            }

            // 4-dot PIN indicator
            HStack(spacing: RoyalTokens.Spacing.lg) {
                ForEach(0..<4, id: \.self) { idx in
                    Circle()
                        .fill(idx < digits.count ? RoyalTokens.burnishedGold : RoyalTokens.navyCard)
                        .frame(width: 16, height: 16)
                        .overlay(
                            Circle()
                                .strokeBorder(RoyalTokens.burnishedGold.opacity(0.65), lineWidth: 1.5)
                        )
                }
            }

            if let errorMessage {
                Text(errorMessage)
                    .font(.footnote.weight(.medium))
                    .foregroundStyle(RoyalTokens.dangerCrimson)
            } else {
                Text(" ")
                    .font(.footnote)
            }

            // Clean 3x4 numeric keypad with >= 56pt hit targets
            LazyVGrid(
                columns: Array(repeating: GridItem(.fixed(76), spacing: RoyalTokens.Spacing.lg), count: 3),
                spacing: RoyalTokens.Spacing.md
            ) {
                ForEach(1...9, id: \.self) { n in
                    digitButton("\(n)")
                }

                Color.clear.frame(width: 76, height: 58)

                digitButton("0")

                Button {
                    if !digits.isEmpty {
                        digits.removeLast()
                        errorMessage = nil
                    }
                } label: {
                    Image(systemName: "delete.left.fill")
                        .font(.title3)
                        .foregroundStyle(RoyalTokens.champagneText)
                        .frame(width: 76, height: 58)
                        .background(RoyalTokens.navyElevated, in: RoundedRectangle(cornerRadius: RoyalTokens.Radius.inner, style: .continuous))
                }
                .accessibilityLabel("Delete Digit")
            }

            Spacer()
        }
        .padding(.top, RoyalTokens.Spacing.xxl)
        .padding(.horizontal, RoyalTokens.Spacing.lg)
        .background(RoyalTokens.midnightBackdrop.ignoresSafeArea())
        .navigationTitle(disguised ? "Passcode" : "Access PIN")
        .navigationBarTitleDisplayMode(.inline)
    }

    private var headerTitle: String {
        switch mode {
        case .verify:
            return disguised ? "Diagnostics Passcode" : "Director Access PIN"
        case .setNew:
            if firstEntryForConfirm == nil {
                return disguised ? "Set 4-Digit Passcode" : "Set 4-Digit PIN"
            } else {
                return "Confirm 4-Digit PIN"
            }
        }
    }

    private var subtitleText: String {
        switch mode {
        case .verify:
            return "Enter your 4-digit PIN to continue."
        case .setNew:
            return firstEntryForConfirm == nil
                ? "Choose a 4-digit numeric PIN stored offline on this device."
                : "Re-enter the same 4 digits to confirm."
        }
    }

    private func digitButton(_ digit: String) -> some View {
        Button {
            appendDigit(digit)
        } label: {
            Text(digit)
                .font(.title2.weight(.semibold))
                .monospacedDigit()
                .foregroundStyle(RoyalTokens.champagneText)
                .frame(width: 76, height: 58)
                .background(RoyalTokens.navyCard, in: RoundedRectangle(cornerRadius: RoyalTokens.Radius.inner, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: RoyalTokens.Radius.inner, style: .continuous)
                        .strokeBorder(RoyalTokens.subtleRim, lineWidth: 1)
                )
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Digit \(digit)")
    }

    private func appendDigit(_ d: String) {
        guard digits.count < 4 else { return }
        errorMessage = nil
        digits.append(d)

        guard digits.count == 4 else { return }

        switch mode {
        case .verify(let expectedPIN, let onUnlocked):
            if digits == expectedPIN {
                onUnlocked()
            } else {
                errorMessage = "Incorrect PIN. Try again."
                digits = ""
            }
        case .setNew(let onSaved):
            if let first = firstEntryForConfirm {
                if first == digits {
                    onSaved(digits)
                    dismiss()
                } else {
                    errorMessage = "PINs did not match. Start again."
                    firstEntryForConfirm = nil
                    digits = ""
                }
            } else {
                firstEntryForConfirm = digits
                digits = ""
            }
        }
    }
}
