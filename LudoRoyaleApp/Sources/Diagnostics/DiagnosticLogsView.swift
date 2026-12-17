import SwiftUI
import UIKit

/// Built-in Crash, Error, and Normal Operational Log Viewer with 1-tap Copy & Share for Antigravity debugging.
struct DiagnosticLogsView: View {
    @Environment(\.dismiss) private var dismiss

    enum FilterTab: String, CaseIterable, Identifiable {
        case all = "All"
        case crashes = "Crashes"
        case errors = "Errors"
        case normal = "Normal"

        var id: String { rawValue }
    }

    let logger = AppLogger.shared
    let audioStatusSummary: String

    @State private var selectedFilter: FilterTab = .all
    @State private var searchText: String = ""
    @State private var copiedConfirmation: Bool = false

    private var filteredEntries: [DiagnosticLogEntry] {
        let base = logger.entries.reversed().filter { entry in
            switch selectedFilter {
            case .all:
                return true
            case .crashes:
                return entry.level == .crash
            case .errors:
                return entry.level == .error || entry.level == .warning
            case .normal:
                return entry.level == .info || entry.level == .game
            }
        }
        let q = searchText.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !q.isEmpty else { return Array(base) }
        return base.filter {
            $0.message.lowercased().contains(q)
                || $0.category.lowercased().contains(q)
                || ($0.details?.lowercased().contains(q) ?? false)
        }
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: RoyalTokens.Spacing.md) {
                healthSummaryCard
                    .padding(.horizontal, RoyalTokens.Spacing.lg)
                    .padding(.top, RoyalTokens.Spacing.xs)

                // 1-Tap Copy & Share Action Bar
                HStack(spacing: RoyalTokens.Spacing.sm) {
                    Button {
                        UIPasteboard.general.string = logger.buildShareableReport()
                        copiedConfirmation = true
                    } label: {
                        Label(
                            copiedConfirmation ? "Copied Full Log!" : "Copy Full Log",
                            systemImage: copiedConfirmation ? "checkmark.circle.fill" : "doc.on.doc.fill"
                        )
                        .font(.subheadline.weight(.bold))
                        .frame(maxWidth: .infinity, minHeight: 44)
                    }
                    .royalPrimaryButtonStyle(tint: copiedConfirmation ? RoyalTokens.successEmerald : RoyalTokens.burnishedGold)
                    .foregroundStyle(RoyalTokens.midnightBackdrop)

                    ShareLink(item: logger.plainTextLogURL) {
                        Label("Share", systemImage: "square.and.arrow.up")
                            .font(.subheadline.weight(.semibold))
                            .frame(minWidth: 88, minHeight: 44)
                    }
                    .royalSecondaryButtonStyle()
                }
                .padding(.horizontal, RoyalTokens.Spacing.lg)

                Picker("Log Filter", selection: $selectedFilter) {
                    ForEach(FilterTab.allCases) { tab in
                        Text(tabTitle(for: tab)).tag(tab)
                    }
                }
                .pickerStyle(.segmented)
                .padding(.horizontal, RoyalTokens.Spacing.lg)

                if filteredEntries.isEmpty {
                    Spacer()
                    VStack(spacing: RoyalTokens.Spacing.sm) {
                        Image(systemName: "checkmark.seal.fill")
                            .font(.system(size: 38))
                            .foregroundStyle(RoyalTokens.successEmerald)
                        Text("No \(selectedFilter.rawValue) Logs")
                            .font(.headline)
                            .foregroundStyle(RoyalTokens.champagneText)
                        Text("Crash traces, caught errors, and gameplay events appear here automatically.")
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                            .multilineTextAlignment(.center)
                            .padding(.horizontal, RoyalTokens.Spacing.xxl)
                    }
                    Spacer()
                } else {
                    List {
                        ForEach(filteredEntries) { entry in
                            LogEntryRow(entry: entry)
                                .listRowBackground(RoyalTokens.navyCard)
                        }
                    }
                    .listStyle(.plain)
                    .scrollContentBackground(.hidden)
                }
            }
            .background(RoyalTokens.midnightBackdrop.ignoresSafeArea())
            .searchable(text: $searchText, prompt: "Filter by category, error code, or stack")
            .navigationTitle("Diagnostic & Crash Logs")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button(role: .destructive) {
                        logger.clearAllLogs()
                        copiedConfirmation = false
                    } label: {
                        Text("Clear")
                            .foregroundStyle(RoyalTokens.dangerCrimson)
                    }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
            .onAppear {
                logger.markAllRead()
            }
        }
        .preferredColorScheme(.dark)
    }

    private var healthSummaryCard: some View {
        let crashCount = logger.entries.filter { $0.level == .crash }.count
        let errCount = logger.entries.filter { $0.level == .error }.count
        return VStack(alignment: .leading, spacing: 6) {
            HStack {
                Label("Runtime Health", systemImage: "stethoscope")
                    .font(.caption.weight(.bold))
                    .foregroundStyle(RoyalTokens.softGold)
                Spacer()
                Text("RAM Free: \(AppLogger.availableMemoryMB()) MB")
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(RoyalTokens.champagneText.opacity(0.8))
                    .monospacedDigit()
            }
            Text("Audio: \(audioStatusSummary)")
                .font(.caption2)
                .foregroundStyle(RoyalTokens.champagneText.opacity(0.85))
                .monospacedDigit()
            Text("Crashes: \(crashCount) • Errors: \(errCount) • Events: \(logger.entries.count)")
                .font(.caption2.weight(.semibold))
                .foregroundStyle(crashCount > 0 || errCount > 0 ? RoyalTokens.warningAmber : RoyalTokens.successEmerald)
                .monospacedDigit()
        }
        .padding(RoyalTokens.Spacing.md)
        .background(
            RoundedRectangle(cornerRadius: RoyalTokens.Radius.inner, style: .continuous)
                .fill(RoyalTokens.navyCard)
        )
        .overlay(
            RoundedRectangle(cornerRadius: RoyalTokens.Radius.inner, style: .continuous)
                .strokeBorder(RoyalTokens.subtleRim, lineWidth: 1)
        )
    }

    private func tabTitle(for tab: FilterTab) -> String {
        switch tab {
        case .all:
            return "All (\(logger.entries.count))"
        case .crashes:
            return "Crash (\(logger.entries.filter { $0.level == .crash }.count))"
        case .errors:
            return "Error (\(logger.entries.filter { $0.level == .error || $0.level == .warning }.count))"
        case .normal:
            return "Normal"
        }
    }
}

