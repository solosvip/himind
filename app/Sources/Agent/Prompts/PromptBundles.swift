import Foundation

// 一条收藏给了很多条的，在页上收成一格「合集」（提示词第 07 张）。整理完那一刻定：以后删掉几条、换了分类，剩下的还在一起；重新整理时再定一回。
extension PromptRecords {
    /// 同一类有几条以上收成一个；废纸篓里的一起数
    static let crowd = 10

    /// 这条收藏里够多的那一类记下合集叫什么，不够的不记
    func bundle(_ item: Int64, author: String) throws {
        let lead = try database.rows("SELECT COALESCE(lead_translated, lead) FROM items WHERE id = ?", [.integer(item)]).first?[0].text ?? ""
        try database.execute("""
            UPDATE prompts SET collection =
              CASE WHEN (SELECT COUNT(*) FROM prompts AS same WHERE same.item_id = prompts.item_id AND same.kind = prompts.kind) >= ?1 THEN ?2 END
            WHERE item_id = ?3
            """, [.integer(Int64(Self.crowd)), .text(Self.headline(lead) ?? "\(author) 的提示词"), .integer(item)])
    }

    /// 合集叫收藏自己的题目。推文没有题目，拿第一行有字的顶上；网址、两头的表情去掉，太长的截短
    static func headline(_ lead: String) -> String? {
        for line in lead.split(whereSeparator: \.isNewline) {
            let plain = line.replacing(/https?:\/\/\S+/, with: " ").split(whereSeparator: \.isWhitespace).joined(separator: " ")
            guard plain.contains(where: { $0.isLetter || $0.isNumber }) else { continue }
            let name = trimmed(plain[...])
            guard name.count > 60 else { return String(name) }
            // 截短时不把一个英文词切成两半，也不停在开着的括号上
            var short = name.prefix(59)
            if let last = short.last, let next = name.dropFirst(59).first, isLatin(last), isLatin(next), let gap = short.lastIndex(of: " "),
               short[..<gap].count > 30 { short = short[..<gap] }
            return trimmed(short, "。.（(「『《【[“‘") + "…"
        }
        return nil
    }

    private static func isLatin(_ one: Character) -> Bool { one.isASCII && (one.isLetter || one.isNumber) }

    /// 两头的空白、表情、悬着的标点去掉；more 是另外要去掉的
    private static func trimmed(_ text: Substring, _ more: String = "") -> Substring {
        func loose(_ one: Character) -> Bool {
            one.isWhitespace || "：:，,、；;|｜/·•–—-→↓".contains(one) || more.contains(one)
                || one.unicodeScalars.first?.properties.generalCategory == .otherSymbol
        }
        var text = text.drop(while: loose)
        while let last = text.last, loose(last) { text.removeLast() }
        return text
    }
}
