# Lumo 词汇学习扩展 — 设计文档

日期：2026-12-17
规模：中等（单仓库、集中改动，不是新项目）

## 意图

在 Lumo 现有的翻译窗口里增加一条"查词→理解→收藏→朗读"的工作流：用户输入或 OCR 得到外文单词/句子，大模型给出中文释义和例句，不懂的地方可以连续追问，生成的卡片追加到本机 CSV 文件，随时可导入自己的单词卡工具。朗读复用系统 TTS。

## 目标

- 在结果区实现多轮对话：首轮是翻译/释义，之后可追问并保持上下文
- "生成卡片"：一次性产出结构化内容（词/句、释义、例句、例句译文）
- "加入单词卡"：把卡片追加到本机 CSV 文件，包含必要字段
- 例句与原文都能单独朗读
- 不破坏 Lumo 原有的翻译、润色、总结、历史、快捷键、OCR、PopClip

## 非目标

- 不做内置单词本、复习算法、AnkiConnect 同步（用户已选择导出 CSV）
- 不改 Sparkle 自动更新、签名、发布流程
- 不做 iOS / Web 端
- 不把 API Key 从 UserDefaults 迁到 Keychain（超出范围）

## 反目标（什么算失败）

- 追问时丢失上下文，每次都像第一次问
- 卡片写坏了 CSV（逗号/换行未转义），导入时列错位
- 端侧模型在无提示的情况下静默给出不像多轮的结果
- 结果窗口被多轮内容撑到不可用

## 约束

- 仓库是 Swift 5 / SwiftUI + AppKit，XcodeGen 从 `mac-app/project.yml` 生成工程；`sources: - path: Lumo` 会自动包含新增 Swift 文件，新增文件不需改 project.yml
- `ChatRequest`（`Services/TranslationService.swift`）目前只有 `system` + `user`，三家 provider 都按单轮组装请求，多轮必须改服务层
- `AppleFoundationModelService` 依赖有状态的 `LanguageModelSession`，与 OpenAI/Anthropic 的无状态消息数组模型不同
- 应用未签名，API Key 明文存在 UserDefaults；这是既有取舍，不在本次范围内
- UI 字符串需要同时维护 `Localizable.xcstrings` 的英文与 zh-Hans
- 本机 macOS 27.2.1 / Xcode 27.3，满足要求；XcodeGen 尚未安装，开发时需要 `brew install xcodegen`

## 方案

### 采用的方案：在 Lumo 内扩展

复用现有 provider、SSE 流式输出、Speaker、窗口控制器、菜单栏入口。改动集中在 8~10 个 Swift 文件 + 本地化文件。

被否决的方案：
- **另起独立单词卡 App**：要重做设置、权限、URL scheme、更新，工作量大得多；用户要的是"在 Lumo 里加功能"
- **PopClip + 外部脚本**：追问与朗读会脱离 App，体验割裂

## 设计细节

### 1. 多轮请求模型（`Services/TranslationService.swift`）

新增：

```swift
struct ChatMessage { let role: Role; let content: String; enum Role: String { case user, assistant } }
```

`ChatRequest` 增加 `var history: [ChatMessage] = []`，保持 `user` 作为当前这一轮的输入（向后兼容现有调用点）。

各 provider 的请求体：

- **OpenAI 兼容**：`messages = [system] + history + [当前 user]`
- **Anthropic**：`system` 单独字段不变，`messages = history + [当前 user]`，role 映射为 `user` / `assistant`
- **Apple Foundation Models**：`LanguageModelSession` 是有状态的，本次按保守实现——若历史存在，则把历史拼成一段带明确角色标记的文本作为 `user` 提示词（例如"以下是之前的问答：…现在请回答："）；UI 上在端侧模型时提示"追问建议使用云端模型"。这样不需要赌 FoundationModels 的 transcript 注入 API。

### 2. 状态层（`AppModel.swift`）

新增：

- `@Published var turns: [ConversationTurn]` — 每轮含 `question`（用户）和 `answer`（模型）
- `@Published var followUpText: String`
- `@Published var isFollowUpLoading: Bool`
- `func askFollowUp()` — 把当前问题作为新轮，带上 `turns` 作为 history 调服务；流式写入最后一轮的 answer
- `func generateCard()` — 用固定提示词请模型输出 JSON（字段：`word`, `meaning`, `example`, `exampleTranslation`），解析为 `VocabCard`；解析失败时把原始文本显示在卡片区
- `func addCardToExport(_ card: VocabCard)` — 调 `CardExportStore.shared.append(card)`

首轮 `translate()` 完成后把 `inputText`/`output` 记入 `turns[0]`；`newTranslation()` / `handle()` 清空 `turns`。追问的系统提示词固定为"词汇导师"角色：用中文解释、区分近义词、给地道例句，不重复整段翻译。

### 3. 数据模型与导出（`Models/VocabCard.swift`、`Services/CardExportStore.swift`，新增）

`VocabCard`：`word`, `meaning`, `example`, `exampleTranslation`, `target`, `createdAt`。

`CardExportStore`：
- 文件路径：`~/Library/Application Support/<bundle-id>/vocab-cards.csv`
- 首次写入自动创建带表头的 CSV；追加前检查表头
- CSV 转义用 `"` 包裹并把内部 `"` 写成 `""`，字段内换行保留（标准 CSV）
- 暴露 `func append(_ card: VocabCard)` 和 `var fileURL: URL`（菜单栏"打开单词卡文件"用 `NSWorkspace.shared.open`）

### 4. 界面（`Views/TranslationView.swift`）

- 结果区从单个 `MarkdownResultText(model.output)` 改为遍历 `model.turns` 的对话列表：用户轮右对齐灰色文本，模型轮用现有 `MarkdownResultText`
- 结果工具栏新增"生成卡片"按钮；卡片出现后显示卡片视图与"加入单词卡"按钮
- 底部新增追问输入框 + 发送按钮；`↵` 发送追问，`⌘↵` 仍是原来的 Run
- 卡片区每个例句旁加朗读按钮（`Speaker.Source` 增加 `.example` 枚举值以支持独立停止状态）
- 结果区高度仍走现有 `TranslationSizing` 自适应；追问多了以后靠滚动而不是无限撑高窗口

### 5. 测试（`LumoTests/`）

- `openAICompatibleRequestBody` / Anthropic 请求体的 history 序列化测试
- CSV 转义测试（引号、逗号、换行）
- `VocabCard` JSON 解析测试（正常 + 模型输出带代码围栏的容错）

### 6. 本地化

新增的按钮文案、提示、错误文案写入 `Localizable.xcstrings`，en 与 zh-Hans 都填。

## 由我做出的决定（无需用户再确认）

- CSV 作为唯一导出格式，字段名用中文友好的固定英文列：`word,meaning,example,example_translation,target,created_at`
- 追问系统提示词针对词汇学习场景写死，不做用户可配置
- 端侧模型多轮用拼接文本降级，并在 UI 提示改用云端模型
- 卡片文件路径固定在 Application Support，不做保存面板选路径（保持一键操作）

## 留给实现者的事项

无重大未决项。实现顺序：请求模型 → 服务层 → 模型与存储 → AppModel → UI → 本地化 → 测试 → 构建验证。