private struct LogEntryRow: View {
    let entry: DiagnosticLogEntry
    @State private var isExpanded: Bool = false

    private static let timeFormatter: DateFormatter = {
        let f = DateFormatter()
        f.dateFormat = "HH:mm:ss.SSS"
        return f
    }()

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 6) {
                Text(entry.level.rawValue)
                    .font(.caption2.weight(.bold))
                    .foregroundStyle(RoyalTokens.midnightBackdrop)
                    .padding(.horizontal, 6)
                    .padding(.vertical, 2)
                    .background(badgeColor, in: Capsule())

                Text(entry.category)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(RoyalTokens.softGold)

                Spacer()

                Text(Self.timeFormatter.string(from: entry.timestamp))
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                    .monospacedDigit()
            }

            Text(entry.message)
                .font(.footnote.weight(.medium))
                .foregroundStyle(RoyalTokens.champagneText)

            if let details = entry.details, !details.isEmpty {
                Button {
                    isExpanded.toggle()
                } label: {
                    Text(isExpanded ? "Hide Details / Stack Trace" : "Show Details / Stack Trace")
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(RoyalTokens.burnishedGold)
                }
                .buttonStyle(.plain)

                if isExpanded || entry.level == .crash || entry.level == .error {
                    Text(details)
                        .font(.system(.caption2, design: .monospaced))
                        .foregroundStyle(RoyalTokens.champagneText.opacity(0.82))
                        .textSelection(.enabled)
                        .padding(8)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(RoyalTokens.midnightBackdrop, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                }
            }
        }
        .padding(.vertical, 4)
    }

    private var badgeColor: Color {
        switch entry.level {
        case .crash: return RoyalTokens.dangerCrimson
        case .error: return Color.orange
        case .warning: return RoyalTokens.warningAmber
        case .game: return RoyalTokens.burnishedGold
        case .info: return Color(red: 0.45, green: 0.72, blue: 0.98)
        }
    }
}
