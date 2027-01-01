import Foundation
import Shared

/// 助手回的一段话是答用户的，还是要 himind 替它做事的单子（规格「说一句以后」）：单子是一个 JSON，写着做哪几样，或者写一份报告。
/// 只认字，不管怎么做（AssistantHands）。
enum AssistantOrder: Equatable {
    case answer(String)
    case order([Step])
    /// 写一份报告：题目，照哪几条写。写了它，单子里别的就不做了
    case report(String, use: [String])
    /// 改写好的一份里的一段。同样，单子里别的就不做了
    case revise(Revision)
    /// 把收藏的分类整理一遍。同样，单子里别的就不做了
    case sort(Sorting)
    /// 把几条收藏整理进知识库。同样，单子里别的就不做了
    case keep(Keeping)
    /// 看得出是单子，可是读不出来：为什么
    case broken(String)

    struct Revision: Equatable, Sendable {
        let report: Int64
        /// 那一段开头的几个字，照抄的；他自己选中了字的不写
        var part: String?
        /// 他要怎么改
        let ask: String
        /// 不要那一段了：himind 自己拿掉，不用再问
        var drop = false
        /// 写它时没用过、这回要照着写的
        var use: [String] = []
    }

    enum Step: Equatable, Sendable {
        case search(String, source: String?, from: String?, to: String?)
        /// 上网搜
        case web(String)
        case read(String, from: Int)
        case tree
        case list(Filter)
        case categories
        case change(Change)
        case category(Shelf)
        case undo(Undo)
        case claims(Claims)
        case page(Page)
        case prompts(Prompts)
        /// 问一类、一样怎么写；替他点一样；带他去哪一页、打开哪一样（Deeds）
        case how(String)
        case act(JSONValue)
        /// 替他点过的一样退回去
        case back(Int64)
        case go(String, AssistantAPI.Going.How)
    }

    /// 一回最多几样
    static let most = 6
    /// 改东西的那几样，一回最多几样
    static let edits = ["change", "category", "undo", "redo", "claim", "topic", "prompt", "act"], mostEdits = 30
    /// 一份报告最多照几条写
    static let mostUsed = 20

    /// 规矩里教它怎么写的那一段
    static let guide = """
        要 himind 替你找、替你打开原文，就只回一个 JSON，前后什么都不写；做完把结果给你，你再接着：
        {"do":[{"search":"旧自行车改成电动 花了多少"},{"read":"x/123"}]}
        - search：在收藏、知识库、提示词里一起找，写一句话或几个词。可以加 "source" 只找一个平台（\(Source.all.map(\.folder).joined(separator: "、"))）、\
        "from" "to" 只找哪几天存的（写成 2026-11-03）。
        - read：读全文，写编号。末尾写着还有多少字的，加 "from" 写从第几个字接着读。
        - {"tree":true}：看知识库里有哪些主题。
        - {"web":"电动自行车 新国标 2026"}：上网搜，搜到的每一页有个编号（w12），要看全文就 read 那个编号；他写了网址的，read 那个网址。\
        搜的词只写要查的那件事，别把他收藏里的人名、私事写进去。
        一回最多 \(most) 样，用得着的一起要，少跑几趟。

        他要写成报告的，回：{"do":[{"report":"阳台种番茄怎么种","use":["x/123","n0000000045"]}]}
        - 题目写他问的是哪件事，不超过 20 个字。use 写照哪几条写：编号，要紧的在前，最多 \(mostUsed) 条，说法相反的都放进来，不相干的不放。\
        报告照他的收藏写；他说了要上网查的，网页的编号（w12）也写进来。
        - 原文由 himind 交给写的人，你只管挑，不用一条条先读。写好了 himind 会告诉他，这一回别的都不用写。

        他要改一份写好的报告里的一段（「这里再细一点」「这句不对」「换成表格」「这段不要了」），回：
        {"do":[{"revise":"r12","ask":"第二步写清每次浇多少水"}]}
        - revise 写报告的编号。ask 把他要怎么改说全：哪句不对、该是什么样、想看到什么。一回改一段，改好了 himind 会告诉他。
        - 他不要那一段了，写 "drop":true，不用写 ask：{"do":[{"revise":"r12","drop":true}]}
        - 他选中了字，改的就是选中的那一段。没选的加上 "part"，照抄那一段开头的十来个字，说的是一整节就写那一节的小标题；没看过那份报告的，先 read 它。
        - 写那份报告时用过的原文 himind 会带上。还要照别的几条写，加 "use" 写编号。
        - 整份都要重来的，用 report 另写一份。
        """

