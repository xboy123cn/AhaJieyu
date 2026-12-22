import AppKit
import KeyboardShortcuts
import SwiftUI

struct SettingsView: View {
    @ObservedObject private var settings = AppSettings.shared
    @EnvironmentObject private var model: AppModel
    @State private var apiKey: String = ""
    @State private var dataNote: String = ""
    @State private var isLoadingVoices = false
    @State private var voiceNote: String = ""
    @State private var showClearHistoryConfirm = false
    // Live model list for the current provider, fetched from /v1/models.
    @State private var availableModels: [AvailableModel] = []
    @State private var isLoadingModels = false
    @State private var modelNote: String = ""
    @State private var loginItemNote: String = ""
    @State private var loginItemRequiresApproval = false
    @State private var showUninstallConfirm = false
    @State private var uninstallNote: String = ""

    private var appVersion: String {
        let info = Bundle.main.infoDictionary
        let short = info?["CFBundleShortVersionString"] as? String ?? "?"
        let build = info?["CFBundleVersion"] as? String ?? "?"
        return "\(short) (\(build))"
    }

    var body: some View {
        ScrollView {
            Form {
                Section("Provider") {
                    Picker("Provider", selection: $settings.provider) {
                        ForEach(Provider.allCases) { provider in
                            Text(provider.title).tag(provider)
                        }
                    }
                    .onChange(of: settings.provider) { _, newValue in
                        apiKey = settings.apiKey(for: newValue)
                        availableModels = []
                        modelNote = ""
                        // A model name from another vendor is meaningless here;
                        // start from this provider's cheap default instead.
                        if !newValue.isOnDevice && !newValue.defaultModel.isEmpty {
                            settings.model = newValue.defaultModel
                        }
                    }

                    if settings.provider.isOnDevice {
                        onDeviceStatusRow()
                    } else {
                        if !settings.provider.isKeyFree {
                            SecureField("API Key", text: $apiKey)
                                .onChange(of: apiKey) { _, newValue in
                                    settings.setAPIKey(newValue, for: settings.provider)
                                    availableModels = []
                                }
                        }

                        if settings.provider != .ollama {
                            TextField("Base URL", text: $settings.baseURL,
                                      prompt: Text(settings.provider.defaultBaseURL.isEmpty
                                                   ? "https://api.example.com"
                                                   : settings.provider.defaultBaseURL))
                        }

                        modelPicker

                        if !settings.provider.modelHint.isEmpty {
                            Text(settings.provider.modelHint)
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }

                        if settings.provider.supportsThinkingControl {
                            Picker("Thinking", selection: $settings.thinking) {
                                ForEach(ThinkingMode.allCases) { mode in
                                    Text(mode.title).tag(mode)
                                }
                            }
                            .help(String(localized: "Off disables thinking for Qwen and Ollama hybrid models. Ignored by models that don't support it."))
                        }

                        if settings.provider == .ollama {
                            Text("Ollama 在本机运行，无需 API Key。先用 `ollama pull qwen3:8b` 安装模型，再从上方列表选择。翻译、追问、造句都可用；朗读走本机系统语音（若配置了 MiniMax 也可用在线朗读）。")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                    }
                }

                Section {
                    LanguageField(title: "Default target", value: $settings.defaultTarget)
                    LanguageField(title: "Flip-back language", value: $settings.fallbackLanguage)
                } header: {
                    Text("Language (translate mode)")
                } footer: {
                    Text("Any language translates to the default target. Input already in the default target flips to the flip-back language. The translation window can change the destination for one request without changing these defaults.")
                }

                Section {
                    Toggle("开机自动启动", isOn: $settings.launchAtLogin)
                        .onChange(of: settings.launchAtLogin) { _, enabled in
                            do {
                                try LoginItemService.setEnabled(enabled)
                                loginItemRequiresApproval = LoginItemService.needsApproval
                                loginItemNote = enabled
                                    ? "已加入登录项，下次开机自动在后台运行。"
                                    : "已从登录项移除。"
                            } catch {
                                loginItemNote = "设置失败：\(error.localizedDescription)"
                            }
                        }
                    if loginItemRequiresApproval && settings.launchAtLogin {
                        Text("macOS 还需要你在「系统设置 → 通用 → 登录项与扩展」里允许 Aha_解语。")
                            .font(.caption)
                            .foregroundStyle(.orange)
                    }
                    if !loginItemNote.isEmpty {
                        Text(loginItemNote).font(.caption).foregroundStyle(.secondary)
                    }
                } header: {
                    Text("开机启动")
                } footer: {
                    Text("安装后首次打开会自动加入登录项；开机后常驻菜单栏，复制文字即可翻译，无需手动打开。")
                        .font(.caption)
                }
                .onAppear { loginItemRequiresApproval = LoginItemService.needsApproval }

                Section {
                    Toggle("复制即翻译", isOn: $settings.selectionWatchEnabled)
                        .onChange(of: settings.selectionWatchEnabled) { _, enabled in
                            if !enabled { SelectionMonitor.shared.stop() }
                        }
                } header: {
                    Text("复制即翻译")
                } footer: {
                    Text("翻译窗口打开时，在其他应用里选中文字并按「复制」，内容会自动填入翻译框并立刻翻译。只是选中不复制不会有任何动作；关闭窗口后此功能停止。不需要辅助功能权限。")
                        .font(.caption)
                }

                Section {
                    Picker("追问回答语言", selection: $settings.followUpAnswerLanguage) {
                        ForEach(FollowUpAnswerLanguage.allCases) { lang in
                            Text(lang.title).tag(lang)
                        }
                    }
                    .pickerStyle(.segmented)
                } header: {
                    Text("追问回答语言")
                } footer: {
                    Text("「总是用中文回答」便于理解；「用对应语言回答」用当前目标外语回答，更适合沉浸式学习。追问里生成的每个句子旁都有朗读按钮。")
                        .font(.caption)
                }

                Section {
                    Stepper(value: $settings.historyKeepCount, in: 0...100_000, step: 10) {
                        HStack {
                            Text("保留最近条数")
                            Spacer()
                            Text(settings.historyKeepCount == 0 ? "不限" : "\(settings.historyKeepCount) 条")
                                .foregroundStyle(.secondary)
                        }
                    }
                    Stepper(value: $settings.historyKeepDays, in: 0...3650, step: 1) {
                        HStack {
                            Text("保留最近天数")
                            Spacer()
                            Text(settings.historyKeepDays == 0 ? "不限" : "\(settings.historyKeepDays) 天")
                                .foregroundStyle(.secondary)
                        }
                    }
                    Button(role: .destructive) {
                        showClearHistoryConfirm = true
                    } label: {
                        Text("一键清空解语历史")
                    }
                    .confirmationDialog("清空全部解语历史？", isPresented: $showClearHistoryConfirm) {
                        Button("清空全部", role: .destructive) {
                            HistoryStore.shared.clearAll()
                            note("解语历史已清空")
                        }
                        Button("取消", role: .cancel) {}
                    } message: {
                        Text("这会删除所有解语历史记录，无法撤销。助记卡和剪贴板不受影响。")
                    }
                } header: {
                    Text("解语历史")
                } footer: {
                    Text("超过条数或天数上限的旧记录会自动删除；两项都填 0 表示永久保存。修改后立刻生效。清空需要确认。")
                        .font(.caption)
                }

                Section {
                    Picker(String(localized: "Voice"), selection: $settings.voiceOptionID) {
                        ForEach(VoiceOption.all.filter { $0.kind == .miniMax }, id: \.id) { opt in
                            Text(String(localized: String.LocalizationValue(opt.titleKey))).tag(opt.id)
                        }
                        Section(String(localized: "Alibaba Cloud voices")) {
                            ForEach(VoiceOption.all.filter { $0.kind == .dashScope }, id: \.id) { opt in
                                Text(String(localized: String.LocalizationValue(opt.titleKey))).tag(opt.id)
                            }
                        }
                        if !settings.customVoices.isEmpty {
                            Section(String(localized: "Loaded from MiniMax API")) {
                                ForEach(settings.customVoices, id: \.id) { opt in
                                    Text(opt.title).tag(opt.id)
                                }
                            }
                        }
                        Section(String(localized: "System voices (free · offline)")) {
                            ForEach(VoiceOption.all.filter { $0.kind != .miniMax }, id: \.id) { opt in
                                Text(String(localized: String.LocalizationValue(opt.titleKey))).tag(opt.id)
                            }
                        }
                    }
                    .onChange(of: settings.voiceOptionID) { _, _ in
                        Speaker.shared.stop()
                    }

                    HStack(spacing: 8) {
                        Button {
                            Task { await loadVoices() }
                        } label: {
                            if isLoadingVoices {
                                ProgressView().controlSize(.small)
                            } else {
                                Text(String(localized: "Load voices from API"))
                            }
                        }
                        .controlSize(.small)
                        .disabled(isLoadingVoices)
                        if !settings.customVoices.isEmpty {
                            Button(String(localized: "Clear loaded voices")) {
                                settings.customVoices = []
                                if !VoiceOption.all.contains(where: { $0.id == settings.voiceOptionID }) {
                                    settings.voiceOptionID = "systemDefault"
                                }
                                Speaker.shared.stop()
                            }
                            .controlSize(.small)
                            .buttonStyle(.plain)
                        }
                    }
                    if !voiceNote.isEmpty {
                        Text(voiceNote).font(.caption).foregroundStyle(.secondary)
                    }
                } header: {
                    Text(String(localized: "Read aloud"))
                } footer: {
                    Text(String(localized: "朗读说明：原文、译文、例句和造句旁各有两个朗读按钮。「本机喇叭」用系统语音，离线免费；「在线喇叭」用真人语音，按字符计费，选 MiniMax 音色读 MiniMax、选阿里云音色读阿里云。在线朗读仅当对应服务支持语音且填了 Key 时才生效，失败会自动改用本机语音。同一句重复点会播放缓存，不会重复计费。点「从 API 加载音色」可把 MiniMax 账号里的全部音色拉进来；阿里云音色请直接选「阿里云百炼」分组。"))
                }

                Section {
                    csvPathRow(title: String(localized: "Vocabulary CSV"),
                               path: $settings.cardsCSVPath,
                               kind: .cards)
                    csvPathRow(title: String(localized: "Clipboard CSV"),
                               path: $settings.clipboardCSVPath,
                               kind: .clipboard)
                    if !dataNote.isEmpty {
                        Text(dataNote).font(.caption).foregroundStyle(.secondary)
                    }
                } header: {
                    Text("CSV files")
                } footer: {
                    Text("Leave a path empty to use the default file under Application Support. Choose a path to store the CSV in iCloud Drive or another folder. Import replaces the current file; export writes a copy.")
                }

                Section("Shortcuts") {
                    KeyboardShortcuts.Recorder(String(localized: "New Translation…"), name: .newTranslation)
                    KeyboardShortcuts.Recorder(String(localized: "OCR Screen Text…"), name: .ocrScreenText)
                }

                Section {
                    HStack {
                        Text("当前版本")
                        Spacer()
                        Text(appVersion).foregroundStyle(.secondary)
                    }
                    Button(String(localized: "About Aha_解语")) {
                        NSApplication.shared.activate(ignoringOtherApps: true)
                        NSApplication.shared.orderFrontStandardAboutPanel(nil)
                    }
                    Button(String(localized: "View Releases on GitHub…")) {
                        if let url = URL(string: "https://github.com/xboy123cn/AhaJieyu/releases/latest") {
                            NSWorkspace.shared.open(url)
                        }
                    }
                    Button(role: .destructive) {
                        showUninstallConfirm = true
                    } label: {
                        Text("卸载并清除所有数据")
                    }
                    .confirmationDialog("确定卸载并清除所有数据？", isPresented: $showUninstallConfirm) {
                        Button("卸载并清除", role: .destructive) {
                            if !UninstallService.uninstall() {
                                uninstallNote = "数据已清除，但未能自动把 App 移入废纸篓，请手动删除 /Applications/Aha_解语.app。"
                            }
                        }
                        Button("取消", role: .cancel) {}
                    } message: {
                        Text("会立即删除所有 API Key、解语历史、助记卡与本机偏好设置，移除开机启动项，并把 App 移入废纸篓。此操作无法撤销；你在设置里指定到外部文件夹的 CSV 不会被删除。")
                    }
                    if !uninstallNote.isEmpty {
                        Text(uninstallNote).font(.caption).foregroundStyle(.orange)
                    }
                } header: {
                    Text("版本与卸载")
                } footer: {
                    Text("直接把运行中的 App 拖进废纸篓也会自动清除 Key 与历史；若先退出再删 App，请先点上面的「卸载并清除所有数据」。")
                        .font(.caption)
                }
            }
            .formStyle(.grouped)
            .frame(width: 460)
        }
        .frame(width: 460, height: 520)
        .environmentObject(model)
        .onAppear {
            apiKey = settings.apiKey(for: settings.provider)
        }
    }

    /// Model field with a live list from the provider. Users can still type any
    /// id (manual entry stays possible), but the refresh button surfaces the
    /// account's real models so an expired name or a flagship model is obvious.
    @ViewBuilder
    private var modelPicker: some View {
        HStack(spacing: 6) {
            TextField("Model", text: $settings.model,
                      prompt: Text(settings.provider.defaultModel.isEmpty
                                   ? "model name" : settings.provider.defaultModel))
                .textFieldStyle(.roundedBorder)
            Button {
                Task { await refreshModels() }
            } label: {
                if isLoadingModels {
                    ProgressView().controlSize(.small)
                } else {
                    Text(String(localized: "Refresh models"))
                }
            }
            .controlSize(.small)
            .disabled(isLoadingModels)
        }
        if !availableModels.isEmpty {
            Picker(String(localized: "Your models"), selection: $settings.model) {
                ForEach(availableModels.filter { $0.isLightweight }) { m in
                    Text(m.name).tag(m.name)
                }
                Section(String(localized: "Other models")) {
                    ForEach(availableModels.filter { !$0.isLightweight }) { m in
                        Text(m.name).tag(m.name)
                    }
                }
            }
            .pickerStyle(.menu)
            Text("共 \(availableModels.count) 个对话模型，翻译和解惑都可用；上面一组是翻译推荐的小模型。翻译专用（如 qwen-mt）与非对话模型已从列表隐藏；手动输入仍可用，但请自备判断。")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        if !settings.model.isEmpty && !Provider.isChatCapableModel(settings.model) {
            Text("当前模型「\(settings.model)」不是通用对话模型：翻译可能可用，但解惑与追问会失败。请从上面的列表选择。")
                .font(.caption)
                .foregroundStyle(.orange)
        }
        if !modelNote.isEmpty {
            Text(modelNote).font(.caption).foregroundStyle(.secondary)
        }
    }

    /// Pull `/v1/models` for the current provider. Works for Ollama too (no key).
    private func refreshModels() async {
        let provider = settings.provider
        let key = settings.apiKey(for: provider)
        let base = settings.resolvedBaseURL(for: provider)
        guard !base.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            noteModel(String(localized: "请先填写 Base URL"))
            return
        }
        if !provider.isKeyFree && key.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            noteModel(String(localized: "请先填写 API Key"))
            return
        }
        isLoadingModels = true
        defer { isLoadingModels = false }
        do {
            let models = try await ModelListService.fetch(
                apiKey: key, baseURL: base, isAnthropic: provider == .anthropic
            )
            guard !models.isEmpty else {
                noteModel(String(localized: "没有返回可用模型，请检查地址与 Key"))
                return
            }
            availableModels = models
            noteModel("\(String(localized: "已加载")) \(models.count) \(String(localized: "个模型"))")
        } catch {
            noteModel("\(String(localized: "加载失败")): \((error as? LocalizedError)?.errorDescription ?? error.localizedDescription)")
        }
    }

