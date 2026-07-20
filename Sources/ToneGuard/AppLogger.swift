import AppKit
import Foundation

/// Local diagnostics only. Never pass user-entered text or matched phrases here.
@MainActor
final class AppLogger: ObservableObject {
    static let shared = AppLogger()
    @Published private(set) var entries: [String] = []

    private let formatter: ISO8601DateFormatter = {
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return formatter
    }()

    private init() { log("ToneGuard diagnostic session started.") }

    func log(_ message: String) {
        let line = "[\(formatter.string(from: .now))] \(message)"
        entries.append(line)
        if entries.count > 120 { entries.removeFirst(entries.count - 120) }
        appendToFile(line)
    }

    func copyToPasteboard() {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(entries.joined(separator: "\n"), forType: .string)
    }

    func revealLog() {
        guard let url = logURL() else { return }
        NSWorkspace.shared.activateFileViewerSelecting([url])
    }

    private func appendToFile(_ line: String) {
        guard let url = logURL() else { return }
        let data = Data((line + "\n").utf8)
        if !FileManager.default.fileExists(atPath: url.path) {
            FileManager.default.createFile(atPath: url.path, contents: data)
        } else if let handle = try? FileHandle(forWritingTo: url) {
            _ = try? handle.seekToEnd()
            try? handle.write(contentsOf: data)
            try? handle.close()
        }
    }

    private func logURL() -> URL? {
        guard let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first else { return nil }
        let directory = base.appendingPathComponent("ToneGuard/Logs", isDirectory: true)
        try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        return directory.appendingPathComponent("toneguard.log")
    }
}
