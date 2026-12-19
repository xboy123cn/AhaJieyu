import Foundation

/// A reusable text fragment in the "common phrases" clipboard pane. Plain
/// value type; the CSV file is the single source of truth, like vocab cards.
struct ClipboardSnippet: Equatable, Codable, Identifiable {
    var id: UUID = UUID()
    var text: String
    var createdAt: Date
}
