import Foundation

/// 一个条目能直接拿去用的那一份，照方向的用法给：复制的给提示词和它多长、第几秒换镜头，打开的给网址，读的给第一句原话。
extension KnowledgeStore {
    /// whole：条目页给全文，列表里只给开头一截
    static func take(_ use: Knowledge.Direction.Use, _ fields: [Knowledge.Field], _ body: String, whole: Bool) -> Knowledge.Take? {
        switch use {
        case .copy:
            guard let text = firstBlock(body) else { return nil }
            let long = !whole && text.count > Knowledge.Take.brief, beat = beat(text)
            return .init(text: long ? String(text.prefix(Knowledge.Take.brief)) : text, more: long ? true : nil, seconds: beat.seconds, cuts: beat.cuts)
        case .open:
            return (fields.map(\.text) + [body]).lazy.compactMap { $0.firstMatch(of: /https?:\/\/[^\s<>"）】」』\)\]]+/).map { String($0.output) } }.first
                .map { .init(url: $0) }
        case .read:
            return body.split(separator: "\n").lazy.filter { $0.hasPrefix(">") }
                .map { $0.drop { $0 == ">" || $0 == " " }.trimmingCharacters(in: .whitespaces) }.first { !$0.isEmpty }.map { .init(text: $0) }
        case .look, .pick: return nil
        }
    }

    /// 正文里第一个代码块里头的字
    static func firstBlock(_ body: String) -> String? {
        var fence: String?, lines: [String] = []
        for line in body.components(separatedBy: "\n") {
            let bare = line.trimmingCharacters(in: .whitespaces), ticks = String(bare.prefix { $0 == "`" })
            if let open = fence {
                if ticks.count >= open.count, bare.count == ticks.count { return lines.joined(separator: "\n") }
                lines.append(line)
            } else if ticks.count >= 3 { fence = ticks }
        }
        return fence == nil ? nil : lines.joined(separator: "\n")
    }

    /// 视频提示词里写的「几到几秒」：一段接一段、从 0 开始的才算，差不到 0.11 秒算接上了。三段以上才说第几秒换镜头；
    /// 一段都接不上的，写着「30 秒」这样两位数的，就是整条多长
    static func beat(_ text: String) -> (seconds: Double?, cuts: [Double]?) {
        var ends: [Double] = []
        let spans = /(\d+(?:\.\d+)?)\s*(?:seconds?|secs?|s|秒)?\s*(?:-|–|—|到|至|to)\s*(\d+(?:\.\d+)?)\s*(?:seconds?|secs?|s|秒)(?![A-Za-z])/.ignoresCase()
        for match in text.matches(of: spans) {
            guard let start = Double(match.output.1), let end = Double(match.output.2), end > start, abs(start - (ends.last ?? 0)) < 0.11 else { continue }
            ends.append(end)
        }
        if let last = ends.last { return (last, ends.count >= 3 ? Array(ends.dropLast()) : nil) }
        let whole = text.firstMatch(of: /(?:^|[^\d.])(\d\d)\s*-?\s*(?:seconds?|secs?|s|秒)(?![A-Za-z])/.ignoresCase())
        return (whole.flatMap { Double($0.output.1) }, nil)
    }
}
