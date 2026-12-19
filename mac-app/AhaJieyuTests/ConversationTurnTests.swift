import Foundation
import Testing
@testable import AhaJieyu

@Suite("ConversationHistory")
struct ConversationTurnTests {
    @Test("turns expand to user and assistant pairs")
    func turnsExpandToPairs() {
        let turns = [
            ConversationTurn(question: "serendipity 是什么?", answer: "意外发现美好事物的运气"),
            ConversationTurn(question: "和 luck 区别?", answer: "更强调美好的偶然"),
        ]
        let messages = ConversationHistory.messages(from: turns)
        #expect(messages.count == 4)
        #expect(messages.map(\.role) == [.user, .assistant, .user, .assistant])
        #expect(messages[0].content == "serendipity 是什么?")
        #expect(messages[1].content == "意外发现美好事物的运气")
        #expect(messages[2].content == "和 luck 区别?")
        #expect(messages[3].content == "更强调美好的偶然")
    }

    @Test("empty turns produce empty history")
    func emptyTurns() {
        #expect(ConversationHistory.messages(from: []).isEmpty)
    }
}

@Suite("VocabTutor prompts")
struct VocabTutorTests {
    @Test("system prompt mentions target language")
    func systemPromptMentionsTarget() {
        #expect(VocabTutor.systemPrompt(target: "简体中文").contains("简体中文"))
    }

    @Test("card prompt asks for all JSON fields")
    func cardPromptAsksFields() {
        let prompt = VocabTutor.cardUserPrompt(text: "serendipity\n意外发现", target: "简体中文")
        #expect(prompt.contains("serendipity"))
        #expect(prompt.contains("word"))
        #expect(prompt.contains("meaning"))
        #expect(prompt.contains("example"))
        #expect(prompt.contains("exampleTranslation"))
    }
}
