import Foundation

/// Reads and appends cards in an always-growing CSV file. No SwiftData, no
/// migrations — the file is the single source of truth and can be imported into
/// any flashcard tool. The location is user-configurable in Settings; an empty
/// override falls back to the app's Application Support dir.
@MainActor
final class CardExportStore {
    /// Two extra columns over the original six: `category` (vocab/concept) and
    /// `sources` (JSON-encoded citations for concept cards). Old six-column
    /// files are still read as plain 生词本 cards.
    nonisolated static let header = "word,meaning,example,example_translation,target,created_at,category,sources"

    let fileURL: URL

    init(fileURL: URL) {
        self.fileURL = fileURL
    }

    /// Resolves the active path: a user-chosen file from Settings, or the
    /// default under Application Support. Kept as a computed value so changing
    /// the path in Settings takes effect immediately without a restart.
    static var active: CardExportStore {
        LegacyDataMigration.migrateDefaultCSV(named: "vocab-cards.csv")
        let override = AppSettings.shared.cardsCSVPath
            .trimmingCharacters(in: .whitespacesAndNewlines)
        if !override.isEmpty {
            return CardExportStore(fileURL: URL(fileURLWithPath: override))
        }
        let bundleID = Bundle.main.bundleIdentifier ?? "com.aha.jieyu"
        let dir = URL.applicationSupportDirectory.appending(path: bundleID, directoryHint: .isDirectory)
        return CardExportStore(fileURL: dir.appending(path: "vocab-cards.csv"))
    }

    /// Legacy singleton kept for callers/tests that don't need the override.
    static let shared: CardExportStore = {
        LegacyDataMigration.migrateDefaultCSV(named: "vocab-cards.csv")
        let bundleID = Bundle.main.bundleIdentifier ?? "com.aha.jieyu"
        let dir = URL.applicationSupportDirectory.appending(path: bundleID, directoryHint: .isDirectory)
        return CardExportStore(fileURL: dir.appending(path: "vocab-cards.csv"))
    }()

    /// Quotes every field; doubles internal quotes; newlines stay inside quotes.
    nonisolated static func csvLine(for card: VocabCard) -> String {
        CSVTable.line([
            card.word,
            card.meaning,
            card.example,
            card.exampleTranslation,
            card.target,
            ISO8601DateFormatter().string(from: card.createdAt),
            card.category.rawValue,
            Self.encodeSources(card.sources),
        ])
    }

    /// Sources are stored as one JSON string so commas / quotes inside URLs or
    /// titles can't corrupt the CSV column layout.
    nonisolated static func encodeSources(_ sources: [CardSource]) -> String {
        guard !sources.isEmpty,
              let data = try? JSONEncoder().encode(sources),
              let json = String(data: data, encoding: .utf8)
        else { return "" }
        return json
    }

    nonisolated static func decodeSources(_ raw: String) -> [CardSource] {
        guard !raw.isEmpty, let data = raw.data(using: .utf8),
              let sources = try? JSONDecoder().decode([CardSource].self, from: data)
        else { return [] }
        return sources
    }

    func append(_ card: VocabCard) throws {
        var cards = readAll()
        cards.append(card)
        try writeAll(cards)
    }

    /// Reads all cards, skipping the header and any malformed/short rows.
    /// Rows with only six fields are treated as legacy 生词本 cards.
    func readAll() -> [VocabCard] {
        guard let text = try? String(contentsOf: fileURL, encoding: .utf8) else { return [] }
        let rows = CSVTable.parse(text)
        guard rows.count > 1 else { return [] }
        let formatter = ISO8601DateFormatter()
        return rows.dropFirst().compactMap { fields in
            guard fields.count >= 5 else { return nil }
            let date = fields.count >= 6 ? (formatter.date(from: fields[5]) ?? Date()) : Date()
            let category = fields.count >= 7
                ? (CardCategory(rawValue: fields[6]) ?? .vocab)
                : .vocab
            let sources = fields.count >= 8 ? Self.decodeSources(fields[7]) : []
            return VocabCard(
                word: fields[0],
                meaning: fields[1],
                example: fields[2],
                exampleTranslation: fields[3],
                target: fields[4],
                createdAt: date,
                category: category,
                sources: sources
            )
        }
    }

    /// Overwrites the file with a full card list (used by CSV import/export).
    func writeAll(_ cards: [VocabCard]) throws {
        let fm = FileManager.default
        try fm.createDirectory(at: fileURL.deletingLastPathComponent(), withIntermediateDirectories: true)
        var lines = [Self.header]
        lines += cards.map { Self.csvLine(for: $0) }
        try (lines.joined(separator: "\n") + "\n").write(to: fileURL, atomically: true, encoding: .utf8)
    }

    func removeAll() throws {
        try writeAll([])
    }
}
