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
    /// Which of the three window panes is visible.
    @Published var activeTab: PanelTab = .translate
    /// Currently selected action (translate / polish / summarize).
    @Published var mode: TranslationMode = .translate
    @Published var output: String = ""
    /// 解惑模式下的可信参考来源（维基百科 / 维基词典 / 萌典）。仅当模式为
    /// `.summarize` 时填充；其余模式恒为空，避免污染普通翻译结果。
    @Published var wikiSources: [WikiSourceEntry] = []
    /// True while the reference sources are being fetched (解惑模式)。
    @Published var isWikiLoading: Bool = false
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
    /// Brief confirmation after a manually added / directly added card lands
    /// in the vocabulary pane.
    @Published var manualCardAddedToken: Int = 0

    // --- Sentence maker: "造句" button on the translate pane ---
    /// Example sentence built from the current input word/phrase.
    @Published var sentenceExample: SentenceExample?
    /// Raw model reply when sentence JSON parsing fails (shown verbatim).
    @Published var sentenceRawText: String?
    @Published var isSentenceLoading: Bool = false
    /// Increments every tap so the prompt rotates the scenario — repeated taps
    /// produce different sentences instead of the same low-temperature output.
    private var sentenceVariant: Int = 0

    // --- Cards library + common-phrase clipboard (CSV-backed panes) ---
    @Published var savedCards: [VocabCard] = []
    @Published var savedSnippets: [ClipboardSnippet] = []
    /// Index of the card whose follow-up thread is shown in the Cards pane.
    /// Index (not UUID) because CSV round-trips have no stable id column.
    @Published var selectedCardIndex: Int?
    /// Follow-up thread bound to the selected card (separate from the translate
    /// pane's `turns`, so switching tabs never mixes two conversations).
    @Published var cardTurns: [ConversationTurn] = []
    @Published var cardFollowUpText: String = ""
    @Published var isCardFollowUpLoading: Bool = false
    /// Brief confirmation after a snippet is copied to the system pasteboard.
    @Published var snippetCopiedToken: Int = 0

    private lazy var windowController = TranslationWindowController(model: self)
    private var task: Task<Void, Never>?
    private var followUpTask: Task<Void, Never>?
    private var cardTask: Task<Void, Never>?
    private var sentenceTask: Task<Void, Never>?
    /// 解惑参考来源抓取任务，独立于主 LLM 流；单源失败不影响其他源。
    private var wikiTask: Task<Void, Never>?
    /// Debounced auto-translate task for pasted/typed input.
    private var autoTranslateTask: Task<Void, Never>?
    /// Last input that already triggered a translation — prevents the
    /// programmatic hand-off path from firing a second debounced request.
    private var lastAutoTranslatedInput: String = ""

    private init() {}

    /// Toggle "keep window on top".
    func togglePin() {
        isPinned.toggle()
        windowController.setPinned(isPinned)
    }

    /// Show the floating window without changing its content (menu-bar tab jumps).
    func windowPresent() {
        windowController.present()
    }

    /// Hide the floating translation window.
    func dismiss() {
        windowController.close()
    }

    /// Entry point for a hand-off from PopClip (or re-running a history item):
    /// fill the input with the supplied text and translate immediately.
    func handle(_ request: TranslationRequest) {
        activeTab = .translate
        inputText = request.text
        // Programmatic hand-offs translate synchronously; record it so the
        // input-change observer doesn't fire a duplicate debounced request.
        lastAutoTranslatedInput = request.text.trimmingCharacters(in: .whitespacesAndNewlines)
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
        activeTab = .translate
        task?.cancel()
        followUpTask?.cancel()
        cardTask?.cancel()
        sentenceTask?.cancel()
        wikiTask?.cancel()
        autoTranslateTask?.cancel()
        lastAutoTranslatedInput = ""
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
        sentenceTask?.cancel()
        sentenceExample = nil
        sentenceRawText = nil
        isSentenceLoading = false
        wikiTask?.cancel()
        wikiSources = []
        isWikiLoading = false
    }

    /// Start a local screen-area OCR flow, then reuse the normal translation
    /// path once the selected region has been recognized.
    func captureScreenText() {
        guard !isCapturingScreenText else { return }
        // Preflight first; if not yet granted, actively request it so macOS
        // shows the authorization dialog right here. Only fall back to the
        // "go to System Settings" message if the user actually denied it.
        if !ScreenCaptureService.hasScreenCaptureAccess,
           !ScreenCaptureService.requestScreenCaptureAccess() {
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

    /// Hand-off from the clipboard monitor: text the user copied in another
    /// app while the panel was open. Fills the input and translates at once,
    /// switching back to the translate pane if another pane was active.
    func applySelectedText(_ text: String) {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        activeTab = .translate
        inputText = trimmed
        // Treat as a programmatic hand-off so the debounced input observer
        // doesn't fire a duplicate request alongside the explicit translate().
        lastAutoTranslatedInput = trimmed
        translate()
    }

    /// Switch window pane. Cards/clipboard panes fresh-load their CSV on entry
    /// so external edits (Numbers, another device) show up without a restart.
    func setTab(_ tab: PanelTab) {
        guard activeTab != tab else { return }
        activeTab = tab
        switch tab {
        case .cards: reloadCards()
        case .clipboard: reloadSnippets()
        case .translate: break
        }
    }

    /// Called from the input field's onChange. Debounced so pasted text starts
    /// translating on its own after a short pause — no Run click needed — while
    /// still allowing the user to keep typing without firing a request per key.
    /// Skips programmatic hand-offs (PopClip/OCR/Tab-paste already translated)
    /// and empty input.
    func scheduleAutoTranslate() {
        let text = inputText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty, text != lastAutoTranslatedInput else { return }
        autoTranslateTask?.cancel()
        autoTranslateTask = Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(500))
            guard !Task.isCancelled else { return }
            await self?.runAutoTranslate(text)
        }
    }

    private func runAutoTranslate(_ text: String) async {
        let current = inputText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard current == text, current != lastAutoTranslatedInput else { return }
        translate()
    }

    /// (Re)runs translation for the current input text and mode. Always cancels
    /// any in-flight request first, so clearing the input mid-stream (then a mode
    /// switch) doesn't leave a stale task running. No-op on blank input.
    func translate() {
        task?.cancel()
        followUpTask?.cancel()
        cardTask?.cancel()
        wikiTask?.cancel()
        autoTranslateTask?.cancel()
        clearTutorState()
        let text = inputText.trimmingCharacters(in: .whitespacesAndNewlines)
        lastAutoTranslatedInput = text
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

        // 解惑模式：并行拉取可信参考来源（维基百科/维基词典/萌典）。
        // 固定使用中文 source，查询词即用户原文；单源失败不影响显示。
        // 与主 LLM 流完全解耦，主线程只做一次轻量状态回写。
        if self.mode == .summarize {
            wikiSources = []
            isWikiLoading = true
            let queryTerm = text
            wikiTask = Task { [weak self] in
                let entries = await WikiSourceService.fetchAll(term: queryTerm)
                guard !Task.isCancelled else { return }
                await MainActor.run {
                    guard !Task.isCancelled else { return }
                    self?.wikiSources = entries
                    self?.isWikiLoading = false
                }
            }
        } else {
            wikiSources = []
            isWikiLoading = false
        }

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
            thinking: settings.provider.supportsThinkingControl ? settings.thinking : .on,
            provider: settings.provider,
            targetLanguage: target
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
            provider: settings.provider,
            history: history,
            targetLanguage: settings.defaultTarget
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
            system: VocabTutor.systemPrompt(target: target,
                                            answerLanguage: settings.followUpAnswerLanguage),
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

    /// Builds one natural example sentence from the text currently in the
    /// input box, plus an explanation in the destination language. Independent
    /// of the follow-up/card thread so it can run on a fresh single word too.
    func makeSentence() {
        let text = inputText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty, !isLoading, !isSentenceLoading else { return }
        sentenceTask?.cancel()
        sentenceExample = nil
        sentenceRawText = ""
        isSentenceLoading = true
        errorText = nil

        let settings = AppSettings.shared
        let target = destination.isEmpty ? settings.defaultTarget : destination
        sentenceVariant &+= 1
        let request = tutorRequest(
            system: VocabTutor.sentenceSystemPrompt,
            user: VocabTutor.sentenceUserPrompt(text: text, target: target, variant: sentenceVariant),
            history: [],
            settings: settings
        )
        let service = ServiceFactory.make(for: settings.provider)

        sentenceTask = Task { [weak self] in
            do {
                var raw = ""
                for try await delta in service.stream(request) {
                    if Task.isCancelled { return }
                    raw += delta
                    self?.sentenceRawText = raw
                }
                if Task.isCancelled { return }
                self?.sentenceExample = SentenceParser.parse(raw)
            } catch {
                if Task.isCancelled { return }
                let message = (error as? LocalizedError)?.errorDescription ?? error.localizedDescription
                self?.errorText = message
            }
            self?.isSentenceLoading = false
        }
    }

    /// Appends the generated card to the CSV export file. Errors stay in the UI
    /// via `errorText` rather than being thrown into the view.
    func addGeneratedCardToExport() {
        guard let card = generatedCard else { return }
        do {
            try CardExportStore.active.append(card)
            reloadCards()
            errorText = nil
            cardSavedToken &+= 1
        } catch {
            errorText = "\(String(localized: "Couldn't save the card")): \(error.localizedDescription)"
        }
    }

    /// One-tap "加入助记卡". Where the card lands depends on the current mode:
    ///   · 解惑 (.summarize) → 概念 shelf, with the full explanation plus its
    ///     source citations so the entry can be traced back later.
    ///   · everything else → 生词本 shelf. A generated sentence (if present)
    ///     is carried along; otherwise the plain original + translation is used.
    @discardableResult
    func addMnemonicCard() -> Bool {
        let word = inputText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !word.isEmpty else { return false }

        if mode == .summarize {
            let body = ResultSegment.spokenText(turns.first?.answer ?? output)
                .trimmingCharacters(in: .whitespacesAndNewlines)
            guard !body.isEmpty else { return false }
            let citations = wikiSources.map { entry in
                CardSource(label: entry.kind.label, title: entry.title,
                           url: entry.pageURL?.absoluteString ?? "")
            }
            let card = VocabCard(
                word: word,
                meaning: body,
                example: "",
                exampleTranslation: "",
                target: destination,
                createdAt: Date(),
                category: .concept,
                sources: citations
            )
            return addCardDirectly(card)
        }

        let meaning = ResultSegment.spokenText(output).trimmingCharacters(in: .whitespacesAndNewlines)
        guard !meaning.isEmpty else { return false }
        let example = sentenceExample?.sentence.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let exampleTranslation = sentenceExample?.translation.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let card = VocabCard(
            word: word,
            meaning: meaning,
            example: example,
            exampleTranslation: exampleTranslation,
            target: destination,
            createdAt: Date(),
            category: .vocab
        )
        return addCardDirectly(card)
    }

    /// Legacy alias kept for callers/tests that still reference the old name.
    @discardableResult
    func addCurrentResultDirectly() -> Bool { addMnemonicCard() }

    /// Adds a fully user-composed card (from the manual-add form in the Cards
    /// pane) to the CSV. Duplicate words are skipped.
    @discardableResult
    func addManualCard(word: String, meaning: String, example: String,
                       exampleTranslation: String, target: String) -> Bool {
        let w = word.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !w.isEmpty else { return false }
        let card = VocabCard(
            word: w,
            meaning: meaning.trimmingCharacters(in: .whitespacesAndNewlines),
            example: example.trimmingCharacters(in: .whitespacesAndNewlines),
            exampleTranslation: exampleTranslation.trimmingCharacters(in: .whitespacesAndNewlines),
            target: target.trimmingCharacters(in: .whitespacesAndNewlines),
            createdAt: Date()
        )
        return addCardDirectly(card)
    }

    /// Shared append path for direct/manual cards: skip duplicate words, write,
    /// reload, and bump the confirmation token.
    @discardableResult
    private func addCardDirectly(_ card: VocabCard) -> Bool {
        var cards = CardExportStore.active.readAll()
        // Dedup is per shelf: the same term may live in 生词本 and 概念 at once.
        guard !cards.contains(where: {
            $0.word.lowercased() == card.word.lowercased() && $0.category == card.category
        }) else {
            errorText = "「\(card.word)」已在\(card.category.title)中"
            return false
        }
        cards.append(card)
        do {
            try CardExportStore.active.writeAll(cards)
            reloadCards()
            errorText = nil
            manualCardAddedToken &+= 1
            return true
        } catch {
            errorText = error.localizedDescription
            return false
        }
    }

    // MARK: - Cards library pane

    func reloadCards() {
        savedCards = CardExportStore.active.readAll()
        if let index = selectedCardIndex, index >= savedCards.count {
            selectedCardIndex = nil
            cardTurns = []
        }
    }

    /// Selects a card and seeds its follow-up thread with the card's own
    /// Q&A so the tutor has context for questions like "make a sentence".
    func selectCard(at index: Int) {
        guard savedCards.indices.contains(index) else { return }
        selectedCardIndex = index
        cardFollowUpText = ""
        isCardFollowUpLoading = false
        let card = savedCards[index]
        let seed = card.exampleTranslation.isEmpty ? card.meaning : "\(card.meaning)\n例句: \(card.example) \(card.exampleTranslation)"
        cardTurns = [ConversationTurn(question: card.word, answer: seed)]
    }

    func deleteCard(at index: Int) {
        guard savedCards.indices.contains(index) else { return }
        savedCards.remove(at: index)
        do { try CardExportStore.active.writeAll(savedCards) }
        catch { errorText = error.localizedDescription }
        selectedCardIndex = nil
        cardTurns = []
    }

    /// Follow-up scoped to the selected card. Reuses the translate pane's
    /// tutor prompt/settings but keeps its own thread and streaming target.
    func askCardFollowUp() {
        let question = cardFollowUpText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !question.isEmpty, !isCardFollowUpLoading, !isLoading,
              let index = selectedCardIndex, savedCards.indices.contains(index) else { return }
        cardFollowUpText = ""
        isCardFollowUpLoading = true
        errorText = nil

        let settings = AppSettings.shared
        let card = savedCards[index]
        let history = ConversationHistory.messages(from: cardTurns)
        let request = tutorRequest(
            system: VocabTutor.systemPrompt(
                target: card.target.isEmpty ? settings.defaultTarget : card.target,
                answerLanguage: settings.followUpAnswerLanguage
            ),
            user: question,
            history: history,
            settings: settings
        )
        let service = ServiceFactory.make(for: settings.provider)
        cardTurns.append(ConversationTurn(question: question, answer: ""))
        let turnIndex = cardTurns.count - 1

        cardTask = Task { [weak self] in
            do {
                for try await delta in service.stream(request) {
                    if Task.isCancelled { return }
                    self?.cardTurns[turnIndex].answer += delta
                }
            } catch {
                if Task.isCancelled { return }
                let message = (error as? LocalizedError)?.errorDescription ?? error.localizedDescription
                self?.errorText = message
            }
            self?.isCardFollowUpLoading = false
        }
    }

    // MARK: - Common-phrase clipboard pane

    func reloadSnippets() {
        savedSnippets = ClipboardStore.active.readAll()
    }

    func addSnippet(_ rawText: String) {
        let text = rawText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return }
        var items = savedSnippets
        // Avoid exact duplicates — a second add just bumps nothing.
        guard !items.contains(where: { $0.text == text }) else { return }
        items.append(ClipboardSnippet(text: text, createdAt: Date()))
        do {
            try ClipboardStore.active.writeAll(items)
            savedSnippets = items
            errorText = nil
        } catch { errorText = error.localizedDescription }
    }

    func deleteSnippet(at index: Int) {
        guard savedSnippets.indices.contains(index) else { return }
        var items = savedSnippets
        items.remove(at: index)
        do {
            try ClipboardStore.active.writeAll(items)
            savedSnippets = items
        } catch { errorText = error.localizedDescription }
    }

    func copySnippet(_ snippet: ClipboardSnippet) {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(snippet.text, forType: .string)
        snippetCopiedToken &+= 1
    }

    func pasteClipboardIntoSnippets() {
        guard let text = clipboardText else { return }
        addSnippet(text)
    }

    // MARK: - CSV import/export (Settings)

    /// Merges an external CSV into the active one — additive, never a
    /// replace. Existing rows are kept; only rows whose key (word / text) isn't
    /// already present are appended. Header row is ignored. Returns the number
    /// of newly added rows so callers can report it.
    @discardableResult
    func importCSV(from source: URL, kind: CSVKind) -> Int {
        do {
            let text = try String(contentsOf: source, encoding: .utf8)
            let rows = CSVTable.parse(text)
            guard rows.count > 1 else { return 0 }
            let dataRows = Array(rows.dropFirst())
            let formatter = ISO8601DateFormatter()
            switch kind {
            case .cards:
                let incoming = dataRows.compactMap { fields -> VocabCard? in
                    guard fields.count >= 5 else { return nil }
                    let date = fields.count >= 6 ? (formatter.date(from: fields[5]) ?? Date()) : Date()
                    let category = fields.count >= 7
                        ? (CardCategory(rawValue: fields[6]) ?? .vocab) : .vocab
                    let sources = fields.count >= 8 ? CardExportStore.decodeSources(fields[7]) : []
                    return VocabCard(word: fields[0], meaning: fields[1], example: fields[2],
                                     exampleTranslation: fields[3], target: fields[4], createdAt: date,
                                     category: category, sources: sources)
                }
                var existing = CardExportStore.active.readAll()
                var seen = Set(existing.map { "\($0.category.rawValue)|\($0.word.lowercased())" })
                var added = 0
                for card in incoming {
                    let key = "\(card.category.rawValue)|\(card.word.lowercased())"
                    guard !seen.contains(key) else { continue }
                    seen.insert(key)
                    existing.append(card)
                    added += 1
                }
                try CardExportStore.active.writeAll(existing)
                reloadCards()
                errorText = nil
                return added
            case .clipboard:
                let incoming = dataRows.compactMap { fields -> ClipboardSnippet? in
                    guard let first = fields.first, !first.isEmpty else { return nil }
                    let date = fields.count >= 2 ? (formatter.date(from: fields[1]) ?? Date()) : Date()
                    return ClipboardSnippet(text: first, createdAt: date)
                }
                var existing = ClipboardStore.active.readAll()
                var seen = Set(existing.map { $0.text })
                var added = 0
                for snippet in incoming where !seen.contains(snippet.text) {
                    seen.insert(snippet.text)
                    existing.append(snippet)
                    added += 1
                }
                try ClipboardStore.active.writeAll(existing)
                reloadSnippets()
                errorText = nil
                return added
            }
        } catch {
            errorText = "\(String(localized: "Import failed")): \(error.localizedDescription)"
            return 0
        }
    }

    func exportCSV(to destination: URL, kind: CSVKind) {
        do {
            switch kind {
            case .cards: try CardExportStore.active.writeAll(CardExportStore.active.readAll())
            case .clipboard: try ClipboardStore.active.writeAll(ClipboardStore.active.readAll())
            }
            let source: URL
            switch kind {
            case .cards: source = CardExportStore.active.fileURL
            case .clipboard: source = ClipboardStore.active.fileURL
            }
            if source != destination {
                try? FileManager.default.removeItem(at: destination)
                try FileManager.default.copyItem(at: source, to: destination)
            }
            errorText = nil
        } catch {
            errorText = "\(String(localized: "Export failed")): \(error.localizedDescription)"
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

/// Which CSV file a Settings import/export action targets.
enum CSVKind {
    case cards
    case clipboard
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
