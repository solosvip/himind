import Foundation

// 回来还是外文算没翻成（待定第 197 张）：正文里带着英文提示词时，模型把它当成给自己的指令、原样回了英文，原来照样存下、标「译」。
// 判法只看两样：原文是不是一句正经话（代码、链接、@、#话题、专有名词不算），回来的有没有汉字。
enum Untranslated {
    /// 几个普通单词算一句话、算一段长话
    static let sentence = 3, paragraph = 8

    /// 回来的这一段还是外文
    static func isForeign(_ said: String, from original: String) -> Bool {
        guard weight(original) >= sentence else { return false }
        if !ChineseText.hasHan(said) { return true }
        // 日文原样回来里面本来就有汉字：照「一字不差、又有假名」认
        return ChineseText.hasKana(original) && said == original.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// 以前存下的一条译文：一个汉字都没有、又是一段长话的，当没翻过（详情回到「翻译」，再点重翻）。
    /// 只认长话：短的碎句是模型照原样留着的，当时就收下了
    static func isForeignSaved(_ parts: [String]) -> Bool {
        let text = parts.joined(separator: "\n")
        return !ChineseText.hasHan(text) && weight(text) >= paragraph
    }

    /// 这段字有几个普通单词：不带大写字母的（专有名词、产品名多半带大写）；假名三个字算一个
    static func weight(_ text: String) -> Int {
        let plain = noise.reduce(text) { $0.replacingOccurrences(of: $1, with: " ", options: .regularExpression) }
        let words = plain.split { !($0.isLetter || $0 == "'" || $0 == "’") || ChineseText.hasHan(String($0)) }
        let ordinary = words.reduce(0) { sum, word in
            if ChineseText.hasKana(String(word)) { return sum + max(1, word.count / 3) }
            return sum + (word.contains(where: \.isUppercase) ? 0 : 1)
        }
        // 标题写法（个个首字母大写）：四个词以上、带冠词介词这类的，照一句话算
        if words.count >= 4, words.contains(where: { functionWords.contains($0.lowercased()) }) { return max(ordinary, words.count) }
        return ordinary
    }

    private static let functionWords: Set<String> = ["a", "an", "the", "is", "are", "to", "of", "and", "in", "on", "for", "with", "you", "how", "why", "what"]

    /// 不是「话」的部分：代码、链接、邮箱、@、#、$、命令参数、路径和文件名
    private static let noise = [
        "(?s)```.*?(```|$)",
        "`[^`\n]*`",
        "\\]\\([^)\\s]*\\)",
        "(?i)\\b(https?|mailto):\\S+",
        "(?<![\\p{L}\\p{N}])[@#$][\\p{L}\\p{N}_.\\-]+",
        "(?<!\\S)--?[A-Za-z][A-Za-z0-9_\\-]*",
        "[A-Za-z0-9_\\-]*[/_\\\\.][A-Za-z0-9_/\\\\.\\-]*[A-Za-z0-9_]",
    ]
}
