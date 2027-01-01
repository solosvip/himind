import Foundation

/// 补进旧页时，页上「有争议」里已经写着的一件事（知识库第 42 张）：新来的一边并进原来那处，不另写一份一样的
struct KeepClash: Equatable, Sendable {
    /// 在库里是哪一句
    let claim: String
    let about: String
    /// 两边各引着哪条收藏的哪一句
    let quotes: [Said]

    struct Said: Equatable, Sendable { let key: String, text: String }

    /// 叫同一个名字的就是它
    func isNamed(_ about: String) -> Bool { Self.bare(self.about) == Self.bare(about) }

    /// 这一边页上已经有了：引的是同一条收藏里的同一句
    func has(_ side: KeepDraft.Row) -> Bool {
        side.cites.contains { cite in
            guard let text = cite.kept?.text, text.count >= 6 else { return false }
            return quotes.contains { $0.key == cite.key && ($0.text.contains(text) || text.contains($0.text)) }
        }
    }

    private static func bare(_ text: String) -> String { text.filter { $0.isLetter || $0.isNumber }.lowercased() }

    /// 一边写成一行：「- **主张**｜谁：怎么说」
    static func line(_ side: KeepDraft.Row, _ mark: String) -> String {
        "- \(side.label.isEmpty ? "" : "**\(side.label)**｜")\(side.who.isEmpty ? "" : "\(side.who)：")\(side.text)\(mark)"
    }

    /// 新来的几边接在原来几边的后面；那一段改得认不出了的是 nil
    static func joined(_ body: String, _ lines: [String]) -> String? {
        var rows = body.components(separatedBy: "\n")
        guard let last = rows.lastIndex(where: { $0.hasPrefix("- ") }) else { return nil }
        rows.insert(contentsOf: lines, at: last + 1)
        return rows.joined(separator: "\n")
    }
}

extension KeepWriting.Old {
    /// 页上写着的一处争议给 AI 看：两边各说什么，不带记号
    static func plain(_ text: String) -> String {
        text.replacing(/\[\^[a-z0-9]+\]/, with: "").replacing("**", with: "").split(separator: "\n").joined(separator: "\n")
    }
}

extension KeepDraft {
    /// 页上已经有的争议：名字一样的、引着同一句的，并进去，只留页上没有的那几边；一边新的都没有就不写
    func merged(into old: [KeepClash]) -> KeepDraft {
        guard !old.isEmpty else { return self }
        var draft = self
        draft.clashes = clashes.compactMap { one in
            guard let was = old.first(where: { $0.claim == one.joins }) ?? old.first(where: { one.sides.contains(where: $0.has) }) else { return one }
            var one = one
            one.joins = was.claim
            one.sides.removeAll(where: was.has)
            return one.sides.isEmpty ? nil : one
        }
        return draft
    }
}
