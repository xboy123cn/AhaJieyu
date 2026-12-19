import Foundation

/// Which language the tutor uses for follow-up answers.
enum FollowUpAnswerLanguage: String, CaseIterable, Identifiable {
    /// Answer in the current target (foreign) language — good for immersion.
    case target
    /// Always answer in Chinese — easier to understand.
    case chinese

    var id: String { rawValue }

    var title: String {
        switch self {
        case .target: return "用对应语言回答"
        case .chinese: return "总是用中文回答"
        }
    }
}

/// Prompts for the vocabulary-tutor follow-up flow: explanations in the user's
/// target language, and a strict JSON request for structured card generation.
enum VocabTutor {
    /// System prompt for follow-up questions about a translated word/sentence.
    /// `answerLanguage` decides whether the reply is in the foreign target
    /// language or always in Chinese. Defaults to target to keep callers that
    /// omit the parameter (and the pure-logic tests) working unchanged.
    static func systemPrompt(target: String, answerLanguage: FollowUpAnswerLanguage = .target) -> String {
        let answerIn = answerLanguage == .chinese ? "中文" : target
        return """
        你是一位耐心的语言学习导师。用户正在学习外语，会用中文或\(target)提问。请用\(answerIn)回答，做到：
        - 先直接回答问题，再给出必要解释；
        - 区分近义词时说明语义、语气和使用场景的差异，并各给一个地道例句；
        - 讲解搭配、常见用法和易错点；
        - 每个例句都用 \(target) 书写，便于朗读学习；
        - 保持简洁清晰，用 Markdown 列表组织要点，每个要点单独成行。
        """
    }

    /// User prompt asking the model to emit only JSON matching `VocabCardParser`.
    static func cardUserPrompt(text: String, target: String) -> String {
        """
        根据下面的内容生成一张单词卡，用\(target)作为释义与例句译文的语言。
        只输出一个 JSON 对象，不要任何解释、前后缀或代码围栏。字段如下：
        - word: 被讲解的单词或短语（原文）
        - meaning: 用\(target)写的中文/目标语释义
        - example: 一个使用该单词的地道原文例句
        - exampleTranslation: 例句的\(target)译文

        内容：
        \(text)
        """
    }

    /// System prompt for the "造句" (make a sentence) button. Forces a strict
    /// JSON object so `SentenceParser` can reliably split sentence/explanation.
    static let sentenceSystemPrompt = "你是一位语言学习导师。只输出符合要求的 JSON 对象，不要解释、前后缀或代码围栏。"

    /// Rotating style hints. Each "造句" tap advances the variant so the model
    /// gets a different instruction and produces a genuinely different sentence
    /// instead of the same low-temperature completion every time.
    private static let sentenceStyles = [
        "用日常口语、生活化的场景",
        "用职场或工作场景",
        "用旅行或外出场景",
        "用一段简短对话中的一句话",
        "描述过去发生的一件事",
        "描述将来的计划或打算",
        "用科技或网络相关的话题",
        "用食物、烹饪或餐厅场景",
        "用一个带 emotion 或感受的句子",
        "用一个反问或感叹语气",
    ]

    /// User prompt: one natural example sentence using the given word/phrase,
    /// plus an explanation in the user's target language. `variant` rotates the
    /// scenario so repeated taps don't return the identical sentence.
    static func sentenceUserPrompt(text: String, target: String, variant: Int = 0) -> String {
        let style = sentenceStyles[abs(variant) % sentenceStyles.count]
        return """
        请用下面的单词或短语造一个地道、自然的例句。例句必须用 \(target) 书写（这是要朗读出来的句子），
        给出这句例句的中文翻译，再用中文解释它的含义与用法要点。
        造句风格要求：\(style)。
        这是第 \(variant + 1) 次造句，请换一个和之前不同的语境与用词，不要套用常见模板句。
        只输出一个 JSON 对象，不要任何解释、前后缀或代码围栏。字段如下：
        - sentence: 用 \(target) 写的例句（外语原句，会被朗读）
        - translation: 上面这句例句的中文翻译
        - explanation: 用中文写的含义与用法解释

        单词或短语：
        \(text)
        """
    }
}
