import Foundation

/// What the LLM should do with the selected text.
enum TranslationMode: String, CaseIterable, Identifiable {
    case translate
    case polish
    case summarize

    var id: String {
        rawValue
    }

    var title: String {
        switch self {
        case .translate: return String(localized: "Translate")
        case .polish: return String(localized: "Polish")
        case .summarize: return "解惑"
        }
    }

    var symbol: String {
        switch self {
        case .translate: return "character.bubble"
        case .polish: return "wand.and.stars"
        case .summarize: return "questionmark.circle"
        }
    }

    /// System prompt for this mode. `target` is the resolved target language name.
    func systemPrompt(target: String) -> String {
        let formattingInstruction = """
        Preserve the user's original structure: paragraph breaks, headings, bullet or numbered lists, \
        indentation, inline code, code blocks, URLs, and Markdown formatting such as **bold** or `code`. \
        Do not collapse structured input into a single paragraph.
        """

        switch self {
        case .translate:
            return """
            You are a professional translator. Translate the user's text into \(target). \
            Output only the translation, with no explanations, no quotation marks, and no extra text. \
            Preserve the punctuation style of the target language. \(formattingInstruction)
            """
        case .polish:
            return """
            You are a professional writing editor. Improve the user's text for clarity, grammar, \
            tone, and natural flow while keeping the original language and meaning. \
            Output only the improved text, with no explanations or quotation marks. \(formattingInstruction)
            """
        case .summarize:
            // "解惑" (explain/clarify): the model supplies the SYNTHESIZED
            // explanation and usage notes. Verifiable encyclopedic/dictionary
            // excerpts (Wikipedia / Wiktionary / 萌典) are fetched separately
            // and rendered as their own labeled source cards, so the model must
            // NOT invent citations here.
            return """
            你是一位耐心的语言讲解员。用户给出一个词、短语或句子，请你用中文给出「综合解释」，帮用户彻底解惑。聚焦以下层面：
            1. 核心释义：基本含义、词性、常见义项与搭配；
            2. 用法解读：语气与使用场景、近义辨析、常见搭配、易错点；
            3. 例句：用 \(target) 书写地道例句并附中文翻译。

            严格要求：
            - 用中文讲解；按上面层面组织，层面之间用 Markdown 分割线 --- 单独成行隔开；
            - 每个层面用二级标题标注，要点分条列出，每条单独成行，层次清晰；
            - 百科与词典的原文出处会由应用另外从维基百科、维基词典、萌典等可信来源查证并单独展示，你只需给出综合解释与用法要点，不要声称引用了某个具体网站、条目或链接，也不要编造出处；
            - 缺失的层面可以跳过，不要编造。
            """
        }
    }
}
