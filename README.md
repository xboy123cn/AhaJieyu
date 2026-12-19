<p align="center">
  <img src="assets/banner.png" alt="Aha_解语 — macOS 菜单栏翻译与语言学习助手" width="100%">
</p>

<h1 align="center">Aha_解语 for macOS</h1>

<p align="center">
  一个常驻菜单栏的原生 macOS 应用：翻译、解惑、造句、朗读，把外文词句变成记得住的助记卡。
</p>

<p align="center">
  [<img src="https://img.shields.io/badge/license-MIT-blue.svg" alt="MIT License">](LICENSE)
  <img src="https://img.shields.io/badge/macOS-26%2B-lightgrey.svg" alt="macOS 26+">
  <img src="https://img.shields.io/badge/Swift-6-orange.svg" alt="Swift">
</p>

---

## 目录

1. [Aha_解语是什么，为什么叫这个名字](#1-aha_解语是什么为什么叫这个名字)
2. [为什么开发这个软件](#2-为什么开发这个软件)
3. [功能介绍](#3-功能介绍)
4. [软件截图与演示](#4-软件截图与演示)
5. [安装方法](#5-安装方法)
6. [API 配置方法](#6-api-配置方法)
7. [隐私说明](#7-隐私说明)
8. [开源协议及致谢](#8-开源协议及致谢)

---

## 1. Aha_解语是什么，为什么叫这个名字

**Aha_解语** 是一个跑在 macOS 菜单栏里的原生语言学习小工具：你在任何地方遇到看不懂的外文词句，复制一下，它就自动翻译；想深入理解，就「解惑」——大模型给综合解释，维基百科、维基词典、萌典给可溯源的原文摘录；想记住，就点「加入助记卡」；想听发音，本机语音和在线真人语音各有按钮。整个过程不用打开浏览器，不用切换应用。

它是 [iuhoay/lumo](https://github.com/iuhoay/lumo) 的一个 fork，在原生 Swift / SwiftUI 的基础上，按中文学习者的习惯重做了交互与数据层。

**名字的含义**：

- **Aha** —— 就是那声「啊哈！」，恍然大悟的瞬间。学语言最爽的就是这个：一个原本陌生的词，突然懂了。Also, "Aha" 短、好记、跨语言几乎通用。
- **解语** —— 取自「解语花」（懂人话、善解人意的花），也有「解开语句」的字面双关：把一句读不懂的外文，拆开、讲透、让你真正「解」得开。

合起来就是：**帮你「啊哈」一下就懂了的语言工具**。

技术上它是 **local-first（本地优先）** 的：常驻菜单栏，不常驻 Dock，没有传统主窗口；点图标或按快捷键唤出一个浮动面板，用完即走。你的原文、译文、历史、助记卡全在本机，模型由你自己选。

---

## 2. 为什么开发这个软件

学外语时最常见的几个痛点：

- **查词工具太「浅」**：很多翻译器只给一个对应词，想知道「这个词为什么这么用、和近义词有什么区别」还得另开搜索引擎。
- **问了就忘**：看懂一次不等于记住。没有地方把查过的词、辨析过的概念沉淀下来，下次遇到还得重查。
- **读音靠猜**：文字答案没有真人发音，或者只有一个机械电子音；例句想听却听不到。
- **隐私顾虑**：把正在读的整段文字粘贴到网页版翻译，意味着这些内容可能离开你的电脑。
- **工具太重**：为了查一个词打开一个臃肿的应用，反而打断阅读。

Aha_解语 想做的，是把这条链路——**查 → 懂 → 记 → 读**——收进一个随时唤出、用完就走的小面板里：

1. 复制即翻译，不打断手头的事；
2. 不懂就追问，例句带中文翻译，还能逐句朗读；
3. 解惑时把「模型怎么解释」和「权威来源怎么说」分开摆，能点开原文核实；
4. 一键存进助记卡，按「生词本 / 概念」分开，日后可翻阅、可朗读、可导入导出；
5. 所有文本默认留在本机，联网只发生在你主动配置模型 API 与在线语音时。

这个 fork 由 Leo 按自己的使用习惯改造并维护，MIT 开源，供有同样需求的人免费使用。

---

## 3. 功能介绍

### 三个页签，一键切换（⌘1 / ⌘2 / ⌘3）

| 页签 | 作用 |
| --- | --- |
| **解语** | 翻译、润色、解惑，以及追问、造句、朗读、加入助记卡 |
| **助记卡** | 分「生词本 / 概念」两类翻阅、朗读、追问、导入导出 CSV |
| **剪贴板** | 保存常用语，可朗读、可翻译 |

### 解语页能做什么

- **翻译 / 润色 / 解惑** 三种模式，片段用流式输出逐字呈现。
- **解惑**：大模型给出综合释义，应用另外从**维基百科、维基词典、萌典**查证并展示原文摘录与「查看原文」永久链接，来源与模型解释分开呈现，可溯源、可整段选择复制。查询固定走中文来源。
- **复制即翻译**：翻译窗口打开时，在任意应用里选中文字按 ⌘C，内容自动填入并立刻翻译（不需要辅助功能权限）。
- **屏幕取字 OCR**：框选屏幕任意区域，用 macOS Vision 在本地识别文字，不联网。首次使用需授予「屏幕录制」权限。
- **追问**：对结果继续提问，回答语言可在设置里选「总是中文」或「用目标外语」，每句都带朗读按钮。
- **造句**：给出目标外语例句 + 中文翻译 + 用法讲解，三行都带朗读按钮。
- **加入助记卡**：在解语页点一次即可收藏；翻译 / 造句归「生词本」，解惑内容（含来源链接）归「概念」。
- **双引擎朗读**：本机系统语音（离线免费）与在线真人语音（MiniMax / 阿里云百炼 CosyVoice）各一个喇叭，可切换音色；同一句重复播放走缓存，不重复计费。

### 数据与历史

- **解语历史**：带搜索、重译、删除的浏览窗口；可在设置里限制「保留最近 N 条 / N 天」，或一键清空。
- **助记卡 / 剪贴板 CSV**：可导入导出，导入按词条增量合并、不覆盖已有数据；存储路径可自定义（含 iCloud Drive）。

### 支持的模型服务

| 服务 | 说明 |
| --- | --- |
| OpenAI | 官方 API |
| Anthropic | Claude |
| OpenAI Compatible | DeepSeek、MiniMax 等兼容端点（国内 MiniMax 用 `https://api.minimax.cn`） |
| 阿里云百炼 | DashScope OpenAI 兼容模式；语音用 CosyVoice |
| Ollama | 本机运行，无需 API Key |
| Apple 本机模型 | Apple Intelligence 设备端模型，无需联网与 Key（需支持机型 / macOS 26+） |

每种服务独立保存各自的 API Key 与 Base URL，切换服务不会串用。

### 其他

- **PopClip 扩展**（可选）：选中文字一键送入应用，扩展只负责触发，处理都在原生 App 内。
- **全局快捷键**：「新建解语」「OCR 屏幕文字」可自行录制，默认不占用系统组合键。
- **应用内更新**：通过 Sparkle 检查（需维护者发布 appcast 后生效）。

---

## 4. 软件截图与演示

**解语页** —— 输入原文、选模式、执行；结果逐句可朗读，下方追问一句继续深入：

<p align="center">
  <img src="assets/screenshot-translate.png" alt="解语界面：原文输入、翻译/造句/执行、目标语言与朗读、追问框" width="560">
</p>

**助记卡页** —— 分「生词本 / 概念」两类，每条带本机与在线两个朗读按钮：

<p align="center">
  <img src="assets/screenshot-cards.png" alt="助记卡界面：生词本/概念切换、卡片列表与朗读删除按钮" width="560">
</p>

**操作演示（GIF）** —— 早期版本的快速演示，展示「唤出面板 → 翻译 → 朗读」的核心流程（界面细节以当前版本为准）：

<p align="center">
  <img src="assets/demo.gif" alt="Aha_解语 操作演示" width="600">
</p>

> 顶部横幅见 `assets/banner.png`，应用图标在 `mac-app/AhaJieyu/Assets.xcassets/`。

---

## 5. 安装方法

### 方式一：下载 Release（推荐）

1. 从 [Releases](../../releases/latest) 下载 `Aha_解语.zip`。
2. 解压，把 `Aha_解语.app` 移到 `/Applications`。
3. 应用为 ad-hoc 签名、未公证，首次打开前执行一次（去掉 macOS 的 quarantine 标记）：

   ```sh
   xattr -dr com.apple.quarantine /Applications/Aha_解语.app
   ```

4. 从菜单栏的星星图标启动即可（Dock 里不会出现）。

> **关于系统权限**：屏幕取字 OCR 首次使用会请求「屏幕录制」权限，请允许后**完全退出应用再重开**一次。应用代码会主动弹授权框；若之前拒绝过导致不再弹出，请到「系统设置 → 隐私与安全性 → 屏幕录制」里手动打开。

> **注意**：每次更新重装，ad-hoc 签名会变化，屏幕录制权限可能需要重新授予一次。

### 方式二：从源码构建

要求 **macOS 26+**、**Xcode 26+**、[XcodeGen](https://github.com/yonaskolb/XcodeGen)。

```sh
brew install xcodegen
git clone <你的仓库地址>.git Aha_解语
cd Aha_解语/mac-app
xcodegen generate
open Aha_解语.xcodeproj
```

在 Xcode 里选 `Aha_解语` scheme 构建运行。Xcode 工程由 `project.yml` 生成，不入库。

本机一键构建 / 验证：

```sh
./mac-app/test.sh build          # xcodebuild Debug
bash tools/verify.sh             # 纯逻辑断言（无需 Xcode 测试宿主）
```

---

## 6. API 配置方法

点菜单栏图标 →「设置…」，先选 **Provider**，再填对应参数。不同服务各自独立保存，互不干扰。

### 各服务填法

| Provider | Base URL | Model 示例 | API Key |
| --- | --- | --- | --- |
| OpenAI | `https://api.openai.com/v1` | `gpt-4o-mini` | 需要 |
| Anthropic | 默认即可 | `claude-3-5-sonnet-latest` | 需要 |
| OpenAI Compatible | 按服务填 | 见下 | 需要 |
| 阿里云百炼 | DashScope 兼容端点 | `qwen-plus` | 需要 |
| Ollama | `http://localhost:11434/v1` | `llama3.2` | 不需要 |
| Apple 本机模型 | — | 设备端自动 | 不需要 |

**OpenAI Compatible 常见端点**：

- MiniMax 国内订阅：`https://api.minimax.cn`（模型名按你订阅里实际可用的填，如 `MiniMax-M1`；若报 404 或不支持思考参数，换用兼容的 OpenAI 系列模型或关闭思考）
- DeepSeek：`https://api.deepseek.com`（模型如 `deepseek-chat`、默认 `deepseek-v4-flash`）

填完直接在解语页输入文字点「执行」，能出结果即配置完成。应用默认模型是 `deepseek-v4-flash`，可随时在设置里改。

### 其他常用设置

| 设置项 | 说明 |
| --- | --- |
| 默认目标语言 / 回译语言 | 外文翻成什么语言；输入已是目标语言时翻成什么 |
| 追问回答语言 | 总是中文 / 用目标外语（例句始终用目标外语并附中文翻译） |
| 复制即翻译 | 开关剪贴板监听（仅翻译窗口打开时生效） |
| 朗读音色 | 本机音色、MiniMax 在线音色（可从 API 加载）、阿里云音色 |
| 解语历史 | 保留最近条数 / 天数、一键清空 |
| CSV 文件 | 助记卡与剪贴板 CSV 的路径、导入、导出 |
| 快捷键 | 新建解语、OCR 屏幕文字（自行录制） |
| 更新 | 后台自动检查 / 手动检查（需仓库发布 appcast 后生效） |

> **关于在线语音**：要用真人音色，除模型服务的 Key 外，还需在设置里填 MiniMax 或阿里云百炼的 Key（可复用同一个服务的 Key），并在音色列表里选择对应音色。本机语音无需任何配置、离线可用。

> **关于 API Key 的存储**：因为应用是 ad-hoc 签名、没有稳定的代码身份，Keychain 无法为它绑定「始终允许」，每次启动都会弹窗。因此 Key 以明文存在本应用的 `UserDefaults` 中——这是本地个人工具的取舍。Key 不会写入助记卡 CSV，也不会上传。请不要把包含真实 Key 的配置截图公开发布。

---

## 7. 隐私说明

- **数据全部在本地**：原文、译文、追问、造句、解语历史、助记卡、剪贴板常用语，都保存在你 Mac 的 `~/Library/Application Support/com.aha.jieyu.dev/`，不上传、不同步、不分析。
- **唯一的联网行为**，都发生在你主动使用之后：
  1. 调用你自己配置的大模型 API（翻译 / 解惑 / 追问 / 造句时，会把相关文本发给对应服务商）；
  2. 解惑时查询维基百科 / 维基词典 / 萌典的公开 API（只发送你输入的词句）；
  3. 使用在线真人语音时，把要朗读的句子发给 MiniMax / 阿里云百炼。
  4. 应用内更新检查（Sparkle，仅拉取版本信息）。
- **OCR 完全离线**：屏幕取字用 macOS Vision 在本机完成，截图不上传。
- **本机语音完全离线**：系统 AVSpeechSynthesizer，不需要网络。
- **API Key 只在本机**：存于本应用的 `UserDefaults`（明文，见上文说明），不写入导出的 CSV，也不包含在仓库里。
- **无遥测、无统计、无账号**：应用不收集使用数据，不需要登录。

如果你对隐私有更高要求：选 **Ollama** 或 **Apple 本机模型** 作为模型服务，关掉在线语音、只用本机朗读，那么除了可选的更新检查，应用可以完全离线工作。

---

## 8. 开源协议及致谢

### 协议

本项目以 [MIT License](LICENSE) 开源，可自由使用、修改、分发。

```
MIT License
Copyright (c) 2026 iuhoay · Aha_解语 contributors (Created by Leo)
```

上游 iuhoay/lumo 的 MIT 版权声明按许可要求保留；本 fork 的新增部分由 Aha_解语 contributors 署名。

### 致谢

- **[iuhoay/lumo](https://github.com/iuhoay/lumo)** —— 感谢原作者提供了扎实的原生 macOS 应用基础与流畅的流式体验，这个项目是在他的工作上生长出来的。
- [Sparkle](https://sparkle-project.org) —— 应用内更新
- [KeyboardShortcuts](https://github.com/sindresorhus/KeyboardShortcuts) —— 全局快捷键
- [XcodeGen](https://github.com/yonaskolb/XcodeGen) —— 工程生成
- [维基百科 / 维基词典](https://www.wikimedia.org) 与 [萌典](https://www.moedict.tw) —— 解惑功能的可信释义来源

---

<details>
<summary><b>维护者发布清单</b>（fork 后开源到自己的 GitHub 仓库时看这里）</summary>

1. **换 remote**：`git remote set-url origin https://github.com/<你的用户名>/<仓库名>.git`，然后 `git push -u origin main`。当前 remote 仍指向上游 `iuhoay/lumo`。
2. **替换文档里的占位符**：`mac-app/project.yml` 注释里的 `SUFeedURL`（自动更新地址），以及官网页面 `docs/index.html` / `docs/zh/index.html` 中的 `YOUR-REPO` / `YOUR-SITE`（约 30 处）。本 README 与 PopClip 扩展文档已清理，无占位符。
3. **自动更新**：在 `project.yml` 填好 `SUFeedURL`，用 `bin/release` 打包 `Aha_解语.zip` 并生成带 Sparkle 签名的 `appcast.xml`，随 Release 一起发布。签名私钥请本地保管、不要入库。
4. **签名 / 公证**：若希望用户免 `xattr`，需要 Apple Developer ID 签名并公证（当前为 ad-hoc，README 里的 `xattr` 步骤是必需的）。
5. **确认无敏感信息入库**：API Key 只在用户本机 `UserDefaults`，仓库与 CSV 都不含 Key；再跑一遍 `git status` 确认没有 `.env`、本地配置、构建产物。
6. **打 tag**：`git tag v1.0.0 && git push --tags`，Release 页面上传 zip 与 appcast。本地已准备好 `v1.0.0` tag，换好 remote 后一并 push。

</details>
