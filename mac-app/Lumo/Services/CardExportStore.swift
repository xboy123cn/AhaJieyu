import Foundation

/// Appends vocabulary cards to an always-growing CSV file. No SwiftData, no
/// migrations — the file is the single source of truth and can be imported into
/// any flashcard tool.
@MainActor
final class CardExportStore {
    nonisolated static let header = "word,meaning,example,example_translation,target,created_at"

    let fileURL: URL

    init(fileURL: URL) {
        self.fileURL = fileURL
    }

    static let shared: CardExportStore = {
        let bundleID = Bundle.main.bundleIdentifier ?? "com.iuhoay.lumo"
        let dir = URL.applicationSupportDirectory.appending(path: bundleID, directoryHint: .isDirectory)
        return CardExportStore(fileURL: dir.appending(path: "vocab-cards.csv"))
    }()

    /// Quotes every field; doubles internal quotes; newlines stay inside quotes.
    nonisolated static func csvLine(for card: VocabCard) -> String {
        let fields = [
            card.word,
            card.meaning,
            card.example,
            card.exampleTranslation,
            card.target,
            ISO8601DateFormatter().string(from: card.createdAt),
        ]
        return fields.map { Self.quote($0) }.joined(separator: ",")
    }

    nonisolated private static func quote(_ value: String) -> String {
        let escaped = value.replacingOccurrences(of: "\"", with: "\"\"")
        return "\"\(escaped)\""
    }

    func append(_ card: VocabCard) throws {
        let fm = FileManager.default
        try fm.createDirectory(at: fileURL.deletingLastPathComponent(), withIntermediateDirectories: true)

        let existing = (try? String(contentsOf: fileURL, encoding: .utf8)) ?? ""
        var content = existing
        if existing.isEmpty { content += Self.header + "\n" }
        content += Self.csvLine(for: card) + "\n"
        try content.write(to: fileURL, atomically: true, encoding: .utf8)
    }
}
