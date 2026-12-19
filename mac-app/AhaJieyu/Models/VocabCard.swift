import Foundation

/// The two shelves inside 助记卡. 翻译页加入的归 `.vocab`（生词本），
/// 解惑页加入的归 `.concept`（概念），两者互不混放。Old CSV rows without a
/// category column default to `.vocab` so existing libraries keep working.
enum CardCategory: String, Codable, CaseIterable, Identifiable {
    case vocab
    case concept

    var id: String { rawValue }

    var title: String {
        switch self {
        case .vocab: return String(localized: "生词本")
        case .concept: return String(localized: "概念")
        }
    }
}

/// A source citation attached to a concept card, so a saved explanation keeps
/// its provenance (来源名 + 词条标题 + 「查看原文」永久链接).
struct CardSource: Codable, Equatable {
    var label: String
    var title: String
    var url: String
}

/// A structured vocabulary card. Plain value type (not a SwiftData model) —
/// persistence is an append-only CSV file. `category` separates 生词本 from
/// 概念; `sources` carries citations for concept cards. Both are optional so
/// older four/six-column CSV rows still decode as plain 生词本 cards.
struct VocabCard: Equatable, Codable {
    var word: String
    var meaning: String
    var example: String
    var exampleTranslation: String
    var target: String
    var createdAt: Date
    var category: CardCategory = .vocab
    var sources: [CardSource] = []
}
