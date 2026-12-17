import Foundation

/// A structured vocabulary card generated from a translation. Plain value type
/// (not a SwiftData model) — persistence is a simple append-only CSV file.
struct VocabCard: Equatable, Codable {
    var word: String
    var meaning: String
    var example: String
    var exampleTranslation: String
    var target: String
    var createdAt: Date
}
