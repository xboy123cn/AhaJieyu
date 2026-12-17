# Lumo 词汇学习扩展 Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** 在 Lumo 翻译窗口内增加多轮追问、结构化单词卡生成、CSV 导出与例句朗读，让"查词→追问→造句→收藏→朗读"成为一条连续工作流。

**Architecture:** 先把单轮 `ChatRequest` 扩成可携带历史消息的无状态请求模型（三家 provider 各自序列化）；再在 `AppModel` 里维护对话轮次和卡片状态；最后在 `TranslationView` 里把单个结果框改成对话列表并挂载生成/导出/朗读按钮。卡片持久化只用 CSV 追加文件，不引入 SwiftData 新实体。

**Tech Stack:** Swift 5 / SwiftUI + AppKit / Swift Testing / XcodeGen / URLSession SSE / AVFoundation（已有 Speaker）

**Spec:** `docs/superpowers/specs/2026-12-17-lumo-vocab-cards-design.md`

## Global Constraints

- 目标 macOS 26.0+，Swift 5.0；本机 macOS 27.2.1 / Xcode 27.3
- 工程由 `mac-app/project.yml` 经 XcodeGen 生成；**只改 project.yml，不改 `.xcodeproj`**；新增 Swift 文件放在 `mac-app/Lumo/` 任意子目录会被自动纳入 target
- 应用 ad-hoc 签名（`CODE_SIGN_IDENTITY = "-"`），不要改 Sparkle / 签名 / 发布配置
- UI 文案必须同时补 `mac-app/Lumo/Localizable.xcstrings` 的 `en` 与 `zh-Hans`
- 不把 API Key 迁到 Keychain（既有取舍，不在范围内）
- Unix LF 换行；提交信息用 Conventional Commits
- 每个任务结束必须 `git add` + `git commit`；不要修改上游发布流程

## Review Focus

- **追问输入含引号、换行、中文** → 历史消息序列化测试（Task 1）断言原样进入 messages
- **模型返回带 ```json 围栏或前后废话的 JSON** → `VocabCardParser` 容错测试（Task 2）
- **卡片字段含逗号、双引号、换行** → CSV 转义测试（Task 2）断言列不变位
- **Apple 端侧模型没有消息数组 API** → 降级 prompt 测试（Task 1）断言历史被显式拼接，且空历史保持原请求
- **流式过程中切模式 / 清空输入** → 旧任务被取消、轮次不串台（Task 3 代码步骤 + Task 4 手动验证）

---

### Task 1: 多轮请求模型与三家 provider 序列化

**Files:**
- Modify: `mac-app/Lumo/Services/TranslationService.swift`
- Modify: `mac-app/Lumo/Services/OpenAICompatibleService.swift`
- Modify: `mac-app/Lumo/Services/AnthropicService.swift`
- Modify: `mac-app/Lumo/Services/AppleFoundationModelService.swift`
- Test: `mac-app/LumoTests/ChatHistorySerializationTests.swift`

**Interfaces:**
- Consumes: 现有 `ChatRequest`（`baseURL`, `apiKey`, `model`, `system`, `user`, `thinking`）
- Produces:
  - `struct ChatMessage { var role: Role; var content: String; enum Role: String { case user, assistant } }`（`Equatable`）
  - `ChatRequest.history: [ChatMessage]`（默认 `[]`，旧调用点无需改）
  - `openAICompatibleRequestBody(_ request: ChatRequest) -> [String: Any]`：messages = system + history + 当前 user
  - `anthropicRequestBody(_ request: ChatRequest) -> [String: Any]`：从 `AnthropicService.stream` 抽出的纯函数；`system` 独立字段，messages = history + 当前 user
  - `appleFoundationPrompt(for request: ChatRequest) -> String`：history 为空时原样返回 `request.user`；非空时返回带"以下是之前的问答"标记、逐轮含 `用户:` / `助手:` 的文本

- [ ] **Step 1: 安装 XcodeGen 并生成工程**

```bash
brew install xcodegen
cd mac-app && xcodegen generate
```
Expected: `Lumo.xcodeproj` 生成成功。

- [ ] **Step 2: 写失败测试** `mac-app/LumoTests/ChatHistorySerializationTests.swift`

用 Swift Testing（`@Suite` / `@Test` / `#expect`），覆盖：
  - `openAIBodyIncludesHistoryInOrder`：history 为 `[.user("serendipity 是什么?"), .assistant("意外发现美好事物的运气")]`，当前 user 为 "和 luck 区别?" → `body["messages"] as? [[String:String]]` 的 role 序列为 `["system","user","assistant","user"]`，content 末项为 "和 luck 区别?"
  - `openAIBodyWithoutHistoryStaysSingleTurn`：history 空 → messages count == 2
  - `anthropicBodyKeepsSystemSeparate`：role 序列 `["user","assistant","user"]`，`body["system"] as? String == request.system`
  - `applePromptWithEmptyHistoryIsUnchanged`：`appleFoundationPrompt(for:)` 返回 `request.user`
  - `applePromptFoldsHistoryWithRoleLabels`：含 "用户: serendipity 是什么?" 与 "助手: 意外发现美好事物的运气" 和 "以下是之前的问答"

