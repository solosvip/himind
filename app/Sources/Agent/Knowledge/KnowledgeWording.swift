import Foundation

/// AI 写给用户看的一两句话（说法、为什么、还缺什么），末尾的标点收拾成一个样：不然列在一起，有的带句号、有的不带、有的断在冒号上。
/// 照抄的原话、主题页的正文、用户自己写的字不经过这里。
enum KnowledgeWording {
    /// 断在这几样上的，后面本来还有话
    private static let open: Set<Character> = ["。", "；", "，", "、", "："]
    /// 自己就收得住尾的
    private static let closed: Set<Character> = ["！", "？", "!", "?", "…"]

    /// 只有一句的，末尾不带句号；里头分了几句的带上
    static func ended(_ text: String) -> String {
        let text = bare(text)
        guard let last = text.last, !closed.contains(last) else { return text }
        // 句号后面还有字，才算分了几句；后面只是引号、括号的，是引着的那句自己的
        return text.contains(/[。！？][^」』”’）)\]]/) ? text + "。" : text
    }

    /// 几截接成一句：每一截自己带的句末标点先去掉（不然接出来是「。；」）
    static func joined(_ parts: [String]) -> String {
        ended(parts.map(bare).filter { !$0.isEmpty }.joined(separator: "；"))
    }

    private static func bare(_ text: String) -> String {
        var text = text.trimmingCharacters(in: .whitespacesAndNewlines)
        while let last = text.last, open.contains(last) || last.isWhitespace { text.removeLast() }
        return text
    }
}
