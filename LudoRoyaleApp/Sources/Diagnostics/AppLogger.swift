import Foundation
import UIKit
import Observation
import Darwin

enum LogLevel: String, Codable, CaseIterable, Sendable, Identifiable {
    case info = "INFO"
    case game = "GAME"
    case warning = "WARN"
    case error = "ERROR"
    case crash = "CRASH"

    var id: String { rawValue }
}

struct DiagnosticLogEntry: Codable, Sendable, Identifiable, Equatable {
    let id: UUID
    let timestamp: Date
    let level: LogLevel
    let category: String
    let message: String
    let details: String?

    init(
        id: UUID = UUID(),
        timestamp: Date = Date(),
        level: LogLevel,
        category: String,
        message: String,
        details: String? = nil
    ) {
        self.id = id
        self.timestamp = timestamp
        self.level = level
        self.category = category
        self.message = message
        self.details = details
    }
}

// MARK: - Zero-Capture @convention(c) Crash Handlers (iOS SDK & Swift 6 Safe)

nonisolated(unsafe) private var gUncaughtExceptionPath: String = ""
nonisolated(unsafe) private var gSignalCrashFD: Int32 = -1
nonisolated(unsafe) private var gBreadcrumbBytes: [UInt8] = Array("App Launch".utf8)
nonisolated(unsafe) private var gBreadcrumbLength: Int = 10

private func updateSignalBreadcrumb(_ text: String) {
    let utf8 = Array(text.prefix(200).utf8)
    gBreadcrumbBytes = utf8
    gBreadcrumbLength = utf8.count
}

private let ludoUncaughtExceptionHandler: @convention(c) (NSException) -> Void = { exception in
    let path = gUncaughtExceptionPath
    guard !path.isEmpty else { return }
    let stack = exception.callStackSymbols.joined(separator: "\n")
    let entry = DiagnosticLogEntry(
        level: .crash,
        category: "NSException",
        message: "\(exception.name.rawValue): \(exception.reason ?? "Unknown Objective-C exception")",
        details: "Call stack:\n\(stack)"
    )
    if let data = try? JSONEncoder().encode(entry) {
        try? data.write(to: URL(fileURLWithPath: path), options: [.atomic])
    }
}

private let ludoFatalSignalHandler: @convention(c) (Int32) -> Void = { sig in
    let fd = gSignalCrashFD
    if fd >= 0 {
        let prefix: StaticString = "\n=== FATAL POSIX SIGNAL CAPTURED ===\nSignal Code: "
        prefix.withUTF8Buffer { buf in
            _ = Darwin.write(fd, buf.baseAddress, buf.count)
        }

        var numBuf: (UInt8, UInt8, UInt8) = (0, 0, UInt8(ascii: "\n"))
        if sig >= 10 && sig < 100 {
            numBuf.0 = UInt8(48 + (sig / 10))
            numBuf.1 = UInt8(48 + (sig % 10))
            withUnsafePointer(to: &numBuf) { ptr in
                _ = Darwin.write(fd, ptr, 3)
            }
        } else if sig >= 0 && sig < 10 {
            numBuf.0 = UInt8(48 + sig)
            numBuf.1 = UInt8(ascii: "\n")
            withUnsafePointer(to: &numBuf) { ptr in
                _ = Darwin.write(fd, ptr, 2)
            }
        }

        let crumbHeader: StaticString = "Last Breadcrumb: "
        crumbHeader.withUTF8Buffer { buf in
            _ = Darwin.write(fd, buf.baseAddress, buf.count)
        }
        if gBreadcrumbLength > 0 {
            gBreadcrumbBytes.withUnsafeBufferPointer { ptr in
                if let base = ptr.baseAddress {
                    _ = Darwin.write(fd, base, min(gBreadcrumbLength, ptr.count))
                }
            }
        }
        let newline: StaticString = "\n"
        newline.withUTF8Buffer { buf in
            _ = Darwin.write(fd, buf.baseAddress, buf.count)
        }

        Darwin.fsync(fd)
        Darwin.close(fd)
        gSignalCrashFD = -1
    }
    Darwin.signal(sig, SIG_DFL)
    Darwin.raise(sig)
}

/// Built-in persistent Crash, Error, and Normal Operational Logger.
/// Captures Objective-C `NSException`s (like AVAudioEngine `-10868`), POSIX fatal signals,
/// unclean session exits, caught runtime errors, and normal gameplay/audio lifecycle events
/// into shareable reports ready to paste straight into Antigravity.
@MainActor
@Observable
final class AppLogger {
    static let shared = AppLogger()

    private(set) var entries: [DiagnosticLogEntry] = []
    private(set) var hasUnreadCrashOrError: Bool = false
    private(set) var lastBreadcrumb: String = "App Launch"