- [ ] **Step 3: 运行测试确认失败**

```bash
cd mac-app && xcodebuild -project Lumo.xcodeproj -scheme Lumo -configuration Debug -destination 'platform=macOS' -only-testing:LumoTests/ChatHistorySerializationTests test
```
Expected: 编译失败（`ChatMessage` / `anthropicRequestBody` / `appleFoundationPrompt` 未定义）。

- [ ] **Step 4: 实现**

在 `TranslationService.swift` 定义 `ChatMessage` 并给 `ChatRequest` 加 `history`（默认空数组，不要改其他字段顺序）；`OpenAICompatibleService.swift` 把 messages 数组改为 `system` + `history.map` + 当前 user；`AnthropicService.swift` 抽出 `anthropicRequestBody` 并在 `stream` 里调用它；`AppleFoundationModelService.swift` 抽出 `appleFoundationPrompt(for:)`，`stream` 里用它替换 `request.user`。三家服务都保留现有 SSE 解析与错误处理逻辑，不改 thinking 行为。

- [ ] **Step 5: 运行测试确认通过**

命令同 Step 3。Expected: `TEST SUCCEEDED`，5 个测试全通过。

- [ ] **Step 6: 提交**

```bash
git add mac-app/Lumo/Services mac-app/LumoTests/ChatHistorySerializationTests.swift
git commit -m "feat: carry chat history through all LLM providers"
```

---

### Task 2: 单词卡解析与 CSV 导出

**Files:**
- Create: `mac-app/Lumo/Models/VocabCard.swift`
- Create: `mac-app/Lumo/Services/VocabCardParser.swift`
- Create: `mac-app/Lumo/Services/CardExportStore.swift`
- Test: `mac-app/LumoTests/VocabCardTests.swift`

**Interfaces:**
- Consumes: Task 1 无依赖（纯数据层）
- Produces:
  - `struct VocabCard: Equatable, Codable { var word: String; var meaning: String; var example: String; var exampleTranslation: String; var target: String; var createdAt: Date }`
  - `enum VocabCardParser { static func parse(_ text: String, target: String) -> VocabCard? }`：剥掉 ```json / ``` 围栏，截取第一个 `{...}` 平衡块，解码键 `word`, `meaning`, `example`, `exampleTranslation`；缺字段按空串；`target` 与 `createdAt` 由调用方注入
  - `final class CardExportStore` `@MainActor`：`init(fileURL: URL)`（internal，供测试注入）、`static let shared`、`var fileURL: URL`、`static let header = "word,meaning,example,example_translation,target,created_at"`、`static func csvLine(for card: VocabCard) -> String`、`func append(_ card: VocabCard) throws`
  - CSV 规则：每个字段用 `"` 包裹，内部 `"` 写成 `""`；`createdAt` 用 ISO8601 字符串；文件不存在时先写 header

- [ ] **Step 1: 写失败测试** `mac-app/LumoTests/VocabCardTests.swift`

Swift Testing，覆盖：
  - `parsesPlainJSON`：四字段正确读出
  - `parsesFencedJSON`：输入含 "```json\n{...}\n```" 也能解析
  - `returnsNilForGarbage`：输入 "无法解析" → nil
  - `csvEscapesCommaQuoteAndNewline`：`VocabCard(word: "a,b", meaning: "说\"你好\"", example: "line1\nline2", ...)` → `csvLine` 含 `"a,b"`、`"说""你好"""`，且换行保留在引号内
  - `appendCreatesHeaderThenRow`：使用 `FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)` 作为 fileURL，调用 `append` 两次，读回文件首行为 header、后续两行各含对应 word

- [ ] **Step 2: 运行测试确认失败**

```bash
cd mac-app && xcodebuild -project Lumo.xcodeproj -scheme Lumo -configuration Debug -destination 'platform=macOS' -only-testing:LumoTests/VocabCardTests test
```
Expected: 编译失败（类型不存在）。

- [ ] **Step 3: 实现三个新文件**

`VocabCard.swift` 为普通 struct（不进 SwiftData）；`VocabCardParser.swift` 使用 `JSONDecoder` + 字符串围栏剥离；`CardExportStore.swift` 的 `shared` 使用 `URL.applicationSupportDirectory.appending(path: bundleID).appending(path: "vocab-cards.csv")`（bundleID 取 `Bundle.main.bundleIdentifier ?? "com.iuhoay.lumo"`），`append` 用 `FileManager.createDirectory` + `String(contentsOf:encoding:)` 判空 + `append(contentsOf:)`。不要引入新依赖。

