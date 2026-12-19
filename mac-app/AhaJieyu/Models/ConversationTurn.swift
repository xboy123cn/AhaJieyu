import Foundation

/// One question/answer pair in the follow-up thread. The first turn is the
/// original translation; later turns are the user's follow-up questions.
struct ConversationTurn: Equatable {
    var question: String
    var answer: String
}

/// Expands a thread into the message array providers expect, oldest first.
enum ConversationHistory {
    static func messages(from turns: [ConversationTurn]) -> [ChatMessage] {
        turns.flatMap { turn in
            [ChatMessage.user(turn.question), ChatMessage.assistant(turn.answer)]
        }
    }
}
