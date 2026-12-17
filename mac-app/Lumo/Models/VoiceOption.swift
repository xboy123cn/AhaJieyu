import Foundation

/// Where a read-aloud voice comes from: MiniMax cloud TTS, a high-quality
/// system voice, or the plain system default (zero-cost offline fallback).
enum VoiceKind: String {
    case miniMax
    case systemHighQuality
    case systemDefault
}

/// A selectable read-aloud voice. Stored by `id` in UserDefaults; the metadata
/// drives both the Settings picker and the Speaker's engine selection.
struct VoiceOption: Equatable {
    var id: String
    var title: String
    var kind: VoiceKind
    /// MiniMax `voice_id` — set only for `.miniMax`.
    var voiceId: String?
    /// AVSpeechSynthesisVoice identifier — set only for `.systemHighQuality`.
    var systemIdentifier: String?
    /// "zh" or "en", used to pick the right MiniMax voice for the text language.
    var language: String?

    /// Localization key for the display name (resolved via `String(localized:)`).
    var titleKey: String { title }

    static let systemDefault = VoiceOption(
        id: "systemDefault", title: "System default", kind: .systemDefault
    )

    /// All voices shown in Settings: MiniMax cloud, high-quality system, default.
    static let all: [VoiceOption] = [
        // MiniMax 真人音色（订阅 Key 实测可用 2026-12-17）
        VoiceOption(id: "female-tianmei", title: "Sweet female voice", kind: .miniMax,
                    voiceId: "female-tianmei", language: "zh"),
        VoiceOption(id: "male-qn-qingse", title: "Young male voice", kind: .miniMax,
                    voiceId: "male-qn-qingse", language: "zh"),
        VoiceOption(id: "female-chengshu", title: "Mature female voice", kind: .miniMax,
                    voiceId: "female-chengshu", language: "zh"),
        VoiceOption(id: "male-qn-jingying", title: "Elite male voice", kind: .miniMax,
                    voiceId: "male-qn-jingying", language: "zh"),
        VoiceOption(id: "English_Graceful_Lady", title: "English female voice", kind: .miniMax,
                    voiceId: "English_Graceful_Lady", language: "en"),
        // 系统高质量声（本机实测 enhanced，离线免费）
        VoiceOption(id: "sys-linfei", title: "Siri natural voice", kind: .systemHighQuality,
                    systemIdentifier: "com.apple.siri.natural.Linfei", language: "zh"),
        VoiceOption(id: "sys-neural", title: "Enhanced female voice", kind: .systemHighQuality,
                    systemIdentifier: "com.apple.ttsbundle.gryphon-neural_zh-CN-D_zh-CN_premium", language: "zh"),
        // 系统默认（按语言自动挑普通声）
        .systemDefault,
    ]

    /// Resolve a stored id, falling back to the safe default on unknown values.
    static func resolve(id: String) -> VoiceOption {
        all.first { $0.id == id } ?? .systemDefault
    }
}
