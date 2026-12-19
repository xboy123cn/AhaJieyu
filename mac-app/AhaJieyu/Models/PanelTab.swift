import Foundation

/// The three panes of the floating window. Deliberately flat (no navigation
/// stack) so the window stays a single glass slab with one tap to switch.
enum PanelTab: String, CaseIterable, Identifiable {
    case translate
    case cards
    case clipboard

    var id: String { rawValue }

    /// 1-based position for the ⌘1/⌘2/⌘3 shortcuts and header hints.
    var position: Int {
        switch self {
        case .translate: return 1
        case .cards: return 2
        case .clipboard: return 3
        }
    }

    var title: String {
        switch self {
        case .translate: return "解语"
        case .cards: return "助记卡"
        case .clipboard: return String(localized: "Clipboard")
        }
    }

    var symbol: String {
        switch self {
        case .translate: return "character.bubble"
        case .cards: return "rectangle.on.rectangle"
        case .clipboard: return "paperclip"
        }
    }
}
