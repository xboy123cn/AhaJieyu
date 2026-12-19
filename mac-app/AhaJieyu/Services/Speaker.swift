import AVFoundation
import Foundation
import NaturalLanguage

/// Reads text aloud with one of two engines, chosen per button press:
/// a local system voice (offline, free) or an online model voice (MiniMax TTS).
/// Publishes `isSpeaking`/`currentSource`/`currentEngine` so each specific
/// speak button can show an active "stop" state while *it* is playing.
@MainActor
final class Speaker: NSObject, ObservableObject {
    static let shared = Speaker()

    /// Which control started the current playback. Keyed on instead of the spoken
    /// text so the stop state stays correct even when two controls share the
    /// text or the text changes under a running playback (e.g. streamed output).
    enum Source: Equatable {
        case input, result, example, sentence
        /// The Chinese explanation under a generated sentence.
        case explanation
        /// The Chinese translation of a generated sentence.
        case sentenceTranslation
        /// A specific field of a generated/saved vocab card. The key makes
        /// every line's buttons independent, so reading one line doesn't
        /// light up the others (and multiple cards never collide).
        case cardField(String)
        /// One line of a follow-up answer. Keyed by turn+line so each spoken
        /// sentence shows its own active state independently.
        case turnAnswer(String)
    }

    /// The two read-aloud engines exposed as separate buttons.
    enum Engine: String { case system, online }

    private let synthesizer = AVSpeechSynthesizer()
    /// Strong reference required while AVAudioPlayer plays a MiniMax clip.
    private var audioPlayer: AVAudioPlayer?
    /// Incremented on every speak()/stop() so a stale async TTS result cannot
    /// start playback after the user has switched voice or hit stop.
    private var playbackToken: UInt64 = 0
    /// Online TTS audio cache keyed by engine+voice+text. Re-tapping the same
    /// sentence replays instantly without re-billing the cloud service.
    private var audioCache: [String: Data] = [:]

    @Published private(set) var isSpeaking = false
    /// The control whose text is currently playing (nil when idle).
    @Published private(set) var currentSource: Source?
    /// Which engine is currently playing — drives the per-engine stop state.
    @Published private(set) var currentEngine: Engine?
    /// Visible feedback when a MiniMax request fails and we fall back.
    @Published var lastError: String?

    /// Identity of the in-flight utterance. The delegate clears state only when
    /// the finishing utterance is still the current one, so restarting playback
    /// (stop-then-speak) doesn't let the old cancel callback wipe the new state.
    private var currentUtterance: AVSpeechUtterance?

    override private init() {
        super.init()
        synthesizer.delegate = self
    }

    /// Start reading `text` with a specific engine. The engine is explicit from
    /// the button so "local" and "online" can be compared side by side.
    func speak(_ text: String, source: Source, engine: Engine) {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }

        // Any new playback stops both engines and invalidates an in-flight
        // TTS request, so rapid successive taps never overlap.
        stopEngines()
        playbackToken &+= 1
        let token = playbackToken
        lastError = nil
        currentSource = source
        currentEngine = engine

