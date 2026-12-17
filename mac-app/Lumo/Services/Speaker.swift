import AVFoundation
import Foundation

/// Reads text aloud, either with a high-quality/local system voice or via
/// MiniMax's cloud TTS depending on the voice selected in Settings. Publishes
/// `isSpeaking`/`currentSource` so a specific speak button can show an active
/// "stop" state while *it* is playing.
@MainActor
final class Speaker: NSObject, ObservableObject {
    static let shared = Speaker()

    /// Which control started the current playback. Keyed on instead of the spoken
    /// text so the stop state stays correct even when two controls share the
    /// text or the text changes under a running playback (e.g. streamed output).
    enum Source: Equatable { case input, result, example }

    private let synthesizer = AVSpeechSynthesizer()
    /// Strong reference required while AVAudioPlayer plays a MiniMax clip.
    private var audioPlayer: AVAudioPlayer?
    /// Incremented on every speak()/stop() so a stale async TTS result cannot
    /// start playback after the user has switched voice or hit stop.
    private var playbackToken: UInt64 = 0

    @Published private(set) var isSpeaking = false
    /// The control whose text is currently playing (nil when idle).
    @Published private(set) var currentSource: Source?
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

    func speak(_ text: String, source: Source) {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }

        // Any new playback stops both engines and invalidates an in-flight
        // MinMax synthesis, so rapid successive taps never overlap.
        stopEngines()
        playbackToken &+= 1
        let token = playbackToken
        lastError = nil
        currentSource = source

        let option = VoiceOption.resolve(id: AppSettings.shared.voiceOptionID)
        if option.kind == .miniMax, let voiceId = resolvedVoiceId(for: option, text: trimmed) {
            speakWithMiniMax(trimmed, voiceId: voiceId, token: token, source: source)
        } else {
            speakWithSystem(trimmed, option: option, source: source)
        }
    }

    /// Stops playback on both engines. Public so Settings/voice changes can call it.
    func stop() {
        stopEngines()
        playbackToken &+= 1
        finishCurrent()
    }

    // MARK: - System voice path

    private func speakWithSystem(_ text: String, option: VoiceOption, source: Source) {
        let utterance = AVSpeechUtterance(string: text)
        if let identifier = option.systemIdentifier,
           option.kind == .systemHighQuality,
           let voice = AVSpeechSynthesisVoice(identifier: identifier) {
            utterance.voice = voice
        } else {
            utterance.voice = AVSpeechSynthesisVoice(language: LanguageDetector.isChinese(text) ? "zh-CN" : "en-US")
        }
        currentUtterance = utterance
        isSpeaking = true
        synthesizer.speak(utterance)
    }

    // MARK: - MiniMax TTS path

    /// Pick the actual voice id for the text language: a Chinese-configured
    /// voice reading English text uses the English voice, so example sentences
    /// sound right; and vice versa.
    private func resolvedVoiceId(for option: VoiceOption, text: String) -> String? {
        guard let configured = option.voiceId else { return nil }
        let isChinese = LanguageDetector.isChinese(text)
        let wantsChinese = option.language != "en"
        if wantsChinese == isChinese { return configured }
        // Language mismatch: prefer the matching-language MiniMax voice if one exists.
        let wanted: String = isChinese ? "zh" : "en"
        return VoiceOption.all.first {
            $0.kind == .miniMax && $0.language == wanted && $0.voiceId != configured
        }?.voiceId ?? configured
    }

    private func speakWithMiniMax(_ text: String, voiceId: String, token: UInt64, source: Source) {
        let settings = AppSettings.shared
        let apiKey = settings.apiKey(for: settings.provider)
        let baseURL = settings.resolvedBaseURL(for: settings.provider)
        isSpeaking = true

        Task { @MainActor in
            let data: Data
            do {
                data = try await MiniMaxTTSService().synthesize(text, voiceId: voiceId, apiKey: apiKey, baseURL: baseURL)
            } catch {
                guard token == self.playbackToken else { return }
                self.lastError = String(localized: "Read-aloud failed; using system voice") + ": \(error.localizedDescription)"
                // Fall back to the plain system voice so the tap still reads aloud.
                self.speakWithSystem(text, option: .systemDefault, source: source)
                return
            }
            guard token == self.playbackToken else { return }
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
        isSpeaking = false
    }

    private func finish(_ utterance: AVSpeechUtterance) {
        guard utterance === currentUtterance else { return }
        currentUtterance = nil
        audioPlayer = nil
        currentSource = nil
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
            self.isSpeaking = false
        }
    }
}
