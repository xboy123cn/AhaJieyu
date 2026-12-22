import AppKit
import SwiftUI

/// The contents of the floating window. Three panes — translate, cards,
/// clipboard — switched by the segmented control in the header.
struct TranslationView: View {
    @EnvironmentObject private var model: AppModel
    @ObservedObject private var sizing: TranslationSizing
    @ObservedObject private var speaker = Speaker.shared
    @FocusState private var inputFocused: Bool
    /// Whether the clipboard currently holds text — gates the empty window's
    /// "press ⇥ to paste" hint. Refreshed on present and on app re-activation
    /// (not per-render) so we don't read the pasteboard during `body`.
    @State private var clipboardHasText = false
    @State private var didCopy = false
    @State private var copiedToken = 0
    @State private var newSnippetText = ""
    @State private var inputWidth: CGFloat = 400
    // Manual card-add form state
    @State private var showAddCard = false
    @State private var newCardWord = ""
    @State private var newCardMeaning = ""
    @State private var newCardExample = ""
    @State private var newCardExampleTranslation = ""
    @State private var newCardTarget = ""
    @State private var directSaved = false
    /// Which shelf of 助记卡 is showing: 翻译页加入的单词 or 解惑页加入的概念.
    @State private var cardCategory: CardCategory = .vocab

    /// Cards on the active shelf, paired with their real index in `savedCards`
    /// so select/delete/detail keep addressing the correct CSV row.
    private var filteredCards: [(index: Int, card: VocabCard)] {
        model.savedCards.enumerated().filter { $0.element.category == cardCategory }
            .map { (index: $0.offset, card: $0.element) }
    }

    init(sizing: TranslationSizing) {
        self.sizing = sizing
    }

