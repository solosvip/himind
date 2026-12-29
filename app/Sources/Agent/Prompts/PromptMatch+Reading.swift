import Foundation

// 配图时要从字里看出来的（提示词第 12 张）：每条提示词、每张图在原文第几行，这条是不是本来就要画拼图。
extension PromptText {
    /// 每条提示词从 rows 的第几个起。库里只记着字，拿头上那几十个字回原文里找；开头一样的几条，照先后一条对一处。
    /// 分几段圈的（先给首帧、再让它动），头一段短的话往后就接不上了：八十个字找不到就少拿几个字再找
    func heads(of prompts: [String]) -> [Int?] {
        var letters: [UInt32] = [], owner: [Int] = []
        for row in rows.indices {
            guard let line = line(row) else { continue }
            let found = PromptFinding.key(line.text)
            letters += found
            owner += Array(repeating: row, count: found.count)
        }
        var from = 0
        return prompts.map { text in
            let whole = PromptFinding.key(text)
            for length in [80, 40, 20] {
                let head = Array(whole.prefix(length))
                guard let at = Self.place(of: head, in: letters, from: from) ?? Self.place(of: head, in: letters, from: 0) else { continue }
                from = at + 1
                return owner[at]
            }
            return nil
        }
    }

    private static func place(of piece: [UInt32], in whole: [UInt32], from start: Int) -> Int? {
        guard let lead = piece.first, start + piece.count <= whole.count else { return nil }
        return (start...(whole.count - piece.count)).first { whole[$0] == lead && whole[$0..<($0 + piece.count)].elementsEqual(piece) }
    }

    /// 这张图、这段视频写在 rows 的第几个
    func row(of medium: Medium) -> Int? {
        let mark = "〔\(medium.kind == .image ? "图" : "视频") \(medium.n)〕"
        return rows.firstIndex { if case .note(let note) = $0 { note.hasPrefix(mark) } else { false } }
    }
}

extension PromptMatch.Prompt {
    /// 字里写着要画拼图、分镜、三视图：它要的是整张，不是里面的一格。「不要分镜」「no collage」这样说的不算
    static func wantsSheet(_ text: String) -> Bool {
        let counted = /(?:multi|two|three|four|five|six|eight|nine|twelve|\d+)[- ]?panels?\b/
        let grid = /\d ?[x×] ?\d (?:grid|layout|matrix|collage)|grid of (?:\d|two|three|four|six|nine)/
        let named = /storyboard|contact sheet|photo collage|collage of|comic (?:page|strip)|turnaround|character sheet/
        // 拼图块、拼图碎片是玩具；四分之三视图是一个角度
        let chinese = /[二两三四五六八九十多\d] ?宫格|[四多]格漫画|分镜|故事板|拼图(?![块片碎])|三视图/
        let refused = /\b(?:no|not|without|avoid|never|don't)\b|不要|不用|避免|禁止/
        return text.lowercased().replacing("四分之三视图", with: "").split(whereSeparator: { ",.;:!?()，。；：、！？（）\n".contains($0) }).contains { clause in
            [clause.contains(counted), clause.contains(grid), clause.contains(named), clause.contains(chinese)].contains(true) && !clause.contains(refused)
        }
    }
}
