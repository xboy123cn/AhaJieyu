<p align="center">
  <img src="assets/banner.png" alt="Aha_解语 — macOS 菜单栏翻译与语言学习助手" width="100%">
</p>

<h1 align="center">Aha_解语 for macOS</h1>

<p align="center">
  一个常驻菜单栏的原生 macOS 应用：翻译、解惑、造句、朗读，把外文词句变成记得住的助记卡。
</p>

<p align="center">
  <a href="LICENSE"><img src="https://img.shields.io/badge/license-MIT-blue.svg" alt="MIT License"></a>
  <img src="https://img.shields.io/badge/macOS-26%2B-lightgrey.svg" alt="macOS 26+">
  <img src="https://img.shields.io/badge/Swift-6-orange.svg" alt="Swift">
</p>

---

## 这是什么

**Aha_解语** 是从 [iuhoay/lumo](https://github.com/iuhoay/lumo) fork 出来的一个 macOS 菜单栏小工具。它把「查词 → 翻译 → 追问 → 造句 → 收藏 → 朗读」串成一条流畅的学习路径，所有结果都留在本地，模型由你自己选。

它不常驻 Dock，没有主窗口；点菜单栏图标或按快捷键唤出一个浮动面板，用完即走。

## 主要功能

### 三个页签，一键切换（⌘1 / ⌘2 / ⌘3）

| 页签 | 作用 |
| --- | --- |
| **解语** | 翻译、润色、解惑，以及追问、造句、朗读、加入助记卡 |
| **助记卡** | 分「生词本 / 概念」两类翻阅、朗读、追问、导入导出 CSV |
| **剪贴板** | 保存常用语，可朗读、可翻译 |

### 解语页能做什么

- **翻译 / 润色 / 解惑** 三种模式，片段用流式输出逐字呈现。
- **解惑**：大模型给出综合释义，应用另外从**维基百科、维基词典、萌典**查证并展示原文摘录与「查看原文」永久链接，来源与模型解释分开呈现，可溯源、可整段选择复制。
- **复制即翻译**：翻译窗口打开时，在任意应用里选中文字按 ⌘C，内容自动填入并立刻翻译（不需要辅助功能权限）。
- **屏幕取字 OCR**：框选屏幕任意区域，用 macOS Vision 在本地识别文字，不联网。
- **追问**：对结果继续提问，回答语言可选「总是中文」或「用目标外语」，每句都带朗读按钮。
- **造句**：给出目标外语例句 + 中文翻译 + 用法讲解，逐句可朗读。
- **加入助记卡**：在解语页点一次即可收藏；翻译/造句归「生词本」，解惑内容（含来源链接）归「概念」。
- **双引擎朗读**：本机系统语音（离线免费）与在线真人语音（MiniMax / 阿里云百炼 CosyVoice）各一个喇叭，可切换音色；同一句重复播放走缓存，不重复计费。

### 数据与历史

- **解语历史**：带搜索、重译、删除的浏览窗口；可在设置里限制「保留最近 N 条 / N 天」，或一键清空。
- **助记卡 / 剪贴板 CSV**：可导入导出，导入按词条增量合并、不覆盖已有数据；存储路径可自定义（含 iCloud Drive）。
- **隐私**：原文、译文、历史、CSV 全部保存在本机 `~/Library/Application Support/com.aha.jieyu.dev/`，不上传。唯一的网络请求是你主动配置的大模型 API 与可选的在线语音。

### 支持的模型服务

| 服务 | 说明 |
| --- | --- |
| OpenAI | 官方 API |
| Anthropic | Claude |
| OpenAI Compatible | DeepSeek、通义等兼容端点（如 MiniMax 国内端点 `https://api.minimax.cn`） |
| 阿里云百炼 | DashScope OpenAI 兼容模式；语音用 CosyVoice |
| Ollama | 本机运行，无需 API Key |
| Apple 本机模型 | Apple Intelligence 设备端模型，无需联网与 Key（需支持机型 / macOS 26+） |

每种服务独立保存各自的 API Key 与 Base URL，切换服务不会串用。

## 安装

### 方式一：下载 Release（推荐）

从 [Releases](../../releases/latest) 下载 `Aha_解语.zip`，解压后把 `Aha_解语.app` 移到 `/Applications`。

应用为 ad-hoc 签名、未公证，首次打开前需执行一次（去掉 quarantine 标记）：

```sh
xattr -dr com.apple.quarantine /Applications/Aha_解语.app
```

之后从菜单栏图标启动即可（Dock 里不会出现）。

> 屏幕取字 OCR 首次使用会请求「屏幕录制」权限，请允许后**完全退出应用再重开**一次。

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

## 配置

点菜单栏图标 →「设置…」：

| 设置项 | 说明 |
| --- | --- |
| Provider / Base URL / Model / API Key | 按服务分别填写；本机服务无需 Key |
| 默认目标语言 / 回译语言 | 外文翻成什么语言；输入已是目标语言时翻成什么 |
| 追问回答语言 | 总是中文 / 用目标外语 |
| 复制即翻译 | 开关剪贴板监听（仅翻译窗口打开时生效） |
| 朗读音色 | 本机音色、MiniMax 在线音色（可从 API 加载）、阿里云音色 |
| 解语历史 | 保留最近条数 / 天数、一键清空 |
| CSV 文件 | 助记卡与剪贴板 CSV 的路径、导入、导出 |
| 快捷键 | 新建解语、OCR 屏幕文字（默认不占用系统组合键，自行录制） |
| 更新 | 后台自动检查 / 手动检查（需仓库发布 appcast 后生效） |

> **关于 API Key 的存储**：因为应用是 ad-hoc 签名、没有稳定的代码身份，Keychain 无法为它绑定「始终允许」，每次启动都会弹窗。因此 Key 以明文存在本应用的 `UserDefaults` 中——这是本地个人工具的取舍。Key 不会写入助记卡 CSV，也不会上传。请不要把包含真实 Key 的配置截图公开发布。

## 使用

- **菜单栏**：点图标 →「新建解语…」，粘贴或输入文字，选模式后点「执行」（⌘↵）。
- **复制即翻译**：打开翻译窗口后，在别处复制文字即可自动填入并翻译。
- **OCR**：菜单栏 →「OCR 屏幕文字…」或你录制的快捷键，框选屏幕区域。
- **历史**：菜单栏 →「解语历史…」（⌘Y）。
- **助记卡 / 剪贴板**：用面板顶部 ⌘2 / ⌘3 切换。
- **PopClip**（可选）：安装仓库里的 `Aha_解语.popclipext`，选中文字一键送入应用。扩展只负责触发，实际处理都在原生 App 内。

## 致谢

本项目 fork 自 [**iuhoay/lumo**](https://github.com/iuhoay/lumo)，感谢原作者提供了扎实的原生 macOS 应用基础与流畅的流式体验。在此之上增加了助记卡、解惑信息源、双引擎朗读、复制即翻译、历史保留策略等本地化学习功能。

同时感谢这些开源项目 / 服务：

- [Sparkle](https://sparkle-project.org) — 应用内更新
- [KeyboardShortcuts](https://github.com/sindresorhus/KeyboardShortcuts) — 全局快捷键
- [XcodeGen](https://github.com/yonaskolb/XcodeGen) — 工程生成
- [维基百科 / 维基词典 / 萌典](https://www.moedict.tw) — 解惑功能的可信释义来源

## 许可证

[MIT](LICENSE) © 2026 iuhoay · Aha_解语 contributors (Created by Leo)

上游 MIT 版权声明按许可要求保留；新增部分的贡献者一并署名。

---

## 维护者发布清单（fork 后开源时看这里）

如果你是这个 fork 的维护者、准备把它发布到自己的 GitHub 仓库，需要：

1. **换 remote**：`git remote set-url origin https://github.com/<你的用户名>/<仓库名>.git`，然后 `git push -u origin main`。当前 remote 仍指向上游 `iuhoay/lumo`。
2. **替换文档里的占位符**：`mac-app/project.yml` 注释里的 `SUFeedURL`（自动更新地址），以及官网页面 `docs/index.html` / `docs/zh/index.html` 中的 `YOUR-REPO` / `YOUR-SITE`（约 30 处）。本 README 与 PopClip 扩展文档已清理，无占位符。
3. **自动更新**：在 `project.yml` 填好 `SUFeedURL`，用 `bin/release` 打包 `Aha_解语.zip` 并生成带 Sparkle 签名的 `appcast.xml`，随 Release 一起发布。签名私钥请本地保管、不要入库。
4. **签名 / 公证**：若希望用户免 `xattr`，需要 Apple Developer ID 签名并公证（当前为 ad-hoc，README 里的 `xattr` 步骤是必需的）。
5. **确认无敏感信息入库**：API Key 只在用户本机 `UserDefaults`，仓库与 CSV 都不含 Key；再跑一遍 `git status` 确认没有 `.env`、本地配置、构建产物。
6. **打 tag**：`git tag v1.0.0 && git push --tags`，Release 页面上传 zip 与 appcast。本地已准备好 `v1.0.0` tag，换好 remote 后一并 push。
