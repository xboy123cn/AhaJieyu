import Foundation
import Testing
@testable import AhaJieyu

@Suite("Chat history serialization")
struct ChatHistorySerializationTests {
    private let history: [ChatMessage] = [
        .init(role: .user, content: "serendipity 是什么?"),
        .init(role: .assistant, content: "意外发现美好事物的运气"),
    ]

    private func request(history: [ChatMessage]) -> ChatRequest {
        ChatRequest(
            baseURL: "http://localhost", apiKey: "k", model: "m",
            system: "sys", user: "和 luck 区别?", thinking: .off, history: history
        )
    }

    private func roles(_ body: [String: Any]) -> [String] {
        (body["messages"] as? [[String: String]] ?? []).compactMap { $0["role"] }
    }

    private func contents(_ body: [String: Any]) -> [String] {
        (body["messages"] as? [[String: String]] ?? []).compactMap { $0["content"] }
    }

    @Test("OpenAI body includes history in order, current user last")
    func openAIIncludesHistory() {
        let body = openAICompatibleRequestBody(request(history: history))
        #expect(roles(body) == ["system", "user", "assistant", "user"])
        #expect(contents(body).last == "和 luck 区别?")
        #expect(contents(body)[1] == "serendipity 是什么?")
    }

    @Test("OpenAI body without history stays single-turn")
    func openAIWithoutHistory() {
        let body = openAICompatibleRequestBody(request(history: []))
        #expect(roles(body) == ["system", "user"])
    }

    @Test("Anthropic body keeps system separate and folds history into messages")
    func anthropicKeepsSystemSeparate() {
        let body = anthropicRequestBody(request(history: history))
        #expect(body["system"] as? String == "sys")
        #expect(roles(body) == ["user", "assistant", "user"])
    }

    @Test("Apple Foundation prompt is unchanged with empty history")
    func appleEmptyHistoryUnchanged() {
        #expect(appleFoundationPrompt(for: request(history: [])) == "和 luck 区别?")
    }

    @Test("Apple Foundation prompt folds history with role labels")
    func appleFoldsHistory() {
        let prompt = appleFoundationPrompt(for: request(history: history))
        #expect(prompt.contains("以下是之前的问答"))
        #expect(prompt.contains("用户: serendipity 是什么?"))
        #expect(prompt.contains("助手: 意外发现美好事物的运气"))
    }
}
