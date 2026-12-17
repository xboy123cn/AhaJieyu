import AppKit
import SwiftUI

/// Central app state. Shared singleton so the AppKit delegate (which handles
/// the URL scheme) and the SwiftUI scenes can talk to the same instance.
@MainActor
final class AppModel: ObservableObject {
    static let shared = AppModel()

    /// Editable source text shown in the window's "Original" field — the single
    /// source of truth for what gets translated. Filled by a PopClip / history
    /// hand-off, or typed/pasted directly in input mode.
    @Published var inputText: String = ""
    /// Currently selected action (translate / polish / summarize).
    @Published var mode: TranslationMode = .translate
    @Published var output: String = ""
    /// Last resolved destination shown in the window and sent to the prompt.
    @Published var destination: String = ""
    /// Per-window override. `nil` means detect (or prefill `defaultTarget`).
    private var destinationOverride: String?
    @Published var isLoading: Bool = false
    @Published var isCapturingScreenText: Bool = false
    @Published var errorText: String?
    @Published var errorSettingsDestination: ErrorSettingsDestination?
    @Published var isPinned: Bool = false
    /// Bumped to ask the view to move keyboard focus into the input field
    /// (e.g. when the window opens empty for a new translation).
    @Published var focusInputToken: Int = 0

    // --- Vocabulary tutor: multi-turn thread + generated card ---
    /// The follow-up thread. Turn 0 is the original translation's Q&A; later
    /// turns are the user's follow-up questions and the model's answers.
    @Published var turns: [ConversationTurn] = []
    @Published var followUpText: String = ""
    @Published var isFollowUpLoading: Bool = false
    @Published var generatedCard: VocabCard?
    /// Raw model reply when structured card parsing fails (shown verbatim).
    @Published var cardRawText: String?
    /// Brief confirmation after a card is written to the CSV.
    @Published var cardSavedToken: Int = 0

    private lazy var windowController = TranslationWindowController(model: self)
    private var task: Task<Void, Never>?
    private var followUpTask: Task<Void, Never>?
    private var cardTask: Task<Void, Never>?

    private init() {}

    /// Toggle "keep window on top".
    func togglePin() {
        isPinned.toggle()
        windowController.setPinned(isPinned)
    }

    /// Hide the floating translation window.
    func dismiss() {
        windowController.close()
    }

    /// Entry point for a hand-off from PopClip (or re-running a history item):
    /// fill the input with the supplied text and translate immediately.
    func handle(_ request: TranslationRequest) {
        inputText = request.text
        mode = request.mode
        windowController.present()
        // Put focus in the editable input (so it's ready to tweak/re-translate)
        // rather than letting a toolbar button take keyboard focus + focus ring.
        destinationOverride = nil
        focusInputToken &+= 1
        translate()
    }

    /// Open the window empty for manual input ("New Translation…"), then ask the
    /// view to focus the input field so the user can start typing right away.
    func newTranslation() {
        task?.cancel()
        followUpTask?.cancel()
        cardTask?.cancel()
        inputText = ""
        output = ""
        errorText = nil
        errorSettingsDestination = nil
        destinationOverride = nil
        destination = AppSettings.shared.defaultTarget
        isLoading = false
        clearTutorState()
        windowController.present()
        focusInputToken &+= 1
    }

    /// Reset all follow-up/card state. Called whenever a fresh translation begins.
    private func clearTutorState() {
        turns = []
        followUpText = ""
        isFollowUpLoading = false
        generatedCard = nil
        cardRawText = nil
    }

    /// Start a local screen-area OCR flow, then reuse the normal translation
    /// path once the selected region has been recognized.
    func captureScreenText() {
        guard !isCapturingScreenText else { return }
        guard ScreenCaptureService.hasScreenCaptureAccess else {
            showOCRFailure(ScreenCaptureServiceError.screenRecordingPermissionDenied)
            return
        }
        OCRSelectionWindowController.shared.beginSelection { [weak self] result in
            Task { @MainActor in
                await self?.handleOCRSelection(result)
            }
        }
    }

    /// Non-blank text on the general pasteboard, trimmed; `nil` when empty/none.
    /// Drives the empty window's "press ⇥ to paste" hint and the ⇥ shortcut.
    var clipboardText: String? {
        normalizedClipboardText(NSPasteboard.general.string(forType: .string))
    }

    /// ⇥ in the empty window: pull the clipboard in and translate immediately
    /// (same as a PopClip hand-off). No-op once the input has text or when the
    /// clipboard is empty, so a real Tab keeps working after the user types.
    func pasteClipboardAndTranslate() {
        guard inputText.isEmpty, let text = clipboardText else { return }
        inputText = text
        translate()
    }

