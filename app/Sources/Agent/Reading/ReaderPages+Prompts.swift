import Foundation
import Shared

// 给其他 AI 的字里，讲提示词的那几段（提示词第 09 张）：搜到的一条一行；读一条时原文放在代码框里，和窗口里复制的一字不差。
extension ReaderPages {
    private static let lead = 120

    // MARK: - 搜到的

    static func prompts(_ found: PromptHits) -> String? {
        guard !found.hits.isEmpty else { return nil }
        let listed = found.exact > found.hits.count ? "一共 \(found.exact) 条，先列 \(found.hits.count) 条。写得更具体再找一次，能找得更准。" : ""
        let lines = found.hits.map { one in
            "- \(one.prompt.title)（\(sort(one))）：\(flat(one.prompt.line ?? one.prompt.text, lead))　编号 p\(one.prompt.id)"
        }
        return ["## 提示词", found.exact == 0 ? close : listed, lines.joined(separator: "\n")].filter { !$0.isEmpty }.joined(separator: "\n\n")
    }

    /// 图片 · 海报 · GPT Image
    private static func sort(_ one: PromptHits.Hit) -> String { facts([one.prompt.kind.name, one.category, one.prompt.model ?? ""]) }

    // MARK: - 读一条

    /// steps 是做它以前要先做的那几条，照先后
    static func prompt(_ one: PromptHits.Hit, item: String?, steps: [(id: Int64, title: String)] = [], timeZone: TimeZone) -> String {
        let prompt = one.prompt
        let author = prompt.author + (prompt.handle.map { "（@\($0)）" } ?? "")
        let published = prompt.published.map { "发布 " + LocalTime.day($0, timeZone) } ?? ""
        let from = facts([author, published, "存于 " + LocalTime.day(prompt.saved, timeZone), origin(prompt.url)])
        var parts = ["# \(prompt.title)", "\(sort(one)) 的提示词", prompt.line ?? "", "出自 " + from + (item.map { "　收藏的编号 \($0)" } ?? "")]
        if !steps.isEmpty { parts.append("要先照这几条把图做出来，再喂给它：" + steps.map { "\($0.title)（编号 p\($0.id)）" }.joined(separator: "、")) }
        let slots = Self.slots(prompt)
        if !slots.isEmpty { parts.append("留给人换的几处：" + slots.map { "「\($0)」" }.joined()) }
        switch prompt.references {
        case 0: break
        case 1...: parts.append("用的时候要另配 \(prompt.references) 张参考图。")
        default: parts.append("用的时候要另配参考图。")
        }
        switch prompt.heard {
        case .picture: parts.append("这段字是从图里认出来的，可能有错字。")
        case .video: parts.append("这段字是从视频里听出来的，可能有错字。")
        case nil: break
        }
        parts.append("## 原文\n\n" + fenced(prompt.text))
        if let chinese = prompt.chinese { parts.append("## 中文\n\n" + fenced(chinese.text)) }
        if let translation = prompt.translation { parts.append("## 作者给的另一种文字\n\n" + fenced(translation)) }
        return parts.filter { !$0.isEmpty }.joined(separator: "\n\n")
    }

    private static func fenced(_ text: String) -> String { Library.fenced(text).joined(separator: "\n") }

    /// 可替换的几处写着什么，一样的只写一回
    private static func slots(_ prompt: PromptAPI.Prompt) -> [String] {
        let units = Array(prompt.text.utf16)
        var seen: Set<String> = []
        return prompt.slots.compactMap { slot in
            guard slot.at >= 0, slot.length > 0, slot.at + slot.length <= units.count else { return nil }
            let words = String(decoding: units[slot.at..<slot.at + slot.length], as: UTF16.self)
            return seen.insert(words).inserted ? words : nil
        }
    }
}
