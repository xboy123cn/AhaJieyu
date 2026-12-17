import Foundation

/// Prompts for the vocabulary-tutor follow-up flow: explanations in the user's
/// target language, and a strict JSON request for structured card generation.
enum VocabTutor {
    /// System prompt for follow-up questions about a translated word/sentence.
    static func systemPrompt(target: String) -> String {
        """
        你是一位耐心的语言学习导师。用户正在学习外语，会用\(target)提问。请用\(target)回答，做到：
        - 先直接回答问题，再给出必要解释；
        - 区分近义词时说明语义、语气和使用场景的差异，并各给一个地道例句；
        - 讲解搭配、常见用法和易错点；
        - 保持简洁清晰，用 Markdown 列表组织要点。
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
}
