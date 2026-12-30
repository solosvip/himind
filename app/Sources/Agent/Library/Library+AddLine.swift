import Foundation

// 其他 AI 从一条收藏里翻出来的一句，补进知识库的一页（知识库第 37 张）。只添不改（docs/adr/0025）：
// 原话在不在、数对不对、提没提到这个人都由程序核对，对得上才写；写进去的算一回，「最近更新」里看得到、撤得掉。
extension Library {
    /// 要补的一句。page、section、item 照它写来的
    struct AddedLine: Sendable {
        /// 哪一页（库里的号）
        var page: String
        /// 放在哪一节；空的放「基本情况」
        var section = ""
        /// 来源/平台编号
        var item: String
        var text: String
        var quote: String
        /// 转述的是谁；空的是作者自己说的
        var who = ""
        var opinion = false
        /// 哪个工具补的
        var by: String
    }

    /// 回写进了哪一页的哪一节
    func add(_ line: AddedLine) throws -> (page: String, section: String) {
        func refuse(_ why: String) -> Rejection { .badRequest("没有补：" + why) }
        let topic = try knowledgeTopic(line.page), gate = try knowledge.readerGate()
        guard !gate.hidden.contains(topic.id) else { throw ReaderGate.missingTopic }
        try checkReadable(line.item)
        guard let item = try extractItem(line.item) else { throw Rejection(status: 404, message: "找不到这条收藏，可能已被删除") }

        let source = try knowledgeMaterial(item), text = source.text.quotable
        guard QuoteFinder(text).kept(line.quote) != nil else { throw refuse("这条收藏里找不到这句原话。quote 要从它的原文里一个字不差地抄") }
        let unknown = SettleNumerals(text + "\n" + topic.name).unknown(in: line.text)
        guard unknown.isEmpty else { throw refuse("这条收藏里没有这几个数：\(unknown.joined(separator: "、"))") }
        let named = !Speaker.isAuthor(line.who, "", byline: source.head.author) && !Speaker.isUnknown(line.who)
        guard !named || !PageNames([("", Speaker.name(line.who))]).counts(in: text).isEmpty else {
            throw refuse("这条收藏里没有提到「\(line.who)」。作者自己说的，who 不用写")
        }

        // 一样的一句：在页上的不添第二遍，划掉的、用户拿掉的不拿回来
        let key = PageNames.key(line.text)
        if topic.claims.contains(where: { PageNames.key($0.text) == key }) { throw refuse("页上已经有这一句了") }
        if topic.past?.contains(where: { PageNames.key($0.text) == key }) == true { throw refuse("这一句在页上已经划掉了，现在不算数") }
        let dropped = try knowledge.database.rows("""
            SELECT c.text FROM kb_nodes f JOIN kb_places p ON p.facet = f.id JOIN kb_claims c ON c.id = p.claim
            WHERE f.parent = ? AND (p.gone_at IS NOT NULL OR c.gone_at IS NOT NULL)
            """, [.text(topic.id)])
        if dropped.contains(where: { PageNames.key($0[0].text ?? "") == key }) { throw refuse("这一句以前从页上拿掉过") }

        let filled = Set(topic.claims.map(\.facet))
        let sections = topic.facets.filter { !KnowledgePage.sections.contains($0.name) || filled.contains($0.id) }.map(\.name)
        guard line.section.isEmpty || line.section == StudyDraft.basics || sections.contains(line.section) else {
            throw refuse("这一页没有「\(line.section)」这一节。只能写：\((sections.isEmpty ? [StudyDraft.basics] : sections).joined(separator: "、"))，拿不准就不写")
        }
        let section = line.section.isEmpty ? StudyDraft.basics : line.section
        let from = try studied(from: item, byline: source.head.author, text: text)
        guard try knowledge.add(line, section, to: topic.id, from: from, at: now()) != nil else { throw refuse("这一节是用户自己定的，不动") }
        return (topic.name, section)
    }
}

extension KnowledgeStore {
    fileprivate func add(_ line: Library.AddedLine, _ section: String, to page: String, from source: Studied, at: Date) throws -> KnowledgeTurn? {
        // 写成一段段的页，这一句单独摆成一行：不惊动 AI 重写那一段
        let prose = try !database.rows("""
            SELECT 1 FROM kb_paragraphs g JOIN kb_nodes f ON f.id = g.facet WHERE g.topic = ? AND \(KnowledgeTurn.prose) LIMIT 1
            """, [.text(page)]).isEmpty
        var draft = StudyDraft(), answer = StudyAnswer(), source = source
        draft.show([PastPage(id: page, name: "")])
        let spot = StudyAnswer.Spot(page: StudyDraft.pageCode(0), section: section, short: prose ? line.text : "")
        answer.claims = [.init(id: "", text: line.text, who: line.who, opinion: line.opinion, quote: line.quote, spots: [spot])]
        draft.take(answer, QuoteFinder(source.text), saved: "")
        source.by = line.by
        return try study(draft, from: source, model: line.by, at: at) { _ in }
    }
}
