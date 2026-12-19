import Foundation

enum Provider: String, CaseIterable, Identifiable {
    case openAI = "openai"
    case anthropic = "anthropic"
    case openAICompatible = "openai-compatible"
    case appleFoundation = "apple-foundation"
    case ollama = "ollama"
    case dashScope = "dash-scope"

    var id: String { rawValue }

    var title: String {
        switch self {
        case .openAI: return "OpenAI"
        case .anthropic: return "Anthropic (Claude)"
        case .openAICompatible: return "OpenAI-compatible"
        case .appleFoundation: return "Apple (On-Device)"
        case .ollama: return "Ollama (Local)"
        case .dashScope: return "Alibaba Cloud (Bailian)"
        }
    }

    var defaultBaseURL: String {
        switch self {
        case .openAI: return "https://api.openai.com"
        case .anthropic: return "https://api.anthropic.com"
        case .openAICompatible: return "https://api.deepseek.com"
        case .appleFoundation: return "" // on-device: no endpoint
        case .ollama: return "http://localhost:11434"
        case .dashScope: return "https://dashscope.aliyuncs.com/compatible-mode"
        }
    }

    /// OpenAI and OpenAI-compatible share the Chat Completions wire format.
    var usesChatCompletions: Bool { self != .anthropic }

    /// Apple's on-device model needs no API key, base URL, or model name — the
    /// Settings UI hides those fields and the request fields go unused.
    var isOnDevice: Bool { self == .appleFoundation }

    /// Local providers still speak a wire protocol but need no secret. Ollama
    /// listens on localhost with no key; the request goes out with a placeholder
    /// so the shared OpenAI-compatible service stays unchanged.
    var isKeyFree: Bool { self == .appleFoundation || self == .ollama }

    /// OpenAI and OpenAI-compatible share `/v1/chat/completions`, which is
    /// where thinking is controlled (`reasoning_effort` / `think`). Anthropic
    /// and the on-device model have different (or no) knobs. Ollama supports
    /// `think` on its hybrid models (qwen3 etc.), so we forward the setting.
    var supportsThinkingControl: Bool {
        switch self {
        case .openAI, .openAICompatible, .ollama: return true
        case .anthropic, .appleFoundation, .dashScope: return false
        }
    }
}