    /// (Re)runs translation for the current input text and mode. Always cancels
    /// any in-flight request first, so clearing the input mid-stream (then a mode
    /// switch) doesn't leave a stale task running. No-op on blank input.
    func translate() {
        task?.cancel()
        followUpTask?.cancel()
        cardTask?.cancel()
        clearTutorState()
        let text = inputText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else {
            // Nothing to translate: clear any prior result so a stale output
            // doesn't linger under a now-changed mode label.
            output = ""
            errorText = nil
            errorSettingsDestination = nil
            if destinationOverride == nil {
                destination = AppSettings.shared.defaultTarget
            }
            isLoading = false
            return
        }
        output = ""
        errorText = nil
        errorSettingsDestination = nil
        isLoading = true

        let settings = AppSettings.shared
        let mode = self.mode
        let target = LanguageDetector.resolvedDestination(
            text: text,
            target: settings.defaultTarget,
            fallback: settings.fallbackLanguage,
            override: destinationOverride
        )
        destination = target
        // The on-device provider has no configurable model name; label it so
        // history doesn't show an unrelated, unused cloud model string.
        let modelName = settings.provider.isOnDevice ? "Apple On-Device" : settings.model
        let chat = ChatRequest(
            baseURL: settings.resolvedBaseURL(for: settings.provider),
            apiKey: settings.apiKey(for: settings.provider),
            model: modelName,
            system: mode.systemPrompt(target: target),
            user: text,
            thinking: settings.provider.supportsThinkingControl ? settings.thinking : .on
        )
        let service = ServiceFactory.make(for: settings.provider)

        task = Task { [weak self] in
            do {
                for try await delta in service.stream(chat) {
                    if Task.isCancelled { return }
                    self?.output += delta
                }
                if Task.isCancelled { return }
                let finalOutput = self?.output ?? ""
                if !finalOutput.isEmpty {
                    HistoryStore.shared.add(HistoryItem(
                        mode: mode,
                        sourceText: text,
                        outputText: finalOutput,
                        target: target,
                        provider: settings.provider,
                        model: modelName
                    ))
                    self?.turns.append(ConversationTurn(question: text, answer: finalOutput))
                }
            } catch {
                if Task.isCancelled { return }
                let message = (error as? LocalizedError)?.errorDescription ?? error.localizedDescription
                self?.errorText = message
                self?.errorSettingsDestination = .appSettings
            }
            self?.isLoading = false
        }
    }

    /// Switch mode (from the window picker). Re-run only when a translation is
    /// already on screen (a result or an error) or in flight, so picking a mode
    /// in a fresh, empty window doesn't fire an unwanted request.
    func setMode(_ newMode: TranslationMode) {
        guard mode != newMode else { return }
        mode = newMode
        if hasActiveTranslation { translate() }
    }

    /// Override the destination for this window. Re-run only when a translation
    /// is already on screen (a result or an error) or in flight — same gate as
    /// `setMode`. Does not write back to Settings.
    func setDestination(_ newDestination: String) {
        let trimmed = newDestination.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        let changed = trimmed != destination
        destination = trimmed
        destinationOverride = trimmed
        if changed && hasActiveTranslation { translate() }
    }

    private var hasActiveTranslation: Bool {
        isLoading || !output.isEmpty || errorText != nil
    }

    /// Whether the active provider is the on-device model (used by the UI to
    /// hint that follow-ups work better with a cloud model).
    var providerIsOnDevice: Bool {
        AppSettings.shared.provider.isOnDevice
    }

    // MARK: - Vocabulary tutor

    /// Builds a ChatRequest for a follow-up/card call from current settings.
    /// `history` and `user` are passed in so each flow controls its own context.
    private func tutorRequest(
        system: String,
        user: String,
        history: [ChatMessage],
        settings: AppSettings
    ) -> ChatRequest {
        let modelName = settings.provider.isOnDevice ? "Apple On-Device" : settings.model
        return ChatRequest(
            baseURL: settings.resolvedBaseURL(for: settings.provider),
            apiKey: settings.apiKey(for: settings.provider),
            model: modelName,
            system: system,
            user: user,
            thinking: settings.provider.supportsThinkingControl ? settings.thinking : .on,
            history: history
        )
    }

