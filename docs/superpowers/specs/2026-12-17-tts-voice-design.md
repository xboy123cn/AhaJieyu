# 朗读音色可切换 + 真人级 TTS 设计

日期：2026-12-17
状态：待确认

## 意图与原因

用户抱怨当前朗读是"电子声，太差劲了"，要求：
1. 朗读音质接近真人配音；
2. 在设置里能随时切换用哪个音色。

本机实测：当前 `Speaker.swift` 用系统 `AVSpeechSynthesizer`，并只按语言挑 `AVSpeechSynthesisVoice(language:)`，系统默认选中普通电子声。本机 `speechVoices()` 共 188 个，其中中文高质量声音有 2 个（Siri 自然声 `com.apple.siri.natural.Linfei`、neural premium `com.apple.ttsbundle.gryphon-neural_zh-CN-D_zh-CN_premium`），英文无 premium（只有普通声）。MiniMax 原生 TTS `/v1/t2a_v2` 用订阅 Key（`sk-cp-`）实测可用（HTTP 200，返回真人级 speech-02-hd 音频）。

用户 MiniMax 国内订阅配置已修正为：Base URL `https://api.minimax.cn`（不带 `/v1`）、model `DeepSeek-Flash`、thinking `off`。朗读功能复用同一份 API Key 与 Base URL。

## 目标

- 设置里新增"朗读音色"选择器，分组列出：MiniMax 真人音色 / 系统高质量声 / 系统默认。
- 选中真人音色时，朗读走 MiniMax TTS 网络合成；选中系统声时走本地 `AVSpeechSynthesizer`。
- 切换即时生效（写入 UserDefaults，`Speaker` 读取当前选择）。
- 断网或 MiniMax 调用失败时，系统声仍可用；真人声失败时给出可见错误提示并回退到系统声朗读，不让用户"点了没反应"。
- 朗读 Triggers 保持现状：输入框朗读、结果全文朗读、例句朗读三个按钮（`.input`/`.result`/`.example`），播放期间对应按钮显示"停止"态。

## 非目标

- 不做声音克隆、不做自定义音色上传。
- 不改翻译/追问/单词卡流程。
- 不做朗读历史缓存（每次实时合成）。
- 不引入新的第三方网络库，沿用 `URLSession`。

## 约束

- App 是未签名 Swift 菜单栏应用，API Key 明文存 UserDefaults（既有取舍，沿用）。
- MiniMax TTS 按字符计费：HD ¥3.5/万字符、Turbo ¥2/万字符；背单词单次约 50–100 字符，费用极低但需联网。
- MiniMax TTS 端点是原生 `/v1/t2a_v2`（不是 OpenAI 兼容的 `/v1/audio/speech`，后者 404）。返回 JSON 中 `data.audio` 是十六进制编码的 mp3 字节，需 hex 解码。
- MiniMax 音色用 `voice_id`（如 `female-tianmei`、`male-qn-qingse`、`English_Graceful_Lady`）。
- 本机只有中文高质量系统声；英文例句朗读若选系统高质量声，仍只能用英文普通声（无 premium），真人音色不受此限。

## 方案

用户选定 **A：真人 + 免费声都放进选择器**。

实现要点：

1. **音色模型** `VoiceOption`（`Lumo/Models/`）
   - `enum VoiceKind: String { case miniMax, systemHighQuality, systemDefault }`
   - 字段：`id`（存储值）、`title`（本地化显示名）、`kind`、`voiceId`（MiniMax 用）、`systemIdentifier`（系统声用）、`language`。
   - 静态列表 `all`：真人音色（MiniMax）+ 系统高质量声 + 系统默认。

2. **设置项** `AppSettings`
   - 新增 `@Published var voiceOptionID: String`，存储键 `voiceOption`，默认 `systemDefault`。
   - 设置 UI（`SettingsView`）加一个 `Section("朗读")` + `Picker("音色")`，分组显示。

3. **TTS 服务** `MiniMaxTTSService`（`Lumo/Services/`）
   - `func synthesize(_ text: String, voiceId: String) async throws -> Data`（mp3 字节）
   - POST `{baseURL}/v1/t2a_v2`，Authorization Bearer 用当前 provider 的 API Key。
   - body：`model: "speech-02-turbo"`（默认，省钱）、`text`、`voice_setting.voice_id`、`audio_setting.format="mp3"`、`stream:false`。
   - 解析 `data.audio` hex 字符串 → `Data`，错误时抛 `TranslationError.http` 风格错误。

4. **Speaker 改造**
   - 用 `AVAudioEngine` + `AVAudioPlayerNode` 播放解码后的 mp3（`AVAudioFile` 读 Data 需先写临时文件，或用 `AVAudioPlayer(data:)` 更简单）。
   - 保留现有 `isSpeaking`/`currentSource` 状态机与 delegate 回调语义。
   - 分支：系统声沿用 `AVSpeechSynthesizer`；真人声走 `MiniMaxTTSService` + `AVAudioPlayer`。
   - 真人声合成/播放失败：`@Published var lastError: String?` 暴露给 UI，回退用系统默认声朗读。
   - 停止逻辑对两条路径都生效。

5. **本地化** `Localizable.xcstrings` 补中英条目（Section 标题、Picker 标签、错误提示、各音色显示名）。

## 待实现者决定的细节（builder 自行拍板，已标注）

- 用 `AVAudioPlayer(data:)`（需保持 player 强引用直到播放结束）播放 mp3，实现最简。
- MiniMax 音色默认给 4 个：`female-tianmei`（甜美女声）、`male-qn-qingse`（青年男声）、`female-tianmei` 之外的女声按官方常用 ID、`English_Graceful_Lady`（英文）。具体 ID 在实现时按 MiniMax 官方音色表核对，选稳定可用的。
- 真人声默认模型用 `speech-02-turbo`（便宜），如需 HD 可在音色项上标注。
- 设置项存储键 `voiceOption`，默认 `systemDefault`（零成本、离线，作为安全默认）。

## 验收

- 设置里切换音色，朗读即时使用新音色（真人声需联网）。
- 三个朗读按钮（输入/结果/例句）在两种引擎下都能播放并显示"停止"态。
- 真人声请求失败时有可见错误且自动回退系统声朗读。
- `xcodebuild build` 通过；纯逻辑（TTS body 构造、hex 解码、音色列表）用 `swiftc` 断言验证。