    var body: some View {
        // Scroll the whole panel so every character of a long sentence,
        // polish or translation stays reachable even after the window has
        // grown to the screen ceiling. The geometry report lives on `content`
        // (inside the ScrollView) so the window still grows to the natural
        // height of the text instead of the ScrollView's clipped viewport.
        ScrollView(.vertical) {
            content
                .padding(16)
                .onGeometryChange(for: CGFloat.self, of: { $0.size.height }) { sizing.onHeight?($0) }
        }
        .scrollContentBackground(.hidden)
        .frame(minWidth: 440, maxWidth: .infinity, minHeight: 300, maxHeight: .infinity, alignment: .topLeading)
            .glassEffect(in: RoundedRectangle(cornerRadius: GlassPanelMetrics.cornerRadius, style: .continuous))
            .contentShape(RoundedRectangle(cornerRadius: GlassPanelMetrics.cornerRadius, style: .continuous))
            .gesture(WindowDragGesture())
            .allowsWindowActivationEvents()
            .background(keyboardShortcuts)
            .onChange(of: model.isLoading) { _, loading in sizing.onStreaming?(loading) }
            .onAppear { onPresent() }
            .onChange(of: model.focusInputToken) { _, _ in onPresent() }
            .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
                refreshClipboardHint()
            }
    }

    private var content: some View {
        VStack(alignment: .leading, spacing: 8) {
            header

            switch model.activeTab {
            case .translate: translatePane
            case .cards: cardsPane
            case .clipboard: clipboardPane
            }
        }
    }

    // MARK: - Header: three panes + window controls

    private var header: some View {
        HStack(spacing: 8) {
            Picker("", selection: Binding(
                get: { model.activeTab },
                set: { model.setTab($0) }
            )) {
                ForEach(PanelTab.allCases) { tab in
                    Label("\(tab.title) ⌘\(tab.position)", systemImage: tab.symbol).tag(tab)
                }
            }
            .labelsHidden()
            .pickerStyle(.segmented)
            .fixedSize()

            Spacer()

            Button { HistoryWindowController.shared.toggle() } label: {
                Image(systemName: "clock.arrow.circlepath")
            }
            .keyboardShortcut("y", modifiers: .command)
            .help(String(localized: "Translation History (⌘Y)"))

            Button { model.togglePin() } label: {
                Image(systemName: model.isPinned ? "pin.fill" : "pin")
            }
            .keyboardShortcut("p", modifiers: .command)
            .help(model.isPinned ? String(localized: "Unpin window (⌘P)") : String(localized: "Pin window (⌘P)"))

            Button { model.dismiss() } label: {
                Image(systemName: "xmark")
            }
            .help(String(localized: "Close (Esc)"))
        }
        .buttonStyle(IconButtonStyle())
    }

    /// ⌘1/2/3 switch panes; ⌘R re-runs translation owned by hidden buttons.
    private var keyboardShortcuts: some View {
        Group {
            ForEach(PanelTab.allCases) { tab in
                Button("") { model.setTab(tab) }
                    .keyboardShortcut(KeyEquivalent(Character("\(tab.position)")), modifiers: .command)
            }
            Button("") { model.translate() }
                .keyboardShortcut("r", modifiers: .command)
                .disabled(translateDisabled)
        }
        .hidden()
    }

    // MARK: - Translate pane

    private var translatePane: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                sectionLabel("Original")
                speakButtons(ResultSegment.spokenText(model.inputText), source: .input)
                Spacer()
                Button("加入助记卡") { model.addMnemonicCard() }
                    .buttonStyle(.bordered)
                    .controlSize(.small)
                    .disabled(mnemonicCardDisabled)
                    .help( model.mode == .summarize
                        ? "把解惑内容与来源链接作为概念加入助记卡"
                        : "把原文和译文作为单词加入助记卡（有造句时一并存入）")
            }
            inputField

            HStack(spacing: 6) {
                Picker("", selection: Binding(
                    get: { model.mode },
                    set: { model.setMode($0) }
                )) {
                    ForEach(TranslationMode.allCases) { mode in
                        Text(mode.title).tag(mode)
                    }
                }
                .labelsHidden()
                .pickerStyle(.menu)
                .controlSize(.small)
                .help("翻译模式")

                Spacer()
                Button("造句") { model.makeSentence() }
                    .buttonStyle(.bordered)
                    .controlSize(.small)
                    .disabled(sentenceDisabled)
                    .help("用输入框里的词或短语造句，并给出解释")
                Button("执行") { model.translate() }
                    .buttonStyle(.bordered)
                    .keyboardShortcut(.return, modifiers: .command)
                    .disabled(translateDisabled)
                    .help("执行 (⌘↵)")
            }

            Divider()

            HStack(spacing: 4) {
                if !model.destination.isEmpty, model.mode != .polish {
                    DestinationPicker(destination: model.destination) {
                        model.setDestination($0)
                    }
                }
                speakButtons(ResultSegment.spokenText(model.output), source: .result)
                copyButton
                Spacer()
                if model.isLoading { ProgressView().controlSize(.small) }
            }

            resultArea
            wikiSourcesSection
            sentenceSection
            if directSaved {
                Text("已加入助记卡").font(.caption).foregroundStyle(.green)
                    .task {
                        try? await Task.sleep(for: .seconds(1.5))
                        directSaved = false
                    }
            }
            translateFollowUpBar
        }
        .onChange(of: model.manualCardAddedToken) { _, _ in directSaved = true }
    }

    /// 解惑模式的可信参考来源分区：维基百科 / 维基词典 / 萌典各自成块，
    /// 带来源标签、词条标题、原文摘录与「查看原文」永久链接。普通模式不显示。
    @ViewBuilder
    private var wikiSourcesSection: some View {
        if model.mode == .summarize {
            if model.isWikiLoading && model.wikiSources.isEmpty {
                HStack(spacing: 6) {
                    ProgressView().controlSize(.small)
                    Text("正在查证维基百科 · 维基词典 · 萌典…")
                        .font(.caption).foregroundStyle(.secondary)
                }
                .padding(.top, 4)
            } else if !model.wikiSources.isEmpty {
                VStack(alignment: .leading, spacing: 8) {
                    Divider()
                    HStack(spacing: 6) {
                        sectionLabel("参考来源")
                        if model.isWikiLoading {
                            ProgressView().controlSize(.small)
                        }
                        Spacer()
                    }
                    ForEach(model.wikiSources) { entry in
                        wikiSourceCard(entry)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            } else if !model.output.isEmpty && !model.isLoading {
                Text("该词在维基百科／维基词典／萌典中暂无可查证的条目。")
                    .font(.caption).foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
    }

    @ViewBuilder
    private func wikiSourceCard(_ entry: WikiSourceEntry) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Text(entry.kind.label)
                    .font(.caption.weight(.semibold))
                    .padding(.horizontal, 6).padding(.vertical, 2)
                    .background(Color.accentColor.opacity(0.12))
                    .clipShape(Capsule())
                Text(entry.title).font(.subheadline.weight(.medium))
                Spacer()
                if let url = entry.pageURL {
                    Link("查看原文 ↗", destination: url)
                        .font(.caption)
                        .buttonStyle(.plain)
                }
            }
            Text(entry.extract)
                .font(.footnote)
                .foregroundStyle(.secondary)
                .textSelection(.enabled)
                .frame(maxWidth: .infinity, alignment: .leading)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(10)
        .background(Color.primary.opacity(0.04))
        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
    }

    /// "造句" result: the example sentence with both read-aloud engines and
    /// its explanation underneath. Kept separate from the translate thread so
    /// it survives a follow-up and works on a bare single word.
    @ViewBuilder
    private var sentenceSection: some View {
        if model.isSentenceLoading {
            HStack(spacing: 6) {
                ProgressView().controlSize(.small)
                Text("正在造句…").font(.caption).foregroundStyle(.secondary)
            }
        } else if let ex = model.sentenceExample {
            VStack(alignment: .leading, spacing: 5) {
                Divider()
                HStack { sectionLabel("造句"); Spacer() }
                // Each line owns its buttons: the foreign sentence, its Chinese
                // translation and the usage note are all readable, each with
                // its own active state and its own exact text.
                spokenLine(ex.sentence, source: .sentence, font: .callout)
                spokenLine(ex.translation, source: .sentenceTranslation, font: .caption, secondary: true)
                spokenLine(ex.explanation, source: .explanation, font: .caption, secondary: true)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        } else if let raw = model.sentenceRawText, !raw.isEmpty {
            VStack(alignment: .leading, spacing: 4) {
                Divider()
                Text("造句解析失败，原始输出：").font(.caption).foregroundStyle(.secondary)
                Text(raw).font(.caption).textSelection(.enabled)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
    }

    private var inputField: some View {
        TextEditor(text: Binding(
            get: { model.inputText },
            set: { newValue in
                model.inputText = newValue
                model.scheduleAutoTranslate()
            }
        ))
        .font(.body)
        .scrollContentBackground(.hidden)
        .frame(height: inputHeight)
        .onGeometryChange(for: CGFloat.self, of: { $0.size.width }) { inputWidth = $0 }
        .overlay(alignment: .topLeading) {
            if model.inputText.isEmpty {
                Text(clipboardHasText
                     ? "Type, or press ⇥ to paste clipboard"
                     : "Type or paste text here…")
                    .font(.body)
                    .foregroundStyle(.secondary)
                    .padding(.leading, 5)
                    .allowsHitTesting(false)
            }
        }
        .focused($inputFocused)
        .padding(.leading, -5)
    }

    private var resultArea: some View {
        // Let the text grow to its full natural height — no inner ScrollView,
        // no fixed cap. The panel-level ScrollView in `body` handles overflow.
        resultBody
            .frame(maxWidth: .infinity, alignment: .leading)
            .fixedSize(horizontal: false, vertical: true)
    }

    /// Auto-grow the input editor with its content (up to a generous ceiling),
    /// so long source text for sentence/polish is fully visible.
    private var inputHeight: CGFloat {
        guard !model.inputText.isEmpty else { return 64 }
        let font = NSFont.systemFont(ofSize: NSFont.systemFontSize)
        let width = max(inputWidth - 12, 120)
        let rect = (model.inputText as NSString).boundingRect(
            with: NSSize(width: width, height: .greatestFiniteMagnitude),
            options: [.usesLineFragmentOrigin, .usesFontLeading],
            attributes: [.font: font], context: nil)
        return min(max(64, rect.height + 24), 260)
    }

    @ViewBuilder
    private var resultBody: some View {
        if let errorText = model.errorText {
            VStack(alignment: .leading, spacing: 8) {
                Text(errorText)
                    .foregroundStyle(.red)
                    .textSelection(.enabled)
                    .frame(maxWidth: .infinity, alignment: .leading)
                if let destination = model.errorSettingsDestination {
                    Button(settingsButtonTitle(for: destination)) { openSettings(destination) }
                        .controlSize(.small)
                }
            }
        } else if model.output.isEmpty && model.isLoading {
            Text("Translating…")
                .foregroundStyle(.secondary)
                .frame(maxWidth: .infinity, alignment: .leading)
        } else if !model.turns.isEmpty {
            VStack(alignment: .leading, spacing: 10) {
                ForEach(Array(model.turns.enumerated()), id: \.offset) { index, turn in
                    turnView(turn, index: index)
                }
                if model.isFollowUpLoading {
                    HStack(spacing: 6) {
                        ProgressView().controlSize(.small)
                        Text("Thinking…").foregroundStyle(.secondary).font(.caption)
                    }
                }
            }
        } else {
            MarkdownResultText(text: model.output)
        }
    }

    @ViewBuilder
    private func turnView(_ turn: ConversationTurn, index: Int = 0) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            if !turn.question.isEmpty {
                Text(turn.question)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .textSelection(.enabled)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            if !turn.answer.isEmpty {
                // 解惑模式的主结果：整段作为纯文本一次呈现，逐句喇叭去掉——
                // 上方工具条已有「全文朗读」按钮，无需每行再挂一对喇叭。
                // 追问回答（index > 0）仍逐句可朗读，方便学习者逐句听。
                if index == 0 && model.mode == .summarize {
                    // One Text per section (split at `---`) so a whole paragraph
                    // spanning several lines can be selected and copied —
                    // selection cannot cross separate Text views in SwiftUI.
                    let sections = answerSections(turn.answer)
                    VStack(alignment: .leading, spacing: 6) {
                        ForEach(Array(sections.enumerated()), id: \.offset) { sectionIndex, section in
                            if sectionIndex > 0 {
                                Divider().padding(.vertical, 2)
                            }
                            Text(ResultSegment.spokenText(section))
                                .font(.body)
                                .textSelection(.enabled)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                } else {
                    // Render the follow-up answer line by line, giving every
                    // sentence its own read-aloud buttons so learners can listen
                    // to any line (Markdown bullet markers stay visible in text
                    // but are stripped from what is spoken).
                    VStack(alignment: .leading, spacing: 3) {
                        ForEach(Array(speakableLines(turn.answer).enumerated()), id: \.offset) { lineIndex, line in
                            if isThematicDivider(line) {
                                Divider().padding(.vertical, 2)
                            } else {
                                spokenLine(line, source: .turnAnswer("\(index)-\(lineIndex)"), font: .body)
                            }
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
        }
    }

    /// Groups a "解惑" answer into sections split at thematic dividers (`---`).
    /// Lines inside a section are rejoined with newlines into a single string
    /// so SwiftUI renders one selectable Text per section — the user can then
    /// drag-select a whole paragraph (multiple lines) and copy it.
    private func answerSections(_ answer: String) -> [String] {
        var sections: [String] = []
        var buffer: [String] = []
        func flush() {
            let joined = buffer.joined(separator: "\n")
                .trimmingCharacters(in: .whitespacesAndNewlines)
            if !joined.isEmpty { sections.append(joined) }
            buffer.removeAll()
        }
        for rawLine in answer.components(separatedBy: "\n") {
            let line = rawLine.trimmingCharacters(in: .whitespaces)
            if isThematicDivider(line) {
                flush()
            } else if !line.isEmpty && !ResultSegment.isDelimiterRow(line) {
                buffer.append(line)
            }
        }
        flush()
        return sections
    }

    /// Split a Markdown answer into non-empty, speakable lines. Blank lines
    /// and table delimiter rows are dropped so each remaining line maps to
    /// exactly one pair of read-aloud buttons.
    private func speakableLines(_ answer: String) -> [String] {
        answer.components(separatedBy: "\n")
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty && !ResultSegment.isDelimiterRow($0) }
    }

    /// A Markdown thematic break (`---`, `***`, `___`, possibly spaced) used by
    /// the "解惑" mode to separate explanation layers. Rendered as a divider,
    /// not spoken as punctuation.
    private func isThematicDivider(_ line: String) -> Bool {
        let trimmed = line.trimmingCharacters(in: .whitespaces)
        guard trimmed.count >= 3 else { return false }
        let chars = Set(trimmed.filter { $0 != " " })
        return chars.count == 1 && (chars == ["-"] || chars == ["*"] || chars == ["_"])
    }

    private var translateFollowUpBar: some View {
        followUpBar(
            text: $model.followUpText,
            threads: model.turns,
            isLoading: model.isFollowUpLoading,
            blocked: model.isLoading,
            onSend: { model.askFollowUp() },
            hint: model.providerIsOnDevice ? "追问建议使用云端模型" : nil
        )
    }

    // MARK: - Cards pane

    private var cardsPane: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                sectionLabel("助记卡")
                Spacer()
                Text("\(filteredCards.count) 张")
                    .font(.caption).foregroundStyle(.secondary)
                Button { withAnimation { showAddCard.toggle() } } label: {
                    Image(systemName: showAddCard ? "minus.circle" : "plus.circle.fill")
                }
                .buttonStyle(IconButtonStyle())
                .help(showAddCard ? "收起添加表单" : "手动添加单词卡")
            }

            // Two shelves: 翻译页加入 → 生词本, 解惑页加入 → 概念.
            Picker("", selection: $cardCategory) {
                ForEach(CardCategory.allCases) { category in
                    Text(category.title).tag(category)
                }
            }
            .pickerStyle(.segmented)
            .labelsHidden()

            if showAddCard {
                addCardForm
            }

            if filteredCards.isEmpty {
                Text(cardCategory == .vocab
                     ? "生词本还是空的。在翻译页点「加入助记卡」，或点上方 ＋ 手动添加。"
                     : "概念还是空的。在解惑页点「加入助记卡」，即可把解惑内容和来源一起存进来。")
                    .font(.caption).foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, minHeight: 60, alignment: .center)
            } else {
                ScrollView {
                    LazyVStack(spacing: 4) {
                        ForEach(filteredCards, id: \.index) { entry in
                            cardRow(entry.card, index: entry.index)
                        }
                    }
                }
                .frame(maxHeight: 220)
            }

            if let index = model.selectedCardIndex,
               model.savedCards.indices.contains(index),
               model.savedCards[index].category == cardCategory {
                Divider()
                cardDetail(model.savedCards[index])
                cardFollowUpBar
            }
        }
    }

    /// Inline form to compose a card by hand. Only the word is required;
    /// meaning/example are optional so a quick one-word entry works too.
    private var addCardForm: some View {
        VStack(alignment: .leading, spacing: 6) {
            TextField("单词 *", text: $newCardWord)
                .textFieldStyle(.roundedBorder)
            TextField("释义", text: $newCardMeaning)
                .textFieldStyle(.roundedBorder)
            TextField("例句", text: $newCardExample)
                .textFieldStyle(.roundedBorder)
            TextField("例句翻译", text: $newCardExampleTranslation)
                .textFieldStyle(.roundedBorder)
            HStack(spacing: 6) {
                TextField("目标语言（可选）", text: $newCardTarget)
                    .textFieldStyle(.roundedBorder)
                Button("添加") { submitManualCard() }
                    .buttonStyle(.borderedProminent)
                    .controlSize(.small)
                    .disabled(newCardWord.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }
            Text("重复单词会被跳过；可在设置里导入/导出 CSV。")
                .font(.caption2).foregroundStyle(.secondary)
        }
        .padding(10)
        .background(Color.primary.opacity(0.04))
        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
        .onChange(of: model.manualCardAddedToken) { _, _ in clearManualCardForm() }
    }

    private func submitManualCard() {
        let ok = model.addManualCard(
            word: newCardWord,
            meaning: newCardMeaning,
            example: newCardExample,
            exampleTranslation: newCardExampleTranslation,
            target: newCardTarget
        )
        if ok { clearManualCardForm() }
    }

    private func clearManualCardForm() {
        newCardWord = ""
        newCardMeaning = ""
        newCardExample = ""
        newCardExampleTranslation = ""
        newCardTarget = ""
    }

    @ViewBuilder
    private func cardRow(_ card: VocabCard, index: Int) -> some View {
        let selected = model.selectedCardIndex == index
        HStack(spacing: 6) {
            Button {
                model.selectCard(at: index)
            } label: {
                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: 4) {
                        Text(card.word).font(.body).fontWeight(.semibold)
                        if !card.target.isEmpty {
                            Text("→ \(card.target)").font(.caption2).foregroundStyle(.secondary)
                        }
                    }
                    if !card.meaning.isEmpty {
                        Text(card.meaning).font(.caption).foregroundStyle(.secondary)
                            .lineLimit(1)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            speakButtons(cardSpokenText(card), source: .cardField("row-\(index)"))
            Button {
                model.deleteCard(at: index)
            } label: {
                Image(systemName: "trash").font(.system(size: 12))
            }
            .buttonStyle(IconButtonStyle())
            .help("从助记卡删除")
        }
        .padding(.horizontal, 6)
        .padding(.vertical, 5)
        .background(selected ? Color.accentColor.opacity(0.18) : Color.clear)
        .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
    }

    @ViewBuilder
    private func cardDetail(_ card: VocabCard) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Text(card.word).font(.headline)
                Text("· \(card.target)").font(.caption).foregroundStyle(.secondary)
                Spacer()
                speakButtons(card.word, source: .cardField("detail-word"))
            }
            if card.category == .concept {
                // Concept body is Chinese explanation — show it as selectable
                // multi-line text (no per-line speakers, like 解惑 itself).
                Text(ResultSegment.spokenText(card.meaning))
                    .font(.body)
                    .textSelection(.enabled)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .fixedSize(horizontal: false, vertical: true)
                if !card.sources.isEmpty {
                    Divider()
                    HStack(spacing: 4) {
                        Text("来源").font(.caption).foregroundStyle(.secondary)
                        Spacer()
                    }
                    VStack(alignment: .leading, spacing: 3) {
                        ForEach(Array(card.sources.enumerated()), id: \.offset) { _, source in
                            sourceLinkRow(source)
                        }
                    }
                }
            } else {
                spokenLine(card.meaning, source: .cardField("detail-meaning"))
                spokenLine(card.example, source: .cardField("detail-example"), font: .callout)
                spokenLine(card.exampleTranslation, source: .cardField("detail-exampleTranslation"),
                           font: .caption, secondary: true)
            }
            if !cardTurnsEmpty {
                ScrollView {
                    VStack(alignment: .leading, spacing: 6) {
                        ForEach(Array(model.cardTurns.dropFirst().enumerated()), id: \.offset) { index, turn in
                            turnView(turn, index: index + 1000)
                        }
                        if model.isCardFollowUpLoading {
                            HStack(spacing: 6) {
                                ProgressView().controlSize(.small)
                                Text("Thinking…").foregroundStyle(.secondary).font(.caption)
                            }
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                .frame(maxHeight: 160)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    @ViewBuilder
    private func sourceLinkRow(_ source: CardSource) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 5) {
            Text(source.label).font(.caption.weight(.semibold))
            if !source.title.isEmpty {
                Text("· \(source.title)").font(.caption).foregroundStyle(.secondary)
            }
            Spacer()
            if let url = URL(string: source.url), !source.url.isEmpty {
                Link("查看原文 ↗", destination: url)
                    .font(.caption)
                    .buttonStyle(.plain)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var cardTurnsEmpty: Bool { model.cardTurns.count <= 1 }

    private var cardFollowUpBar: some View {
        followUpBar(
            text: $model.cardFollowUpText,
            threads: model.cardTurns,
            isLoading: model.isCardFollowUpLoading,
            blocked: false,
            onSend: { model.askCardFollowUp() },
            hint: nil
        )
    }

    // MARK: - Clipboard pane

    private var clipboardPane: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 6) {
                TextField("添加常用文字…", text: $newSnippetText)
                    .textFieldStyle(.roundedBorder)
                    .onSubmit { addSnippet() }
                Button { addSnippet() } label: {
                    Image(systemName: "plus.circle.fill")
                }
                .buttonStyle(IconButtonStyle())
                .disabled(newSnippetText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                .help("添加 (↵)")
            }
            HStack {
                Button("粘贴剪贴板") { model.pasteClipboardIntoSnippets() }
                    .buttonStyle(.borderless).controlSize(.small)
                    .disabled(model.clipboardText == nil)
                Spacer()
                Text("点击条目即复制 · 共 \(model.savedSnippets.count) 条")
                    .font(.caption).foregroundStyle(.secondary)
            }

            if model.savedSnippets.isEmpty {
                Text("还没有常用文字。添加后可在设置里导入/导出 CSV。")
                    .font(.caption).foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, minHeight: 80, alignment: .center)
            } else {
                ScrollView {
                    LazyVStack(spacing: 4) {
                        ForEach(Array(model.savedSnippets.enumerated()), id: \.offset) { index, snippet in
                            HStack(spacing: 6) {
                                Button {
                                    model.copySnippet(snippet)
                                    withAnimation { copiedToken &+= 1 }
                                } label: {
                                    Text(snippet.text)
                                        .font(.body)
                                        .lineLimit(2)
                                        .frame(maxWidth: .infinity, alignment: .leading)
                                        .contentShape(Rectangle())
                                }
                                .buttonStyle(.plain)
                                Button {
                                    model.deleteSnippet(at: index)
                                } label: {
                                    Image(systemName: "trash").font(.system(size: 12))
                                }
                                .buttonStyle(IconButtonStyle())
                                .help("删除")
                            }
                            .padding(.horizontal, 6)
                            .padding(.vertical, 5)
                            .background(Color.primary.opacity(0.05))
                            .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                        }
                    }
                }
                .frame(maxHeight: 300)
            }

            if copiedToken > 0 {
                Text("已复制").font(.caption).foregroundStyle(.green)
                    .task(id: copiedToken) {
                        try? await Task.sleep(for: .seconds(1.2))
                    }
            }
        }
    }

    private func addSnippet() {
        model.addSnippet(newSnippetText)
        if !newSnippetText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            newSnippetText = ""
        }
    }

    // MARK: - Shared follow-up bar

    @ViewBuilder
    private func followUpBar(
        text: Binding<String>,
        threads: [ConversationTurn],
        isLoading: Bool,
        blocked: Bool,
        onSend: @escaping () -> Void,
        hint: String?
    ) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            if let hint {
                Text(hint).font(.caption).foregroundStyle(.secondary)
            }
            HStack(spacing: 6) {
                TextField("追问…", text: text)
                    .textFieldStyle(.roundedBorder)
                    .onSubmit { onSend() }
                Button { onSend() } label: {
                    Image(systemName: "arrow.up.circle.fill")
                }
                .buttonStyle(IconButtonStyle())
                .disabled(text.wrappedValue.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                          || isLoading || blocked || threads.isEmpty)
                .help("发送追问 (↵)")
            }
        }
    }

    // MARK: - Helpers

    private func onPresent() {
        focusInputSoon()
        refreshClipboardHint()
    }

    private func focusInputSoon() {
        if model.activeTab == .translate {
            DispatchQueue.main.async { inputFocused = true }
        }
    }

    private func refreshClipboardHint() {
        clipboardHasText = model.clipboardText != nil
    }

    private var translateDisabled: Bool {
        model.isLoading || model.inputText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    private var sentenceDisabled: Bool {
        model.isLoading || model.isSentenceLoading
            || model.inputText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    /// The single 加入助记卡 button: enabled once there is original text and a
    /// result to go with it (translation output, or a 解惑 explanation).
    private var mnemonicCardDisabled: Bool {
        model.inputText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            || (model.mode == .summarize
                ? (model.turns.first?.answer ?? model.output).trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                : model.output.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
    }

    private var cardDisabled: Bool {
        model.turns.isEmpty || model.isLoading || model.isFollowUpLoading || model.output.isEmpty
    }

    private func settingsButtonTitle(for destination: ErrorSettingsDestination) -> LocalizedStringKey {
        switch destination {
        case .appSettings: return "Open Settings"
        case .screenRecording: return "Open System Settings"
        }
    }

    private func openSettings(_ destination: ErrorSettingsDestination) {
        switch destination {
        case .appSettings: SettingsWindowController.shared.present()
        case .screenRecording: ScreenCaptureService.openScreenRecordingSettings()
        }
    }

    private func toolbarIcon(_ systemName: String, tint: AnyShapeStyle = AnyShapeStyle(.primary)) -> some View {
        Image(systemName: systemName)
            .font(.system(size: 13))
            .foregroundStyle(tint)
            .frame(width: 18, height: 18)
    }

    /// The card text to read aloud — always the TARGET (foreign) language,
    /// never the Chinese source. Priority: target-language example translation,
    /// then target-language meaning, then the example as a last resort. Cards
    /// added straight from the translate pane store their translation in
    /// `meaning`, so they still speak the foreign text instead of staying mute.
    private func cardSpokenText(_ card: VocabCard) -> String {
        for candidate in [card.exampleTranslation, card.meaning, card.example] {
            let spoken = ResultSegment.spokenText(candidate)
                .trimmingCharacters(in: .whitespacesAndNewlines)
            if !spoken.isEmpty { return spoken }
        }
        return ""
    }

    /// A single line of text with its OWN pair of read-aloud buttons. Every
    /// sentence/field gets a distinct `source` so only the tapped line shows
    /// the active state, and each button reads exactly the text shown beside it.
    @ViewBuilder
    private func spokenLine(
        _ text: String,
        source: Speaker.Source,
        font: Font = .body,
        secondary: Bool = false
    ) -> some View {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        if !trimmed.isEmpty {
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Text(ResultSegment.spokenText(text))
                    .font(font)
                    .foregroundStyle(secondary ? AnyShapeStyle(.secondary) : AnyShapeStyle(.primary))
                    .textSelection(.enabled)
                    .frame(maxWidth: .infinity, alignment: .leading)
                speakButtons(trimmed, source: source)
            }
        }
    }

    /// Two read-aloud buttons: local system voice (offline) and online model
    /// voice (MiniMax). Both can play the same text so the pronunciations can
    /// be compared; each shows its own active/stop state.
    private func speakButtons(_ text: String, source: Speaker.Source) -> some View {
        HStack(spacing: 2) {
            speakButton(text, source: source, engine: .system,
                        icon: "speaker.wave.1", help: "本机朗读（离线免费）")
            speakButton(text, source: source, engine: .online,
                        icon: "speaker.wave.3", help: "在线朗读（需在线模型支持语音，如 MiniMax / 阿里云）")
        }
    }

    private func speakButton(_ text: String, source: Speaker.Source, engine: Speaker.Engine,
                             icon: String, help: String) -> some View {
        let isActive = speaker.isSpeaking
            && speaker.currentSource == source
            && speaker.currentEngine == engine
        return Button {
            if isActive { speaker.stop() } else { speaker.speak(text, source: source, engine: engine) }
        } label: {
            toolbarIcon(
                isActive ? "stop.fill" : icon,
                tint: isActive ? AnyShapeStyle(.tint) : AnyShapeStyle(.primary)
            )
        }
        .buttonStyle(IconButtonStyle())
        .help(isActive ? "停止朗读" : help)
        .disabled(text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
    }

    private var copyButton: some View {
        Button { copyOutput() } label: {
            toolbarIcon(
                didCopy ? "checkmark" : "doc.on.doc",
                tint: didCopy ? AnyShapeStyle(.green) : AnyShapeStyle(.primary)
            )
        }
        .buttonStyle(IconButtonStyle())
        .help(didCopy ? "Copied" : "Copy result")
        .disabled(model.output.isEmpty)
        .task(id: copiedToken) {
            guard didCopy else { return }
            try? await Task.sleep(for: .seconds(1.2))
            didCopy = false
        }
    }

    private func sectionLabel(_ text: LocalizedStringKey) -> some View {
        Text(text).font(.caption).foregroundStyle(.secondary)
    }

    private func copyOutput() {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(model.output, forType: .string)
        didCopy = true
        copiedToken &+= 1
    }
}

private struct IconButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        IconButtonStyleBody(configuration: configuration)
    }
}

private struct IconButtonStyleBody: View {
    let configuration: ButtonStyleConfiguration
    @State private var hovering = false

    var body: some View {
        let fill = configuration.isPressed ? 0.18 : (hovering ? 0.10 : 0)
        configuration.label
            .padding(4)
            .background(
                RoundedRectangle(cornerRadius: 6, style: .continuous)
                    .fill(Color.primary.opacity(fill))
            )
            .scaleEffect(configuration.isPressed ? 0.92 : 1)
            .contentShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
            .onHover { hovering = $0 }
            .animation(.easeOut(duration: 0.12), value: hovering)
            .animation(.easeOut(duration: 0.12), value: configuration.isPressed)
    }
}
