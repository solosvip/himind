import Foundation

/// 他回了一句，它怎么接（知识库第 42 张）：要去查了才答得了、说的是别的事、接着聊、交来一页
enum KeepReply: Equatable, Sendable {
    case look
    case other
    /// replies 是他可能会回的几句，点一下就算回了
    case said(String, replies: [String])
    case page(KeepPage)

    private static let lookWord = "去查", otherWord = "别的"
    /// 最多摆几句，一句最多几个字
    private static let most = 6, longest = 60

    init(_ text: String) {
        let text = Self.opened(text), first = text.prefix { $0 != "\n" }.trimmingCharacters(in: CharacterSet(charactersIn: "「」。. "))
        // 交一页时后面又带了几句回话的，不算在页里
        let (said, replies) = Self.split(text), page = text.hasPrefix("#") ? KeepPage(reading: said) : .init()
        self = first == Self.lookWord ? .look : first == Self.otherWord ? .other : page.isEmpty ? .said(said, replies: replies) : .page(page)
    }

    /// 写着旧页上的小标题、却没写题目：看不出改的是哪一页
    static func isUntitled(_ text: String, _ olds: [KeepOld]) -> Bool {
        let text = opened(text), names = Set(olds.flatMap { $0.sections.map(\.name) + $0.handy.map(\.handy.title) }.map(KeepOld.bare))
        return !text.hasPrefix("# ") && text.matches(of: /(?m)^##+[ ]+(.+)$/).contains { names.contains(KeepOld.bare(String($0.output.1))) }
    }

    /// 正写着的时候给他看什么：交的是一页，只说在写哪一页；末尾那几句可能回的话先不露
    enum Live: Equatable { case nothing, page(String), said(String) }

    static func live(_ text: String) -> Live {
        let text = opened(text)
        if text.hasPrefix("#") {
            let title = text.contains("\n") ? KeepPage(reading: String(text.prefix { $0 != "\n" })).title : ""
            return .page(title)
        }
        guard !text.isEmpty, ![lookWord, otherWord].contains(where: { $0.hasPrefix(text) || text.hasPrefix($0 + "\n") }) else { return .nothing }
        return .said(split(text).said)
    }

    /// 整页包在代码框里、前面带了一句话的，从那一页开头算起
    private static func opened(_ text: String) -> String {
        let text = text.trimmingCharacters(in: .whitespacesAndNewlines)
        if let found = text.firstMatch(of: /(?:^|\n)(?:```(?:markdown|md)?\s*\n)?(?=# [^\n]+\n[\s\S]*\n## )/) { return String(text[found.range.upperBound...]) }
        return text
    }

    /// 末尾连着的几行「> 」是他可能会回的话；正文里引的不算
    private static func split(_ text: String) -> (said: String, replies: [String]) {
        var lines = text.components(separatedBy: "\n"), replies: [String] = []
        while let last = lines.last?.trimmingCharacters(in: .whitespaces), last.isEmpty || last.hasPrefix(">") {
            lines.removeLast()
            var one = last.trimmingCharacters(in: CharacterSet(charactersIn: "> -")).replacing("**", with: "")
            // 整句包着一对引号的才去掉：「十几家」那句去掉
            if one.wholeMatch(of: /「[^「」]*」/) != nil { one = String(one.dropFirst().dropLast()) }
            if !one.isEmpty { replies.insert(one.count > longest ? one.prefix(longest - 1) + "…" : one, at: 0) }  // 省略号例外：太长的截短
        }
        return (lines.joined(separator: "\n").trimmingCharacters(in: .whitespacesAndNewlines), Array(replies.prefix(most)))
    }
}
