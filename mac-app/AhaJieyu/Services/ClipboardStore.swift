import Foundation

/// Persists the "common phrases" clipboard pane to a CSV file, mirroring
/// CardExportStore. Import/export is the same file, so editing it in Numbers
/// or another tool works. Path is configurable in Settings.
@MainActor
final class ClipboardStore {
    nonisolated static let header = "text,created_at"

    let fileURL: URL

    init(fileURL: URL) {
        self.fileURL = fileURL
    }

    static var active: ClipboardStore {
        LegacyDataMigration.migrateDefaultCSV(named: "clipboard-phrases.csv")
        let override = AppSettings.shared.clipboardCSVPath
            .trimmingCharacters(in: .whitespacesAndNewlines)
        if !override.isEmpty {
            return ClipboardStore(fileURL: URL(fileURLWithPath: override))
        }
        let bundleID = Bundle.main.bundleIdentifier ?? "com.aha.jieyu"
        let dir = URL.applicationSupportDirectory.appending(path: bundleID, directoryHint: .isDirectory)
        return ClipboardStore(fileURL: dir.appending(path: "clipboard-phrases.csv"))
    }

    nonisolated static func csvLine(for snippet: ClipboardSnippet) -> String {
        CSVTable.line([
            snippet.text,
            ISO8601DateFormatter().string(from: snippet.createdAt),
        ])
    }

    func readAll() -> [ClipboardSnippet] {
        guard let text = try? String(contentsOf: fileURL, encoding: .utf8) else { return [] }
        let rows = CSVTable.parse(text)
        guard rows.count > 1 else { return [] }
        let formatter = ISO8601DateFormatter()
        return rows.dropFirst().compactMap { fields in
            guard let first = fields.first, !first.isEmpty else { return nil }
            let date = fields.count >= 2 ? (formatter.date(from: fields[1]) ?? Date()) : Date()
            return ClipboardSnippet(text: first, createdAt: date)
        }
    }

    func writeAll(_ snippets: [ClipboardSnippet]) throws {
        let fm = FileManager.default
        try fm.createDirectory(at: fileURL.deletingLastPathComponent(), withIntermediateDirectories: true)
        var lines = [Self.header]
        lines += snippets.map { Self.csvLine(for: $0) }
        try (lines.joined(separator: "\n") + "\n").write(to: fileURL, atomically: true, encoding: .utf8)
    }
}