    private func noteModel(_ text: String) {
        modelNote = text
        Task {
            try? await Task.sleep(for: .seconds(4))
            if modelNote == text { modelNote = "" }
        }
    }

    @ViewBuilder
    private func csvPathRow(title: String, path: Binding<String>, kind: CSVKind) -> some View {
        HStack(spacing: 6) {
            TextField(title, text: path)
                .textFieldStyle(.roundedBorder)
                .help(title)
            Button("⋯") { choosePath(kind: kind, binding: path) }
                .buttonStyle(.borderless)
                .help(String(localized: "Choose file"))
        }
        HStack(spacing: 6) {
            Button(String(localized: "Import…")) { importCSV(kind: kind) }
                .controlSize(.small)
            Button(String(localized: "Export…")) { exportCSV(kind: kind) }
                .controlSize(.small)
            Spacer()
            Button(String(localized: "Reset path")) {
                path.wrappedValue = ""
                note(String(localized: "Using default path"))
            }
            .controlSize(.small)
            .buttonStyle(.plain)
        }
    }

    private func choosePath(kind: CSVKind, binding: Binding<String>) {
        let panel = NSOpenPanel()
        panel.canChooseFiles = true
        panel.canChooseDirectories = false
        panel.allowsMultipleSelection = false
        panel.allowedContentTypes = [.commaSeparatedText, .plainText, .data]
        panel.nameFieldStringValue = kind == .cards ? "vocab-cards.csv" : "clipboard-phrases.csv"
        if panel.runModal() == .OK, let url = panel.url {
            binding.wrappedValue = url.path
            note(String(localized: "Path saved"))
        }
    }

