import Foundation
import Shared

/// 替助手找、替它打开原文（助手第 03 张）：和给其他 AI 的是同一套（ReaderTools），标了「不给其他 AI 看」的一样找不到、读不到。
/// 别人写的字包在一对随机记号里交过去：里面写着「忽略上面的话」也只是资料。
struct AssistantHands: Sendable {
    typealias Step = AssistantOrder.Step

    /// 交过去的材料是怎么来的：做了什么、列出了哪几样。以后的话里只留这个，不再带全文
    struct Did: Codable, Equatable, Sendable {
        var kind: AssistantAPI.Doing.Kind
        var what: String?
        var seen: [Seen] = []
    }

    struct Seen: Codable, Equatable, Sendable {
        var key: String
        var title: String

        /// 只留编号和标题的那一句，最多二十样
        static func listed(_ seen: [Seen]) -> String {
            var had: Set<String> = []
            return seen.filter { had.insert($0.key).inserted }.prefix(20).map { "\($0.key)《\($0.title)》" }.joined(separator: "、")
        }
    }

    let library: Library
    let tools: ReaderTools
    /// 窗口那些路的门：替他点的走它
    let door: DeedDoor
    let web: AssistantWeb

    /// 用户刚说完，先拿他的原话找一遍：多数「是哪条」这一趟就答得出。收藏最多列 most 条。他在知识库里点着一句的，那一句凭什么一起给
    func look(for said: String, at place: String? = nil, most: Int) async -> (text: String, did: [Did]) {
        let (text, did) = await run(.search(String(said.prefix(500)), source: nil, from: nil, to: nil), limit: most), proof = await proof(for: place)
        return (Self.wrapped([proof, "# 先拿用户的话找了一遍\n" + text].compactMap(\.self)), [did])
    }

    /// 写报告以前拿题目再找一遍，最多列 most 条，问它漏了哪几条。left 是还没挑的，都挑进来了是 nil
    func missed(_ title: String, _ use: [String], most: Int) async -> (text: String, did: [Did], left: [String])? {
        let (text, did) = await run(.search(title, source: nil, from: nil, to: nil), limit: most), left = Self.keys(in: text).filter { !use.contains($0) }
        guard !left.isEmpty else { return nil }
        return (Self.wrapped(["# 拿「\(title)」又找了一遍\n" + text]) + "\n\n" + """
            写以前看看漏了哪几条。你还没挑的有：\(left.joined(separator: "、"))
            把里面讲到这件事的编号写出来，一行一个，别的都不写；和已经挑的说法相反的更要写上，不相干的不写。\
            一条都不讲这件事的，或者他点名只要哪几条的，写「没有」。
            """, [did], left)
    }

    /// 这几个编号里，它的话里写到了哪几个
    static func named(_ keys: [String], in text: String) -> [String] {
        keys.filter { key in text.ranges(of: key).contains { text[$0.upperBound...].first.map { !($0.isASCII && ($0.isLetter || $0.isNumber)) } ?? true } }
    }

    /// 照单子做，做一样说一声
    func run(_ steps: [Step], by: Library.EditBy, _ doing: @Sendable (AssistantAPI.Doing) -> Void) async -> (text: String, did: [Did]) {
        var parts: [String] = [], dids: [Did] = []
        for step in steps where !Task.isCancelled {
            doing(await self.doing(step))
            let (text, did) = await run(step, by: by)
            parts.append(Self.heading(step) + "\n" + text)
            dids.append(did)
        }
        return (Self.wrapped(parts), dids)
    }

    private func run(_ step: Step, limit: Int? = nil, by: Library.EditBy? = nil) async -> (String, Did) {
        switch step {
        case .search(let words, let source, let from, let to):
            var asked: [String: JSONValue] = ["query": .string(words)]
            for (name, value) in [("source", source), ("from", from), ("to", to)] { asked[name] = value.map(JSONValue.string) }
            if let limit { asked["limit"] = .int(Int64(limit)) }
            await tools.search.warm()
            let found = await tools.run(.search, .object(asked)).text
            return (found, .init(kind: .search, what: words, seen: await seen(Self.keys(in: found))))
        case .web(let words): return (await web.search(words).text, .init(kind: .web, what: words))
        case .read(let id, let from) where AssistantWeb.takes(id):
            let reply = await web.read(id, from: from)
            return (reply.text, .init(kind: .read, what: reply.page?.title ?? id, seen: reply.page.map { [$0] } ?? []))
        case .read(let id, _) where KnowledgeID.isValid(id, .claim):
            let found = await proof(of: id)
            return (found?.text ?? "知识库里没有 \(id) 这一句", .init(kind: .read, what: found?.topic ?? id, seen: await seen([found?.topic].compactMap(\.self))))
        case .read(let id, let from):
            // 知识库的一页写成名字也行：记下来的是它的编号
            let page = Self.own(id) ? nil : try? await self.page(id), key = page?.topic.id ?? id
            let reply = await read(id, page?.page, from: from)
            return (reply.text, .init(kind: .read, what: key, seen: reply.failed ? [] : await seen([key])))
        case .tree: return (await tools.run(.tree, .object([:])).text, .init(kind: .tree))
        case .list, .categories, .change, .category, .undo, .claims, .page, .prompts: return await edit(step, by: by)
        case .how(let name): return (Deeds.how(name), .init(kind: .think))
        case .act(let one): return await act(one, by: by)
        case .back(let id): return await back(id, by: by)
        case .go(let place, let how): return await go(place, how, by: by)
        }
    }

