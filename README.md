<p align="center">  
  <img src="assets/banner.png" alt="Aha_解语 — macOS 菜单栏AI语言学习助手" width="100%">  
</p>

<h1 align="center">Aha_解语 for macOS</h1>

<p align="center">  
  AI 时代的菜单栏语言助手：复制即译、大模型解惑可溯源、逐句朗读，把外文词句沉淀成助记卡。  
</p>

<p align="center">  
  [![MIT](https://img.shields.io/badge/license-MIT-blue.svg)](LICENSE)  
  <img src="https://img.shields.io/badge/macOS-26%2B-lightgrey.svg" alt="macOS 26+">  
  <img src="https://img.shields.io/badge/Swift-5-orange.svg" alt="Swift 5">  
  <img src="https://img.shields.io/badge/AI-LLM%20powered-purple.svg" alt="LLM powered">  
</p>

---

## 功能特性

1. **复制即翻译** — 窗口打开时在任何应用里选中复制，自动填入；翻译 / 润色 / 解惑三种模式，流式输出逐字呈现。屏幕取字 OCR 用 Vision 本机识别。
2. **解惑可溯源** — 大模型给综合释义，维基百科 / 维基词典 / 萌典给原文摘录与永久链接，来源与模型解释分区呈现，点开即可核实。
3. **追问与造句** — 对结果继续提问，回答语言可选中文或目标外语；造句给出「外语例句 + 中文翻译 + 用法讲解」，逐句可朗读。
4. **双引擎朗读** — 本机系统语音（离线免费）与在线真人语音（MiniMax / 阿里云 CosyVoice）各一个喇叭，可切换音色，重复播放走缓存。
5. **助记卡沉淀** — 一键收藏，分「生词本 / 概念」两类；CSV 增量导入导出，解语历史可设保留条数 / 天数或一键清空。

---

## 软件截图

**解语** — 原文与译文对照，翻译、造句、追问一气呵成，每句都可朗读。

<p align="center"><img src="assets/aha_jieyu_1.png" alt="解语界面：翻译与造句" width="560"></p>

**助记卡** — 一键收藏，分「生词本 / 概念」两类，可导出 CSV。

<p align="center"><img src="assets/aha_jieyu_2.png" alt="助记卡界面：生词本与概念" width="560"></p>

**剪贴板** — 存常用文字，点一下即复制，配合复制即翻译使用。

<p align="center"><img src="assets/aha_jieyu_3.png" alt="剪贴板界面：常用语" width="560"></p>

**解惑** — 综合解释一个词或概念，真实来源单独列出，可点开核对。

<p align="center"><img src="assets/aha_jieyu_4.png" alt="解惑界面：带来源的综合解释" width="560"></p>

---

## 安装

**Release 下载**：从 [Releases](https://github.com/xboy123cn/AhaJieyu/releases/latest) 下载 `.dmg` 附件，双击打开后把 App 拖进「应用程序」文件夹即可（也提供 `.zip`，解压后手动移到 `/Applications`）。

**首次启动**：本项目是个人开发者 ad-hoc 签名、未做 Apple 公证，macOS 首次打开会提示「无法验证开发者」。按下面任选一种：

- **图形界面（推荐）**：在「应用程序」里 **右键点 App → 打开**，弹窗里点 **打开**；若仍被拦截，去 **系统设置 → 隐私与安全性 → 安全性**，点「仍要打开」。
- **命令行（一次到位）**：在终端执行 `xattr -dr com.apple.quarantine /Applications/Aha_解语.app`，之后双击即可，不再提示。

**开机自启**：首次成功打开后会自动加入 macOS 登录项，之后开机常驻菜单栏、无需手动打开；可在「设置 → 开机启动」里关闭（若 macOS 要求确认，去「系统设置 → 通用 → 登录项与扩展」允许）。

OCR 首次使用会主动弹「屏幕录制」授权框，允许后**完全退出 App 再重开**。每次更新重装签名变化，权限可能需重新授予。

**后续版本**：设置最下方 →「在 GitHub 查看新版本…」，或回到 Releases 手动下载新版覆盖安装。本 fork 不含应用内自动更新。

**源码构建**（macOS 26+ / Xcode 26+ / [XcodeGen](https://github.com/yonaskolb/XcodeGen)）：

```sh
brew install xcodegen
git clone https://github.com/xboy123cn/AhaJieyu.git && cd AhaJieyu/mac-app
xcodegen generate && open AhaJieyu.xcodeproj
```

```sh
./mac-app/test.sh build   # 编译
bash tools/verify.sh      # 逻辑断言
```

---

## 模型与 API 配置

> **需自行接入 API**：本项目不内置任何账号或 API Key，下载后需自己在设置里填服务商的 Key（大部分按量计费）。想零成本使用可选 **Ollama** 或 **Apple 本机模型**，无需 Key、无需联网。

点菜单栏图标 →「设置…」选择 **Provider** 并填写。各服务独立保存，互不干扰。

| 服务 | Base URL | 翻译推荐模型 | Key |
| ---- | -------- | ----------- | --- |
| DeepSeek | `https://api.deepseek.com` | `deepseek-v4-flash` | 需要 |
| MiniMax | `https://api.minimax.cn` | 点「刷新模型」看你账号实际可用的 | 需要 |
| 千问 · 阿里云百炼 | DashScope 兼容端点 | `qwen-plus` | 需要 |
| OpenAI | `https://api.openai.com` | `gpt-4o-mini` | 需要 |
| Claude | `https://api.anthropic.com`（官方兼容层） | `claude-haiku-4-5` | 需要 |
| 其他兼容接口 | 自填（GLM / 月之暗面 / OpenRouter 等） | 刷新后从列表选 | 需要 |
| Ollama | `http://localhost:11434` | `qwen3:8b` | 不需要 |
| Apple 本机模型 | — | 设备端自动 | 不需要 |

**自动列出模型**：填好地址和 Key 后点「刷新模型」，App 会从该服务的 `/v1/models` 拉取你账号**实际可用**的模型名，不用手抄、也不会填进已下线或拼错的旧模型。列表把 flash / mini / haiku 这类又快又便宜的放在前面，Opus、reasoner、Pro 等旗舰推理模型标了「偏慢偏贵」——翻译一句话没必要用它们。手动输入仍然允许。

> 注：OpenAI、Claude 和上面各家都走同一套 OpenAI 兼容接口；Claude 用的是 Anthropic 官方兼容层，已针对它对 `temperature` 的限制做了处理。

**在线语音**：要用真人音色，在设置里填 MiniMax 或千问（阿里云百炼）的 Key（可复用模型服务的），再到音色列表选择。本机语音无需配置、离线可用。

**常用设置**：默认 / 回译目标语言、追问回答语言（中文 / 目标外语）、复制即翻译开关、朗读音色、解语历史保留、CSV 路径、全局快捷键。

> **关于 Key 的存储**：Key 以**明文**保存在本机 `UserDefaults`（正式版 `~/Library/Preferences/com.aha.jieyu.plist`，开发版 `com.aha.jieyu.dev.plist`）。因为应用是 ad-hoc 签名、没有稳定的代码身份，Keychain 每次重编译都会弹授权框，所以用明文做了取舍——即便改用 Keychain，ad-hoc 下也无法真正阻止同机其他进程读取。Key 不会写入导出的 CSV、不会上传、不进代码仓库；但同机进程与备份可能读到，请勿公开含真实 Key 的配置截图。**建议用专用、限额度、可随时撤销的 Key**。

---

## 隐私与数据安全

- **本地数据**：原文、译文、历史、助记卡、剪贴板都在 `~/Library/Application Support/com.aha.jieyu/`（开发版为 `com.aha.jieyu.dev`），不上传、不同步。
- **卸载清理**：设置最下方 →「卸载并清除所有数据」会删除全部 API Key、偏好、历史与助记卡，移除登录项并把 App 移入废纸篓；直接把运行中的 App 拖进废纸篓也会自动清除这些数据。若先退出 App 再删除包，macOS 没有卸载回调，需手动删除上述目录与 `~/Library/Preferences/com.aha.jieyu.plist`。你在设置里指定到外部文件夹的 CSV 不会被自动删除。
- **联网行为**：仅在你主动使用时发生——调用你自己的模型 API、解惑查询维基 / 萌典公开接口、在线语音朗读。
- **API Key 存储**：明文存本机 `UserDefaults`，不入库、不导出；无账号、无遥测。
- **完全离线**：选 Ollama 或 Apple 本机模型、只用本机朗读，即可全程离线。OCR 与本机语音始终在设备端完成。

---

## 开源协议与致谢

[MIT License](LICENSE) © 2026 Aha (解语) · Created by Leo，基于 [iuhoay/lumo](https://github.com/iuhoay/lumo) 的 MIT 许可继续开发。

感谢原作者打下扎实的原生 macOS 基础与流式体验。另感谢 [KeyboardShortcuts](https://github.com/sindresorhus/KeyboardShortcuts)、[XcodeGen](https://github.com/yonaskolb/XcodeGen)，以及解惑来源 [维基百科 / 维基词典](https://www.wikimedia.org) 与 [萌典](https://www.moedict.tw)。