- [ ] **Step 4: 运行测试确认通过**

命令同 Step 2。Expected: `TEST SUCCEEDED`。

- [ ] **Step 5: 提交**

```bash
git add mac-app/Lumo/Models/VocabCard.swift mac-app/Lumo/Services/VocabCardParser.swift mac-app/Lumo/Services/CardExportStore.swift mac-app/LumoTests/VocabCardTests.swift
git commit -m "feat: add vocab card model and CSV export store"
```

---

### Task 3: 对话状态、追问与卡片生成

**Files:**
- Create: `mac-app/Lumo/Models/ConversationTurn.swift`
- Create: `mac-app/Lumo/Services/VocabTutor.swift`
- Modify: `mac-app/Lumo/AppModel.swift`
- Test: `mac-app/LumoTests/ConversationTurnTests.swift`

**Interfaces:**
- Consumes: Task 1 的 `ChatMessage` / `ChatRequest.history`；Task 2 的 `VocabCard` / `VocabCardParser` / `CardExportStore`
- Produces:
  - `struct ConversationTurn: Equatable { var question: String; var answer: String }`
  - `enum ConversationHistory { static func messages(from turns: [ConversationTurn]) -> [ChatMessage] }`：每轮展开为 `.user` + `.assistant`
  - `enum VocabTutor { static func systemPrompt(target: String) -> String; static func cardUserPrompt(text: String, target: String) -> String }`：前者要求中文讲解、区分近义词、给地道例句；后者要求返回四个字段的 JSON
  - `AppModel` 新增 `@Published var turns: [ConversationTurn] = []`, `followUpText: String = ""`, `isFollowUpLoading = false`, `generatedCard: VocabCard?`, `cardRawText: String?`
  - `AppModel.askFollowUp()`、`generateCard()`、`addGeneratedCardToExport()`

- [ ] **Step 1: 写失败测试** `mac-app/LumoTests/ConversationTurnTests.swift`

  - `turnsExpandToUserAndAssistantPairs`：两轮 → 四个 ChatMessage，role 依次 user/assistant/user/assistant，content 与输入一致
  - `emptyTurnsProduceEmptyHistory`
  - `tutorSystemPromptMentionsTargetLanguage`：systemPrompt 含传入的 target 字符串

- [ ] **Step 2: 运行测试确认失败**

```bash
cd mac-app && xcodebuild -project Lumo.xcodeproj -scheme Lumo -configuration Debug -destination 'platform=macOS' -only-testing:LumoTests/ConversationTurnTests test
```
Expected: 编译失败。

- [ ] **Step 3: 实现新文件**

`ConversationTurn.swift` 与 `VocabTutor.swift` 按接口写；`VocabTutor.cardUserPrompt` 明确要求只输出 JSON，字段名与 `VocabCardParser` 一致。

- [ ] **Step 4: 运行测试确认通过**

命令同 Step 2。Expected: `TEST SUCCEEDED`。

- [ ] **Step 5: 改 AppModel**

  - `translate()` 成功写入历史的位置追加 `ConversationTurn(question: text, answer: finalOutput)` 到 `turns`；同时清空 `generatedCard` 与 `cardRawText`；`task?.cancel()` 保持原行为
  - `newTranslation()` / `handle(_:)` / `showOCRFailure(_:)` 清空 `turns`、`followUpText`、`generatedCard`、`cardRawText`
  - `askFollowUp()`：trim 后非空且 `!isLoading && !isFollowUpLoading` 才执行；先取 `let history = ConversationHistory.messages(from: turns)`，再追加 `ConversationTurn(question: q, answer: "")`，用现有 `AppSettings` 构造 `ChatRequest`（system 用 `VocabTutor.systemPrompt(target: destination)`，history 用上一步快照，user 用 q），用新的 `followUpTask` 流式写入 `turns[turns.count-1].answer`；错误写入 `errorText`
  - `generateCard()`：用 `cardTask` 调同一个 provider，system 用固定"你是一个词典助手，只输出 JSON"提示，user 用 `VocabTutor.cardUserPrompt`，把 delta 追加到 `cardRawText`，完成后 `generatedCard = VocabCardParser.parse(cardRawText ?? "", target: destination)`；失败写 `errorText`
  - `addGeneratedCardToExport()`：`guard let generatedCard` 后 `try? CardExportStore.shared.append(card)`；不抛错到 UI

- [ ] **Step 6: 构建验证**