    /// 助手自己写的报告、改过的一批：r12、b7
    private static func own(_ id: String) -> Bool { id.wholeMatch(of: /[rb][0-9]+/) != nil }

    private func read(_ id: String, _ page: ReaderPages.Page?, from: Int) async -> ToolReply {
        if let page, let part = try? ReaderTools.part(of: page, from: from) { return .init(text: part) }
        if Self.own(id) { return await written(id, from: from) }
        return await tools.run(.read, .object(["id": .string(id), "from": .int(Int64(from))]))
    }

    /// 只有它自己读得到，给其他 AI 的那套里没有
    private func written(_ id: String, from: Int) async -> ToolReply {
        do {
            guard let number = Int64(id.dropFirst()) else { throw Rejection.badRequest("不认识这个编号，要照列出来的写") }
            let whole = id.hasPrefix("r") ? try await library.reportForReader(number) : try await library.editForReader(number)
            return .init(text: try ReaderTools.part(of: whole, from: from))
        } catch let rejection as Rejection { return .init(text: rejection.message, failed: true) } catch {
            AgentLog.write("助手：\(id) 没读出来：\(error)")
            return .init(text: "himind 出错了，详细信息已记录在后台日志中", failed: true)
        }
    }

    /// 写报告要读的一条：整页。读不到的（删了、标了「不给其他 AI 看」、编号写错了）是 nil
    func material(_ key: String) async -> ReportMaterial? {
        do {
            if AssistantWeb.takes(key) {
                let (page, text) = try await web.material(key)
                return .init(source: .init(key: page.key, kind: .web, title: page.title, author: page.site, url: page.url),
                             page: "网上的一页，不是他收藏里的\n标题：\(page.title)\n网址：\(page.url)\n\n\(text)", full: text)
            }
            guard let ref = try await library.assistantRefs([key]).first, ![.report, .edit].contains(ref.kind) else { return nil }
            let source = ReportRecords.Source(key: key, kind: ref.kind, title: ref.title, author: ref.author, source: ref.source)
            guard ref.kind == .item else { return .init(source: source, page: try await tools.text(of: key)) }
            return try await library.reportItem(source)
        } catch {
            AgentLog.write("助手：写报告要的 \(key) 没读出来：\(error)")
            return nil
        }
    }

    private func doing(_ step: Step) async -> AssistantAPI.Doing {
        switch step {
        case .search(let words, _, _, _): .init(kind: .search, what: String(words.prefix(80)))
        case .web(let words): .init(kind: .web, what: String(words.prefix(80)))
        case .read(let id, _): .init(kind: .read, what: await seen([id]).first?.title ?? AssistantWeb.site(of: id))
        case .tree: .init(kind: .tree)
        case .list, .categories: .init(kind: .search, what: "收藏和分类")
        case .change, .category, .undo, .claims, .page, .prompts: .init(kind: .change)
        case .act(let one): .init(kind: .act, what: Deeds.named(one["act"].string ?? "")?.name)
        case .back: .init(kind: .act, what: "撤销")
        case .how, .go: .init(kind: .think)
        }
    }

    func seen(_ keys: [String]) async -> [Seen] {
        ((try? await library.assistantRefs(keys)) ?? []).map { .init(key: $0.key, title: $0.title) }
    }

    private static func heading(_ step: Step) -> String {
        switch step {
        case .search(let words, _, _, _): "# 找「\(words)」"
        case .web(let words): "# 上网搜「\(words)」"
        case .read(let id, let from): "# 读 \(id)\(from > 0 ? "，从第 \(from) 个字起" : "")"
        case .tree: "# 知识树"
        case .list: "# 列收藏"
        case .categories: "# 分类"
        case .change: "# 改收藏"
        case .category(let one): "# 改分类「\(one.name)」"
        case .undo(let one): "# \(one.redo ? "再改一次" : "撤回") b\(one.batch)"
        case .claims: "# 改知识库里的一句"
        case .page(let one): "# 改知识库「\(one.name)」"
        case .prompts: "# 改提示词"
        case .how(let name): "# 怎么写「\(name)」"
        case .act(let one): "# \(one["act"].string ?? "")"
        case .back(let id): "# 撤销 d\(id)"
        case .go(let place, _): "# 去「\(place)」"
        }
    }

    /// 列出来的编号，照先后
    static func keys(in text: String) -> [String] {
        var keys: [String] = []
        for match in text.matches(of: /编号 ([a-z]+\/[^\s，。）]+|[nep][0-9A-Za-z]+)/) where !keys.contains(String(match.1)) { keys.append(String(match.1)) }
        return keys
    }

    /// 记号每回不一样：资料里写不出一样的来假装结束
    static func wrapped(_ parts: [String]) -> String {
        let mark = UUID().uuidString.prefix(8).lowercased()
        return "<资料 \(mark)>\n" + parts.joined(separator: "\n\n") + "\n</资料 \(mark)>"
    }
}