        switch engine {
        case .online:
            speakOnline(trimmed, token: token, source: source)
        case .system:
            speakWithSystem(trimmed, option: systemOption(), source: source)
        }
    }

    /// Stops playback on both engines. Public so Settings/voice changes can call it.
    func stop() {
        stopEngines()
        playbackToken &+= 1
        finishCurrent()
    }

    // MARK: - Voice selection

    /// Built-in + API-loaded voices, so stored custom ids resolve correctly.
    private var catalog: [VoiceOption] {
        VoiceOption.all + AppSettings.shared.customVoices
    }

    /// The system voice configured in Settings (enhanced/natural or default).
    private func systemOption() -> VoiceOption {
        let option = VoiceOption.resolve(id: AppSettings.shared.voiceOptionID, in: catalog)
        return option.kind == .systemHighQuality ? option : .systemDefault
    }

    /// The online voice configured in Settings (MiniMax or Alibaba). Falls back
    /// to a built-in MiniMax voice so the online button always has a usable id.
    private func onlineOption() -> VoiceOption {
        let option = VoiceOption.resolve(id: AppSettings.shared.voiceOptionID, in: catalog)
        if option.kind == .miniMax || option.kind == .dashScope { return option }
        return VoiceOption.resolve(id: "female-tianmei")
    }

    // MARK: - System voice path

    /// BCP-47 tag used to pick a system voice for the text's own language.
    /// Keeps Chinese on a Chinese voice and maps each common foreign language
    /// to its AVSpeech tag, so a Ukrainian sentence is read by uk-UA, not en-US.
    private static func systemLanguageTag(for text: String) -> String {
        let recognizer = NLLanguageRecognizer()
        recognizer.processString(text)
        let code = recognizer.dominantLanguage?.rawValue.lowercased() ?? ""

        // NLLanguage codes -> AVSpeechSynthesisVoice BCP-47 tags.
        let tagMap: [String: String] = [
            "zh-hans": "zh-CN", "zh-hant": "zh-TW",
            "en": "en-US", "ja": "ja-JP", "ko": "ko-KR",
            "fr": "fr-FR", "de": "de-DE", "es": "es-ES", "it": "it-IT",
            "pt": "pt-PT", "ru": "ru-RU", "uk": "uk-UA", "pl": "pl-PL",
            "tr": "tr-TR", "ar": "ar-SA", "hi": "hi-IN", "th": "th-TH",
            "vi": "vi-VN", "nl": "nl-NL", "sv": "sv-SE", "da": "da-DK",
            "fi": "fi-FI", "no": "nb-NO", "cs": "cs-CZ", "el": "el-GR",
            "he": "he-IL", "id": "id-ID", "ro": "ro-RO", "hu": "hu-HU",
        ]
        if let tag = tagMap[code],
           AVSpeechSynthesisVoice(language: tag) != nil {
            return tag
        }
        // Known language but no exact voice installed: let AVSpeech resolve the
        // bare code; otherwise fall back to the locale-appropriate default.
        if !code.isEmpty, AVSpeechSynthesisVoice(language: code) != nil {
            return code
        }
        return LanguageDetector.isChinese(text) ? "zh-CN" : "en-US"
    }

    private func speakWithSystem(_ text: String, option: VoiceOption, source: Source) {
        let utterance = AVSpeechUtterance(string: text)
        if let identifier = option.systemIdentifier,
           option.kind == .systemHighQuality,
           let voice = AVSpeechSynthesisVoice(identifier: identifier) {
            utterance.voice = voice
        } else {
            // Match the system voice to the text's language so foreign-language
            // sentences (e.g. Ukrainian) are pronounced with the correct voice
            // instead of a default en-US voice reading Cyrillic as English.
            utterance.voice = AVSpeechSynthesisVoice(language: Self.systemLanguageTag(for: text))
        }
        currentUtterance = utterance
        isSpeaking = true
        synthesizer.speak(utterance)
    }

    // MARK: - Online TTS path (MiniMax or Alibaba, chosen by the selected voice)

    /// Caching key: backend + exact voice id + text. Re-tapping the same line
    /// plays the cached audio instead of generating (and billing) it again.
    private func cacheKey(option: VoiceOption, text: String) -> String {
        "\(option.kind.rawValue)|\(option.voiceId ?? "")|\(text)"
    }

    private func speakOnline(_ text: String, token: UInt64, source: Source) {
        let settings = AppSettings.shared
        let option = onlineOption()
        guard let voiceId = option.voiceId else {
            speakWithSystem(text, option: .systemDefault, source: source)
            return
        }

        // Respect the user's exact voice choice. No language-based override:
        // a selected male voice must stay that voice even for English text.
        let key = cacheKey(option: option, text: text)
        if let cached = audioCache[key] {
            playMP3(cached, token: token)
            return
        }

        // TTS is a separate service from the chat provider. MiniMax voices use
        // the OpenAI-compatible slot; Alibaba voices use the dashScope slot.
        let isAlibaba = option.kind == .dashScope
        let provider: Provider = isAlibaba ? .dashScope : .openAICompatible
        let apiKey = settings.apiKey(for: provider)
        let baseURL = settings.resolvedBaseURL(for: provider)
        guard !apiKey.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            let name = isAlibaba ? "阿里云百炼" : "MiniMax"
            lastError = "在线朗读需要 \(name) API Key，请在设置里填写"
            speakWithSystem(text, option: .systemDefault, source: source)
            return
        }
        isSpeaking = true

        Task { @MainActor in
            let data: Data
            do {
                if isAlibaba {
                    data = try await DashScopeTTSService().synthesize(
                        text, voice: voiceId, apiKey: apiKey, baseURL: baseURL
                    )
                } else {
                    data = try await MiniMaxTTSService().synthesize(
                        text, voiceId: voiceId, apiKey: apiKey, baseURL: baseURL
                    )
                }
            } catch {
                guard token == self.playbackToken else { return }
                self.lastError = String(localized: "在线朗读失败，已改用本机朗读") + ": \(error.localizedDescription)"
                self.speakWithSystem(text, option: .systemDefault, source: source)
                return
            }
            guard token == self.playbackToken else { return }
            self.audioCache[key] = data
            self.playMP3(data, token: token)
        }
    }

    private func playMP3(_ data: Data, token: UInt64) {
        do {
            let player = try AVAudioPlayer(data: data)
            player.delegate = self
            player.prepareToPlay()
            audioPlayer = player
            isSpeaking = true
            player.play()
        } catch {
            guard token == playbackToken else { return }
            lastError = error.localizedDescription
            finishCurrent()
        }
    }

    // MARK: - State helpers

    private func stopEngines() {
        if synthesizer.isSpeaking { synthesizer.stopSpeaking(at: .immediate) }
        audioPlayer?.stop()
        audioPlayer = nil
    }

    private func finishCurrent() {
        currentUtterance = nil
        currentSource = nil
        currentEngine = nil
        isSpeaking = false
    }

    private func finish(_ utterance: AVSpeechUtterance) {
        guard utterance === currentUtterance else { return }
        currentUtterance = nil
        audioPlayer = nil
        currentSource = nil
        currentEngine = nil
        isSpeaking = false
    }
}

// MARK: - Delegates

extension Speaker: AVSpeechSynthesizerDelegate {
    nonisolated func speechSynthesizer(_: AVSpeechSynthesizer, didFinish utterance: AVSpeechUtterance) {
        Task { @MainActor in self.finish(utterance) }
    }

    nonisolated func speechSynthesizer(_: AVSpeechSynthesizer, didCancel utterance: AVSpeechUtterance) {
        Task { @MainActor in self.finish(utterance) }
    }
}

extension Speaker: AVAudioPlayerDelegate {
    nonisolated func audioPlayerDidFinishPlaying(_ player: AVAudioPlayer, successfully flag: Bool) {
        Task { @MainActor in
            guard player === self.audioPlayer else { return }
            self.audioPlayer = nil
            self.currentSource = nil
            self.currentEngine = nil
            self.isSpeaking = false
        }
    }
}