    init(_ reply: String) {
        let text = reply.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let start = Self.start(of: text) else {
            self = .answer(text)
            return
        }
        guard let value = Self.object(in: text[start...]) else {
            self = .broken("不是完整的 JSON")
            return
        }
        let list = value["do"].array ?? (value["do"] == .null ? [value] : [value["do"]])
        do throws(Unfit) {
            let edits = list.filter { one in Self.edits.contains { one[$0] != .null } }.count
            guard !list.isEmpty, list.count - edits <= Self.most, edits <= Self.mostEdits else {
                throw Unfit(why: "do 里要写 1～\(Self.most) 样，改东西的最多 \(Self.mostEdits) 样")
            }
            // 写报告、整理做完就答完了，轮不到后面的：别把要改的悄悄丢了
            if edits > 0, list.contains(where: { one in ["report", "revise", "tidy", "keep"].contains { one[$0] != .null } }) {
                throw Unfit(why: "要改的先单独写一回，做完了再写报告、再整理、再存到知识库")
            }
            if let one = list.first(where: { $0["report"] != .null }) {
                self = try Self.report(one)
                return
            }
            if let one = list.first(where: { $0["revise"] != .null }) {
                self = .revise(try Self.revision(one))
                return
            }
            if let one = list.first(where: { $0["tidy"] != .null }) {
                self = .sort(try Self.sorting(one))
                return
            }
            if let one = list.first(where: { $0["keep"] != .null }) {
                self = .keep(try Self.keeping(one))
                return
            }
            var steps: [Step] = []
            for one in list { steps.append(try Self.step(one)) }
            self = .order(steps)
        } catch {
            self = .broken(error.why)
        }
    }