    private func importCSV(kind: CSVKind) {
        let panel = NSOpenPanel()
        panel.canChooseFiles = true
        panel.canChooseDirectories = false
        panel.allowsMultipleSelection = false
        panel.allowedContentTypes = [.commaSeparatedText, .plainText, .data]
        if panel.runModal() == .OK, let url = panel.url {
            let added = model.importCSV(from: url, kind: kind)
            note("已合并导入，新增 \(added) 条（原有数据保留）")
        }
    }

    private func exportCSV(kind: CSVKind) {
        let panel = NSSavePanel()
        panel.nameFieldStringValue = kind == .cards ? "vocab-cards.csv" : "clipboard-phrases.csv"
        panel.allowedContentTypes = [.commaSeparatedText]
        if panel.runModal() == .OK, let url = panel.url {
            model.exportCSV(to: url, kind: kind)
            note(String(localized: "Exported"))
        }
    }

    private func note(_ text: String) {
        dataNote = text
        Task {
            try? await Task.sleep(for: .seconds(2))
            if dataNote == text { dataNote = "" }
        }
    }

    /// Pull the account's full voice list from MiniMax `/v1/get_voice` and store
    /// it so every voice shows up in the picker (not just the 5 built-ins).
    private func loadVoices() async {
        let creds = settings.voiceCredentials(alibaba: false)
        let key = creds.key
        let base = creds.baseURL
        guard !key.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            noteVoice(String(localized: "请先在 MiniMax 里填 API Key 以加载音色"))
            return
        }
        isLoadingVoices = true
        defer { isLoadingVoices = false }
        do {
            let voices = try await MiniMaxVoiceService().fetch(apiKey: key, baseURL: base)
            guard !voices.isEmpty else {
                noteVoice(String(localized: "没有返回可用音色"))
                return
            }
            settings.customVoices = voices.map {
                VoiceOption.fromMiniMaxVoice(id: $0.voiceID, name: $0.voiceName, language: $0.language)
            }
            noteVoice("\(String(localized: "已加载")) \(voices.count) \(String(localized: "个音色"))")
        } catch {
            noteVoice("\(String(localized: "加载失败")): \(error.localizedDescription)")
        }
    }

    private func noteVoice(_ text: String) {
        voiceNote = text
        Task {
            try? await Task.sleep(for: .seconds(3))
            if voiceNote == text { voiceNote = "" }
        }
    }

    @ViewBuilder
    private func onDeviceStatusRow() -> some View {
        let status = AppleFoundationModelService.availabilityStatus()
        Label(status.message, systemImage: status.ok ? "checkmark.circle" : "exclamationmark.triangle")
            .foregroundStyle(status.ok ? Color.green : Color.orange)
            .font(.callout)
    }
}