    private let maxEntries = 800
    private let entriesFileURL: URL
    let plainTextLogURL: URL
    private let uncaughtExceptionURL: URL
    private let signalCrashURL: URL
    private let sessionMarkerURL: URL

    private let isoFormatter: ISO8601DateFormatter = {
        let f = ISO8601DateFormatter()
        f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return f
    }()

    private init() {
        let docs = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first
            ?? FileManager.default.temporaryDirectory
        let dir = docs.appendingPathComponent("Logs", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)

        self.entriesFileURL = dir.appendingPathComponent("ludo_diagnostics.json")
        self.plainTextLogURL = dir.appendingPathComponent("ludo_royale_report.log")
        self.uncaughtExceptionURL = dir.appendingPathComponent("ludo_uncaught_exception.json")
        self.signalCrashURL = dir.appendingPathComponent("ludo_signal_crash.txt")
        self.sessionMarkerURL = dir.appendingPathComponent("ludo_active_session.txt")

        loadPersistedEntries()
        ingestPreviousCrashReportsIfPresent()
        installCrashHandlers()
        markSessionActive(breadcrumb: "Launch Initialization")

        let device = UIDevice.current
        let screen = UIScreen.main
        info(
            "Lifecycle",
            "Ludo Royale 1.1 (2) started on \(device.model) (\(device.systemName) \(device.systemVersion))",
            details: "Screen: \(Int(screen.bounds.width))x\(Int(screen.bounds.height)) @\(Int(screen.scale))x, MaxFPS: \(screen.maximumFramesPerSecond), AvailableRAM: \(Self.availableMemoryMB()) MB"
        )
    }

    // MARK: - Public Logging API

    func info(_ category: String, _ message: String, details: String? = nil) {
        append(level: .info, category: category, message: message, details: details)
    }

    func game(_ category: String, _ message: String, details: String? = nil) {
        lastBreadcrumb = "[\(category)] \(message)"
        updateSignalBreadcrumb(lastBreadcrumb)
        markSessionActive(breadcrumb: lastBreadcrumb)
        append(level: .game, category: category, message: message, details: details)
    }

    func warning(_ category: String, _ message: String, details: String? = nil) {
        append(level: .warning, category: category, message: message, details: details)
    }

    func error(
        _ category: String,
        _ message: String,
        error: Error? = nil,
        details: String? = nil,
        file: String = #fileID,
        line: Int = #line
    ) {
        var extra: [String] = ["Source: \(file):\(line)"]
        if let nsErr = error as NSError? {
            extra.append("NSError: domain=\(nsErr.domain) code=\(nsErr.code) desc=\(nsErr.localizedDescription)")
        }
        if let details, !details.isEmpty {
            extra.append(details)
        }
        hasUnreadCrashOrError = true
        append(level: .error, category: category, message: message, details: extra.joined(separator: "\n"))
    }

    func markAllRead() {
        hasUnreadCrashOrError = false
        writePlainTextReport()
    }

    func markCleanBackgroundOrExit() {
        try? FileManager.default.removeItem(at: sessionMarkerURL)
        persistToDisk()
    }

    func markForegroundActive() {
        markSessionActive(breadcrumb: lastBreadcrumb)
    }

    func clearAllLogs() {
        entries.removeAll()
        hasUnreadCrashOrError = false
        try? FileManager.default.removeItem(at: entriesFileURL)
        try? FileManager.default.removeItem(at: uncaughtExceptionURL)
        try? FileManager.default.removeItem(at: signalCrashURL)
        info("Logger", "Diagnostic logs cleared by user")
        writePlainTextReport()
    }

    func buildShareableReport() -> String {
        let device = UIDevice.current
        let screen = UIScreen.main
        var lines: [String] = []
        lines.append("====================================================")
        lines.append("LUDO ROYALE — DIAGNOSTIC, ERROR & CRASH REPORT")
        lines.append("====================================================")
        lines.append("Generated: \(isoFormatter.string(from: Date()))")
        lines.append("App Version: 1.1 (Build 2) — com.zayn.ludoroyale")
        lines.append("Device: \(device.model) — \(device.systemName) \(device.systemVersion)")
        lines.append("Display: \(Int(screen.bounds.width))x\(Int(screen.bounds.height)) @\(Int(screen.scale))x (Max \(screen.maximumFramesPerSecond) FPS)")
        lines.append("Available Memory: \(Self.availableMemoryMB()) MB")
        lines.append("Last Breadcrumb: \(lastBreadcrumb)")

        let crashes = entries.filter { $0.level == .crash }
        let errors = entries.filter { $0.level == .error || $0.level == .warning }
        lines.append("Summary: \(crashes.count) Crashes | \(errors.count) Errors/Warnings | \(entries.count) Total Entries")
        lines.append("")

        if !crashes.isEmpty {
            lines.append("--- CRASH LOGS ---")
            for c in crashes.suffix(10) {
                lines.append(formatEntry(c))
            }
            lines.append("")
        }

        if !errors.isEmpty {
            lines.append("--- ERROR & WARNING LOGS ---")
            for e in errors.suffix(30) {
                lines.append(formatEntry(e))
            }
            lines.append("")
        }

        lines.append("--- RECENT TIMELINE (LAST 250 EVENTS) ---")
        for item in entries.suffix(250) {
            lines.append(formatEntry(item))
        }
        return lines.joined(separator: "\n")
    }

