import Foundation

// 往知识库的一页里补一句（知识库第 37 张）：答案是对方从收藏原文里翻出来的，交回来，下回不用再翻。
// 这里只看填得对不对，原话、数、人由 Library+AddLine 核对。只添不改，不能划掉、不能换掉页上的。
extension SaverTools {
    static let longestLine = 200

    func line(_ asked: JSONValue) async throws -> String {
        let named = Self.word(asked, "page"), text = Self.word(asked, "text"), quote = Self.word(asked, "quote"), by = Self.word(asked, "by")
        guard !named.isEmpty else { throw Rejection.badRequest("page 要写是哪一页：名字，或者 n 开头的编号") }
        guard (1...Self.longestLine).contains(text.count), !text.contains(where: \.isNewline) else {
            throw Rejection.badRequest("text 要写一句话，最多 \(Self.longestLine) 个字，不换行")
        }
        guard !quote.isEmpty else { throw Rejection.badRequest("quote 要写这条收藏里的原话") }
        guard (1...40).contains(by.count), !by.contains(where: \.isNewline) else { throw Rejection.badRequest("by 要写你是哪个工具，比如 Claude Code、Codex") }
        let pages = try await library.readerPages(named: named)
        guard pages.count < 2 else {
            let each = pages.map { "\($0.path.joined(separator: " › ")) 下的 \($0.id)" }.joined(separator: "，")
            throw Rejection.badRequest("叫「\(named)」的有 \(pages.count) 页，page 写编号：\(each)")
        }
        guard let page = pages.first?.id ?? (KnowledgeID.isValid(named, .node) ? named : nil) else {
            throw Rejection(status: 404, message: "知识库里没有叫「\(named)」的一页。这一句可以不补")
        }
        let done = try await library.add(.init(
            page: page, section: Self.word(asked, "section"), item: Self.word(asked, "item"), text: KnowledgeWording.ended(text),
            quote: quote, who: Self.word(asked, "who"), opinion: asked["opinion"] == .bool(true), by: by
        ))
        return "已补进「\(done.page)」的「\(done.section)」：\(KnowledgeWording.ended(text))\n用户在 himind 的「最近更新」里看得到，也能撤回"
    }
}

extension SaverTools.Tool {
    static let line = ToolCard(name: SaverTools.Tool.addToPage.rawValue, title: "补进一页", about: """
        往知识库的一页里补一句话。只在答案是你从某条收藏的原文里翻出来的、那一页上还没有时用；没有收藏原文撑着的不收。
        只能添，不能改、不能划掉页上已有的。himind 会核对原话在不在、数对不对，对不上的不收。
        """, fields: [
            "page": ToolCard.text("哪一页：名字，或者 n 开头的编号"),
            "item": ToolCard.text("出自哪条收藏：「x/123」这样的编号"),
            "text": ToolCard.text("一句话，最多 \(SaverTools.longestLine) 个字。单拿出来也看得懂：写全在说谁、什么条件下；只写原文说了的，不加自己的推断"),
            "quote": ToolCard.text("这条收藏里撑着它的那句原话，一个字不差地抄"),
            "by": ToolCard.text("你是哪个工具，比如 Claude Code、Codex。用户看得到是谁补的"),
            "section": ToolCard.text("放在那一页的哪一节，照页上的写。拿不准就不写"),
            "who": ToolCard.text("这句话是作者转述别人的，写那个人的名字，原文没写是谁就写「没写是谁」；作者自己说的不写"),
            "opinion": ToolCard.yes("是谁的看法、评价、推荐，不是事实的，写 true"),
        ], required: ["page", "item", "text", "quote", "by"])
}
