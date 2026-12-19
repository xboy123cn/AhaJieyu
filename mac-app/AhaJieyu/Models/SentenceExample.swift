import Foundation

/// A sentence made from the queried word/phrase, its Chinese translation and
/// its usage explanation. Produced by the "造句" button on the translate pane.
/// Plain value type. `translation` defaults to empty for older/plain replies.
struct SentenceExample: Equatable {
    var sentence: String
    var translation: String = ""
    var explanation: String
}
