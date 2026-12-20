import Foundation
import Testing
@testable import AhaJieyu

/// The live picker must only offer models that can serve BOTH core flows —
/// translation and 解惑/追问. qwen-mt-* only accepts a single user message and
/// rejects system/history, so offering it invites an HTTP 400 in 解惑.
@Suite("Model list filtering")
struct ModelListFilteringTests {
    @Test("translation-only and non-chat models are rejected")
    func unsupportedModels() {
        for model in ["qwen-mt-flash", "qwen-mt-plus", "Qwen-MT-Lite", "qwen-mt-uni",
                      "text-embedding-v3", "bge-large-zh", "qwen3-rerank-8b",
                      "gpt-4o-mini-tts", "speech-01-turbo", "whisper-1", "qwen-asr-flash"] {
            #expect(Provider.isChatCapableModel(model) == false, "\(model) should be hidden")
        }
    }

    @Test("ordinary chat models remain selectable")
    func supportedModels() {
        for model in ["deepseek-v4-flash", "deepseek-v4-pro", "MiniMax-M2", "qwen-plus",
                      "gpt-4o-mini", "claude-haiku-4-5", "qwen3:8b", "glm-4.5-air"] {
            #expect(Provider.isChatCapableModel(model) == true, "\(model) should be listed")
        }
    }

    @Test("parsed /v1/models keeps chat ids and drops translation-only ids")
    func parsedList() {
        let json = """
        {"data":[{"id":"qwen-plus"},{"id":"qwen-mt-flash"},{"id":"qwen-mt-plus"},{"id":"text-embedding-v3"},{"id":"qwen3:8b"}]}
        """
        let models = ModelListService.parse(Data(json.utf8)).map(\.name)
        #expect(models == ["qwen3:8b", "qwen-plus"])
        #expect(models.contains("qwen-mt-flash") == false)
        #expect(models.contains("text-embedding-v3") == false)
    }

    @Test("manually typed qwen-mt still uses the translation-only wire format")
    func manualEntryFallback() {
        let request = ChatRequest(baseURL: "", apiKey: "k", model: "qwen-mt-flash",
                                  system: "Translate into English.", user: "你好",
                                  targetLanguage: "English")
        let body = openAICompatibleRequestBody(request)
        let messages = body["messages"] as? [[String: String]]
        #expect(messages?.count == 1)
        #expect(messages?.first?["role"] == "user")
        #expect((body["translation_options"] as? [String: String])?["target_lang"] == "English")
    }
}
