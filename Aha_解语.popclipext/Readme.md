# Aha_解语

Send selected text to [Aha_解语](https://github.com/xboy123cn/AhaJieyu), a menu-bar app that translates, polishes, or explains it.

Install Aha_解语.app first. Download `Aha_解语.zip` from the project's Releases page, unzip it, and move `Aha_解语.app` to `/Applications`. The app is ad-hoc signed and not notarized, so clear the quarantine flag once before the first launch:

```sh
xattr -dr com.apple.quarantine /Applications/Aha_解语.app
```

Then select text and use **Translate**, **Polish**, or **Explain** in the PopClip bar. Provider, model, API key, and languages are set in the app, not in this extension.

## Privacy

This extension does not contact a server. It passes the selected text to Aha_解语.app on this Mac: in an `aha://` URL, or via the clipboard when the selection is longer than 6000 characters. Aha_解语 then sends that text to the provider you configured — OpenAI, Claude, DeepSeek, another OpenAI-compatible host, Alibaba Bailian, or local Ollama — unless you choose Apple's on-device model, which stays on the Mac.

## Requirements

- PopClip 2024.5 (build 4578) or later
- macOS 26 or later, for Aha_解语.app
- Aha_解语.app installed

## 中文

先安装 Aha_解语.app（从项目 Releases 页下载 `Aha_解语.zip`）。应用为 ad-hoc 签名、未公证，首次打开前执行一次：

```sh
xattr -dr com.apple.quarantine /Applications/Aha_解语.app
```

选中文字后点 PopClip 栏的**翻译**、**润色**或**解惑**。服务商、模型和语言在 app 的设置里配置。选中文字只交给本机的 Aha_解语.app；是否发到第三方，取决于你在 app 里选的服务商。选 Apple 端侧模型则不离开这台 Mac。

## Changelog

- 2026-12-19: Renamed Summarize → Explain; URL scheme `aha`.
- 2026-10-10: Initial directory submission.