    static func availableMemoryMB() -> Int {
        let bytes = os_proc_available_memory()
        return Int(bytes / (1024 * 1024))
    }

    // MARK: - Internal Persistence & Crash Ingestion

    private func append(level: LogLevel, category: String, message: String, details: String?) {
        let entry = DiagnosticLogEntry(
            level: level,
            category: category,
            message: message,
            details: details
        )
        entries.append(entry)
        if entries.count > maxEntries {
            entries.removeFirst(entries.count - maxEntries)
        }
        persistToDisk()
    }

    private func formatEntry(_ entry: DiagnosticLogEntry) -> String {
        let ts = isoFormatter.string(from: entry.timestamp)
        var base = "[\(ts)] [\(entry.level.rawValue)] [\(entry.category)] \(entry.message)"
        if let details = entry.details, !details.isEmpty {
            let indented = details
                .split(separator: "\n", omittingEmptySubsequences: false)
                .map { "    \($0)" }
                .joined(separator: "\n")
            base += "\n" + indented
        }
        return base
    }

    private func loadPersistedEntries() {
        guard FileManager.default.fileExists(atPath: entriesFileURL.path),
              let data = try? Data(contentsOf: entriesFileURL),
              let decoded = try? JSONDecoder().decode([DiagnosticLogEntry].self, from: data) else {
            return
        }
        entries = Array(decoded.suffix(maxEntries))
    }

    private func persistToDisk() {
        if let data = try? JSONEncoder().encode(entries) {
            try? data.write(to: entriesFileURL, options: [.atomic])
        }
        writePlainTextReport()
    }

    func writePlainTextReport() {
        let report = buildShareableReport()
        try? report.data(using: .utf8)?.write(to: plainTextLogURL, options: [.atomic])
    }

    private func markSessionActive(breadcrumb: String) {
        let stamp = "\(isoFormatter.string(from: Date())) | \(breadcrumb)"
        try? stamp.data(using: .utf8)?.write(to: sessionMarkerURL, options: [.atomic])
    }

    private func ingestPreviousCrashReportsIfPresent() {
        var foundCrash = false

        if FileManager.default.fileExists(atPath: uncaughtExceptionURL.path),
           let data = try? Data(contentsOf: uncaughtExceptionURL),
           let entry = try? JSONDecoder().decode(DiagnosticLogEntry.self, from: data) {
            entries.append(entry)
            foundCrash = true
            try? FileManager.default.removeItem(at: uncaughtExceptionURL)
        }

        if FileManager.default.fileExists(atPath: signalCrashURL.path),
           let rawText = try? String(contentsOf: signalCrashURL, encoding: .utf8) {
            let trimmed = rawText.trimmingCharacters(in: .whitespacesAndNewlines)
            if !trimmed.isEmpty {
                entries.append(
                    DiagnosticLogEntry(
                        level: .crash,
                        category: "SignalCrash",
                        message: "Previous session terminated via fatal POSIX signal",
                        details: trimmed
                    )
                )
                foundCrash = true
            }
            try? FileManager.default.removeItem(at: signalCrashURL)
        }

        if FileManager.default.fileExists(atPath: sessionMarkerURL.path),
           let marker = try? String(contentsOf: sessionMarkerURL, encoding: .utf8) {
            if !foundCrash {
                entries.append(
                    DiagnosticLogEntry(
                        level: .warning,
                        category: "SessionExit",
                        message: "Previous session ended without background transition (force-quit or container exit)",
                        details: "Last active breadcrumb: \(marker)"
                    )
                )
            }
            try? FileManager.default.removeItem(at: sessionMarkerURL)
        }

        if foundCrash {
            hasUnreadCrashOrError = true
            persistToDisk()
        }
    }

    private func installCrashHandlers() {
        gUncaughtExceptionPath = uncaughtExceptionURL.path
        NSSetUncaughtExceptionHandler(ludoUncaughtExceptionHandler)

        gSignalCrashFD = Darwin.open(signalCrashURL.path, O_WRONLY | O_CREAT | O_APPEND, 0o644)
        let signals: [Int32] = [SIGABRT, SIGSEGV, SIGBUS, SIGILL, SIGFPE, SIGTRAP]
        for sig in signals {
            Darwin.signal(sig, ludoFatalSignalHandler)
        }
    }
}