    /// 边写边给用户看的：单子不给看，前面说的那句给。末尾刚写出「{"d」、还看不出是不是单子的，也先不给看
    static func shown(_ draft: String) -> String {
        let text = draft.trimmingCharacters(in: .whitespacesAndNewlines), said = start(of: text).map { text[..<$0] } ?? text[...]
        return said.replacing(/(?:```[a-z]*\s*)?(?:\{\s*(?:"[a-z]{0,10}"?\s*)?)?$/, with: "").trimmingCharacters(in: .whitespacesAndNewlines)
    }

    struct Unfit: Error { let why: String }

    /// 单子从哪儿起：写着 {"do" 的，或者一上来就是 {"search" 这几样的。提示词里也有 JSON（{"prompt" 开头的尤其多），别的都算是答用户的话
    private static func start(of text: String) -> String.Index? {
        if let found = text.firstRange(of: /\{\s*"do"\s*:/) { return found.lowerBound }
        let first = /(?:```[a-z]*\s*)?(?=\{\s*"(?:search|web|read|tree|report|revise|list|categories|change|category|undo|redo|tidy|keep|claim|go)"\s*:)/
        if let found = text.prefixMatch(of: first) { return found.range.upperBound }
        // 提示词也有 {"act":"Linux Terminal" 这样开头的：写着登记过的名字才是单子
        let deed = text.prefixMatch(of: /(?:```[a-z]*\s*)?\{\s*"(?:act|how)"\s*:\s*"(?<name>[^"]+)"/)
        return deed.map { Deeds.knows(String($0.output.name)) } == true ? text.firstIndex(of: "{") : nil
    }

    /// 从这里起的那个对象：后面又带了话的，从最后一个括号往前试
    private static func object(in text: Substring) -> JSONValue? {
        var end = text.endIndex
        for _ in 0..<20 {
            guard let close = text[..<end].lastIndex(of: "}") else { return nil }
            if let value = try? JSONValue.parse(Data(text[...close].utf8)) { return value }
            end = close
        }
        return nil
    }

    private static func report(_ one: JSONValue) throws(Unfit) -> AssistantOrder {
        let title = one["report"].string?.split(whereSeparator: \.isNewline).joined(separator: " ").trimmingCharacters(in: .whitespaces) ?? "", use = used(one)
        guard !title.isEmpty else { throw Unfit(why: "report 要写报告的题目") }
        guard !use.isEmpty else { throw Unfit(why: "use 要写照哪几条写：一串编号") }
        return .report(String(title.prefix(60)), use: Array(use.prefix(mostUsed)))
    }

    private static func revision(_ one: JSONValue) throws(Unfit) -> Revision {
        let id = one["revise"].string.flatMap { $0.wholeMatch(of: /\s*r([0-9]+)\s*/) }.flatMap { Int64($0.output.1) }
        guard let id else { throw Unfit(why: "revise 要写报告的编号，像 r12") }
        let ask = one["ask"].string?.trimmingCharacters(in: .whitespacesAndNewlines) ?? "", drop = one["drop"] == .bool(true)
        guard drop || !ask.isEmpty else { throw Unfit(why: "ask 要写他要怎么改") }
        let part = one["part"].string?.trimmingCharacters(in: .whitespacesAndNewlines)
        return .init(report: id, part: part?.isEmpty == false ? part : nil, ask: ask, drop: drop, use: Array(used(one).prefix(mostUsed)))
    }

    private static func used(_ one: JSONValue) -> [String] {
        var had: Set<String> = []
        return (one["use"].array ?? []).compactMap { $0.string?.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty && had.insert($0).inserted }
    }

    private static func step(_ one: JSONValue) throws(Unfit) -> Step {
        // 替他点的格子里也有 category、read 这些：先认它
        if one["act"] != .null {
            guard AssistantOrder.text(one["act"]) != nil else { throw Unfit(why: "act 要写做哪一样") }
            return .act(one)
        }
        if let id = AssistantOrder.text(one["undo"])?.wholeMatch(of: /d([0-9]+)/).flatMap({ Int64($0.output.1) }) { return .back(id) }
        // 改收藏也写 read（标成读过没有）：先认是不是要改东西
        if let step = try editing(one) { return step }
        func text(_ name: String) -> String? {
            let text = one[name].string?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            return text.isEmpty ? nil : text
        }
        if one["search"] != .null {
            guard let words = text("search") else { throw Unfit(why: "search 要写找什么") }
            return .search(words, source: text("source"), from: text("from"), to: text("to"))
        }
        if one["web"] != .null {
            guard let words = text("web") else { throw Unfit(why: "web 要写上网搜什么") }
            return .web(words)
        }
        if one["read"] != .null {
            guard let id = text("read") else { throw Unfit(why: "read 要写一个编号") }
            return .read(id, from: max(Int(one["from"].int ?? 0), 0))
        }
        if one["how"] != .null {
            guard let name = text("how") else { throw Unfit(why: "how 要写问哪一类") }
            return .how(name)
        }
        if one["go"] != .null {
            guard let place = text("go") else { throw Unfit(why: "go 要写编号，或者哪一页") }
            let how: AssistantAPI.Going.How = switch text("in")?.lowercased() {
            case "浏览器", "browser": .browser
            case "访达", "finder": .finder
            default: .here
            }
            return .go(place, how)
        }
        guard one["tree"] == .bool(true) else {
            throw Unfit(why: "每一样只能是 search、web、read、tree、list、categories、change、category、claim、topic、prompt、keep、undo、how、act、go")
        }
        return .tree
    }
}