    /// Sends a follow-up question with the whole thread as context, streaming
    /// the answer into a new trailing turn. Requires a completed translation.
    func askFollowUp() {
        let question = followUpText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !question.isEmpty, !isLoading, !isFollowUpLoading, !turns.isEmpty else { return }

        followUpText = ""
        isFollowUpLoading = true
        errorText = nil

        let settings = AppSettings.shared
        let target = destination
        let history = ConversationHistory.messages(from: turns)
        let request = tutorRequest(
            system: VocabTutor.systemPrompt(target: target),
            user: question,
            history: history,
            settings: settings
        )
        let service = ServiceFactory.make(for: settings.provider)
        turns.append(ConversationTurn(question: question, answer: ""))
        let turnIndex = turns.count - 1

        followUpTask = Task { [weak self] in
            do {
                for try await delta in service.stream(request) {
                    if Task.isCancelled { return }
                    self?.turns[turnIndex].answer += delta
                }
            } catch {
                if Task.isCancelled { return }
                let message = (error as? LocalizedError)?.errorDescription ?? error.localizedDescription
                self?.errorText = message
            }
            self?.isFollowUpLoading = false
        }
    }

    /// Generates a structured vocab card from the current thread, streaming raw
    /// text and parsing it into `generatedCard` when done.
    func generateCard() {
        guard !isLoading, !isFollowUpLoading, !turns.isEmpty else { return }
        cardTask?.cancel()
        generatedCard = nil
        cardRawText = ""
        errorText = nil

        let settings = AppSettings.shared
        let target = destination
        let source = turns.map { "\($0.question)\n\($0.answer)" }.joined(separator: "\n\n")
        let request = tutorRequest(
            system: "你是一个词典助手，只输出符合要求的 JSON 对象，不要解释。",
            user: VocabTutor.cardUserPrompt(text: source, target: target),
            history: [],
            settings: settings
        )
        let service = ServiceFactory.make(for: settings.provider)

        cardTask = Task { [weak self] in
            do {
                var raw = ""
                for try await delta in service.stream(request) {
                    if Task.isCancelled { return }
                    raw += delta
                    self?.cardRawText = raw
                }
                if Task.isCancelled { return }
                self?.generatedCard = VocabCardParser.parse(raw, target: target)
            } catch {
                if Task.isCancelled { return }
                let message = (error as? LocalizedError)?.errorDescription ?? error.localizedDescription
                self?.errorText = message
            }
        }
    }

    /// Appends the generated card to the CSV export file. Errors stay in the UI
    /// via `errorText` rather than being thrown into the view.
    func addGeneratedCardToExport() {
        guard let card = generatedCard else { return }
        do {
            try CardExportStore.shared.append(card)
            errorText = nil
            cardSavedToken &+= 1
        } catch {
            errorText = "\(String(localized: "Couldn't save the card")): \(error.localizedDescription)"
        }
    }

    private func handleOCRSelection(_ result: OCRSelectionResult) async {
        switch result {
        case .cancelled:
            return
        case let .selected(region):
            await recognizeScreenText(in: region)
        }
    }

    private func recognizeScreenText(in region: OCRSelectionRegion) async {
        isCapturingScreenText = true
        defer { isCapturingScreenText = false }

        do {
            try await Task.sleep(for: .milliseconds(250))
            let image = try await ScreenCaptureService.captureImage(in: region)
            let result = try await OCRService.shared.recognizeText(in: image)
            handle(TranslationRequest(text: result.text, mode: mode))
        } catch {
            showOCRFailure(error)
        }
    }

    private func showOCRFailure(_ error: Error) {
        task?.cancel()
        followUpTask?.cancel()
        cardTask?.cancel()
        inputText = ""
        output = ""
        destinationOverride = nil
        destination = ""
        isLoading = false
        clearTutorState()
        errorText = (error as? LocalizedError)?.errorDescription ?? error.localizedDescription
        if let error = error as? ScreenCaptureServiceError, error == .screenRecordingPermissionDenied {
            errorSettingsDestination = .screenRecording
        } else {
            errorSettingsDestination = nil
        }
        windowController.present()
        focusInputToken &+= 1
    }
}

enum ErrorSettingsDestination {
    case appSettings
    case screenRecording
}

/// Normalize raw pasteboard text for the ⇥-paste shortcut: trim surrounding
/// whitespace/newlines and return `nil` when nothing meaningful remains (so a
/// blank or whitespace-only clipboard neither shows the hint nor fires ⇥).
/// A pure free function — like `trimmedBaseURL` — so the logic is unit-testable
/// without reaching into `NSPasteboard.general`.
func normalizedClipboardText(_ raw: String?) -> String? {
    let text = raw?.trimmingCharacters(in: .whitespacesAndNewlines)
    return (text?.isEmpty == false) ? text : nil
}
