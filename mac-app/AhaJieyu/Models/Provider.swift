import Foundation

/// Every provider speaks OpenAI's `/v1/chat/completions` wire format except the
/// on-device Foundation Model. Named vendors are presets (URL + sensible model)
/// so translating doesn't accidentally pick a flagship reasoning model; the
/// `.compatible` case is the escape hatch for any other OpenAI-compatible host
/// (GLM, Moonshot, OpenRouter, a corporate gateway, ...).
enum Provider: String, CaseIterable, Identifiable {
    case deepSeek = "deepseek"
    case miniMax = "minimax"
    case qwen = "qwen"
    case openAI = "openai"
    case anthropic = "anthropic"
    case compatible = "compatible"
    case appleFoundation = "apple-foundation"
    case ollama = "ollama"

    /// Legacy storage values from before the provider lineup was reshaped.
    /// Reading them keeps existing installs from silently losing their settings.
    init?(rawValue: String) {
        switch rawValue {
        case "deepseek": self = .deepSeek
        case "minimax": self = .miniMax
        case "qwen": self = .qwen
        case "openai": self = .openAI
        case "anthropic", "claude": self = .anthropic
        case "compatible", "openai-compatible": self = .compatible
        case "apple-foundation": self = .appleFoundation
        case "ollama": self = .ollama
        case "dash-scope": self = .qwen // old Alibaba entry now presented as Qwen
        default: return nil
        }
    }

    var id: String { rawValue }

    var title: String {
        switch self {
        case .deepSeek: return "DeepSeek"
        case .miniMax: return "MiniMax"
        case .qwen: return "千问 · 阿里云百炼"
        case .openAI: return "OpenAI"
        case .anthropic: return "Claude"
        case .compatible: return String(localized: "Other compatible")
        case .appleFoundation: return "Apple (On-Device)"
        case .ollama: return "Ollama (Local)"
        }
    }

    /// Base URL preset. Vendors use the endpoint that speaks OpenAI chat
    /// completions, so one shared service handles every provider except Apple.
    var defaultBaseURL: String {
        switch self {
        case .deepSeek: return "https://api.deepseek.com"
        case .miniMax: return "https://api.minimax.cn"
        case .qwen: return "https://dashscope.aliyuncs.com/compatible-mode"
        case .openAI: return "https://api.openai.com"
        // Anthropic's OpenAI-compatibility layer lives at /v1, which
        // OpenAICompatibleService appends itself — hence no trailing /v1.
        case .anthropic: return "https://api.anthropic.com"
        case .compatible: return ""
        case .appleFoundation: return ""
        case .ollama: return "http://localhost:11434"
        }
    }

    /// Cheap/fast default model appropriate for one-line translation. Chosen
    /// deliberately: a flagship reasoning model would be slow and expensive
    /// for the app's core job. Users can always refresh the live list and pick.
    var defaultModel: String {
        switch self {
        case .deepSeek: return "deepseek-v4-flash"
        case .miniMax: return "MiniMax-M2"
        case .qwen: return "qwen-plus"
        case .openAI: return "gpt-4o-mini"
        case .anthropic: return "claude-haiku-4-5"
        case .compatible: return ""
        case .appleFoundation: return ""
        case .ollama: return "qwen3:8b"
        }
    }

    /// One-line hint shown in Settings under the model field.
    var modelHint: String {
        switch self {
        case .deepSeek: return "翻译推荐 deepseek-v4-flash；deepseek-v4-pro 更适合复杂推理，翻译偏慢偏贵。"
        case .miniMax: return "点「刷新模型」拉取你账号实际可用的模型名，按订阅填空，别照抄示例。"
        case .qwen: return "翻译推荐 qwen-plus。列表只显示能同时翻译和解惑的通用对话模型；语音朗读在下方音色里选「阿里云百炼」。"
        case .openAI: return "翻译推荐 gpt-4o-mini 这类小模型；o / reasoning 系列又快又贵，别用来做一句话翻译。"
        case .anthropic: return "通过 Claude 官方 OpenAI 兼容接口调用；翻译推荐 Haiku，Opus / Fable 是旗舰推理模型。"
        case .compatible: return "填任意 OpenAI 兼容服务（GLM、月之暗面、OpenRouter 等）的地址与模型，刷新后从列表选。"
        case .appleFoundation, .ollama: return ""
        }
    }

    var isOnDevice: Bool { self == .appleFoundation }

    /// Local providers still speak a wire protocol but need no secret. Ollama
    /// listens on localhost with no key; the request goes out with a placeholder
    /// so the shared OpenAI-compatible service stays unchanged.
    var isKeyFree: Bool { self == .appleFoundation || self == .ollama }

    /// Fields that disable thinking differ by vendor. Apple has no such knob;
    /// Claude's compatibility layer ignores reasoning_effort (thinking is on by
    /// default on Claude 5+), so there is nothing useful to toggle there either.
    var supportsThinkingControl: Bool {
        switch self {
        case .deepSeek, .compatible, .ollama: return true
        case .openAI, .anthropic, .miniMax, .qwen, .appleFoundation: return false
        }
    }

    /// Claude's OpenAI-compatibility layer rejects temperature < 1 and top_p
    /// other than 0.99 on Claude 4.7+ models. Omit sampling knobs for it.
    var omitsSamplingKnobs: Bool { self == .anthropic }

    /// Qwen-MT (qwen-mt-flash / plus / lite / uni) is a translation-only model:
    /// it accepts exactly one `user` message and rejects `system` roles and
    /// multi-turn history. Language goes via `translation_options` instead of
    /// a system prompt. Detected by model name, not provider.
    static func isTranslationOnlyModel(_ model: String) -> Bool {
        model.lowercased().contains("qwen-mt")
    }

    /// Models that can handle BOTH core flows — one-line translation and
    /// explanation/follow-ups. Translation-only endpoints (qwen-mt-*) reject
    /// system prompts and history, so picking one silently breaks 解惑/追问.
    /// Non-chat models (embeddings, rerankers, TTS/ASR, image/video generators)
    /// can't answer at all. Both are hidden from the live picker so users can't
    /// be misled into choosing a model that only half-works. Manual entry is
    /// still allowed, but Settings flags it.
    static func isChatCapableModel(_ model: String) -> Bool {
        let lower = model.lowercased().trimmingCharacters(in: .whitespacesAndNewlines)
        guard !lower.isEmpty else { return false }
        if isTranslationOnlyModel(lower) { return false }
        let nonChatMarkers = [
            "embedding", "rerank", "bge-", "cosyvoice", "speech-",
            "-tts", "tts-", "whisper", "-asr", "asr-",
            "dall-e", "qwen-image", "wanx", "image-generation", "video-generation"
        ]
        return !nonChatMarkers.contains { lower.contains($0) }
    }
}