```bash
cd mac-app && xcodebuild -project Lumo.xcodeproj -scheme Lumo -configuration Debug -destination 'platform=macOS' build
```
Expected: `BUILD SUCCEEDED`（UI 还没改，`turns` 暂未被视图消费）。

- [ ] **Step 7: 提交**

```bash
git add mac-app/Lumo/Models/ConversationTurn.swift mac-app/Lumo/Services/VocabTutor.swift mac-app/Lumo/AppModel.swift mac-app/LumoTests/ConversationTurnTests.swift
git commit -m "feat: add follow-up conversation and card generation state"
```

---

### Task 4: 结果窗口界面、例句朗读与本地化

**Files:**
- Modify: `mac-app/Lumo/Views/TranslationView.swift`
- Modify: `mac-app/Lumo/Services/Speaker.swift`
- Modify: `mac-app/Lumo/Localizable.xcstrings`

**Interfaces:**
- Consumes: Task 3 的 `AppModel.turns` / `followUpText` / `isFollowUpLoading` / `generatedCard` / `cardRawText` / 三个动作；`Speaker.Source` 新增 `.example`
- Produces: 无新公开接口，仅 UI

- [ ] **Step 1: 扩展 Speaker.Source**

在 `Speaker.swift` 的 `enum Source` 增加 `.example`；`speak(_:source:)` 的语种判断保持不变（按文本内容 zh-CN / en-US）。

- [ ] **Step 2: 改 TranslationView 结果区**

把 `resultBody` 的单一 `MarkdownResultText(text: model.output)` 改为遍历 `model.turns`：用户轮用灰色右对齐纯文本，模型轮用 `MarkdownResultText`；保留现有 `errorText` / loading 分支；高度继续由 `resultContentHeight` 测量、`sizing` 自适应，多轮后靠滚动而非无限增高。

- [ ] **Step 3: 加操作按钮**

结果工具栏加"生成卡片"按钮（`model.generateCard()`，禁用条件同 `translateDisabled`）；卡片出现后显示四字段卡片视图，带"加入单词卡"按钮（`model.addGeneratedCardToExport()`）和例句朗读按钮（`speaker.speak(card.example, source: .example)`）；解析失败时显示 `cardRawText` 原文。保留原有朗读/复制按钮。

- [ ] **Step 4: 加追问输入框**

结果区下方加 `TextField("追问…", text: $model.followUpText)` + 发送按钮，`onSubmit` 调 `model.askFollowUp()`；`⌘↵` 仍绑定 `model.translate()`（不要覆盖）。`⌘1/2/3`、`⌘R`、`⌘Y` 全部保留。Apple 端侧 provider 时在追问框旁显示提示文案"追问建议使用云端模型"。

- [ ] **Step 5: 本地化**

在 `Localizable.xcstrings` 为新增文案（生成卡片、加入单词卡、追问…、已加入单词卡、追问建议使用云端模型、解析失败提示等）同时补 `en` 与 `zh-Hans` 条目，保持文件格式合法（用 `plutil -lint` 验证）。

- [ ] **Step 6: 构建与手动验证**

```bash
cd mac-app && xcodegen generate && xcodebuild -project Lumo.xcodeproj -scheme Lumo -configuration Debug -destination 'platform=macOS' -derivedDataPath "$PWD/build" build
open "$PWD/build/Build/Products/Debug/Lumo Dev.app"
```
然后运行 Debug 版：输入 `serendipity` → Run → 生成卡片 → 加入单词卡 → 追问"和 luck 有什么区别?" → 点例句朗读 → 检查 `~/Library/Application Support/com.iuhoay.lumo.dev/vocab-cards.csv`。Expected: 流程完整，CSV 一行一条，朗读可停止，切模式/清空输入后旧流不回写。

- [ ] **Step 7: 提交**

```bash
git add mac-app/Lumo/Views/TranslationView.swift mac-app/Lumo/Services/Speaker.swift mac-app/Lumo/Localizable.xcstrings
git commit -m "feat: show follow-up thread and vocab card actions in translation window"
```

---

### Task 5: 全量测试与收尾

**Files:** 无（验证与修正）

- [ ] **Step 1: 跑全部测试**

```bash
cd mac-app && xcodebuild -project Lumo.xcodeproj -scheme Lumo -configuration Debug -destination 'platform=macOS' test
```
Expected: `TEST SUCCEEDED`，既有测试 + 新增三组测试全通过。

- [ ] **Step 2: 核对 Review Focus**

逐项确认五个失败模式都有测试或手动验证结论；若有回归，最小修复后重跑对应测试。

- [ ] **Step 3: 写工作日志**

在 workspace 的 `.workbuddy/memory/2026-12-17.md` 追加一条简短记录（做了什么、改了哪些文件、验证结果）。
