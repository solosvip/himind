import Foundation

// 助手的单子里改知识库、改提示词的几样（助手第 08 张）。只认字，不管怎么改（Library+KnowledgeOrders、Library+PromptOrders）。
extension AssistantOrder {
    /// 凭哪条收藏的哪句原话
    struct Quoted: Equatable, Sendable {
        let from: String, said: String
    }

    /// 改知识库里的几句说法
    struct Claims: Equatable, Sendable {
        var ids: [String]
        /// 在哪一页上改；不写是他开着的那一页，再不然是它在的头一页
        var on: String?
        var text: String?, quote: Quoted?
        var mark: String?
        /// 挪到哪一页
        var to: String?
        var remove = false
        var why: String?
    }

    /// 改知识库的一页
    struct Page: Equatable, Sendable {
        enum Work: Equatable, Sendable {
            case make(under: String)
            case rename(String)
            /// 名字下面那句简介，空的是不要了
            case line(String)
            case move(String)
            case merge(String)
            case star(Bool)
            case remove
            /// 「结论」这样整段的，换几个字
            case word(section: String?, was: String, text: String)
        }
        /// 编号或者名字
        var name: String
        var work: [Work]
        var quote: Quoted?
        var why: String?
    }

    /// 改几条提示词
    struct Prompts: Equatable, Sendable {
        /// 编号（p12），或者题目里的几个字
        var names: [String]
        var title: String?
        /// 挪到哪一类，写成「图片 › 风景」
        var shelf: String?
        var star: Bool?, trash: Bool?
        var why: String?
    }

    /// 规矩里教它改知识库、改提示词的那一段
    static let knowledgeGuide = """
        他叫你改知识库的（「这里写的不对」「写短点」「这句挪到那一页」「这两页说的是一回事」）：先看清那一句和它凭的原文（资料里已经有的不用再 read），看清了直接改，\
        不问他「要不要改」：每一处他点一下就撤得回去。回：
        {"do":[{"claim":"s0000000012","text":"改好以后的一句","quote":{"from":"x/123","said":"照抄原文里的一句"},"why":"原文说的是第二遍"}]}
        - claim 写哪一句：知识库的一页里，每句前面写着它的编号，s 开头。怎么改，用得着的写：
          text 改好以后的字，一回一句：只改错的地方，别的照原样；写着「页上写作」的，照那个短的写法写。
          mark 改标记：已证实、单一来源、有争议、有误、观点。to 挪到知识库的哪一页。"remove":true 从这一页拿掉。后面这三样 claim 可以写一串编号。
        - 改了 text 就要写 quote，凭哪条收藏的哪句原话：from 是收藏的编号，said 一字不差地抄。himind 回原文里核对，对不上的不改。\
        他自己说了该是什么、你照他说的写的，才可以不写 quote。
        - 「结论」「常见误解」和用户自己写的一段是整段的，没有编号，不用 claim，换几个字写：{"topic":"n0000000012","section":"结论","was":"照抄要换掉的几个字","text":"换成的字"}，也要写 quote。
        - 改一页：{"topic":"n0000000012","rename":"手冲咖啡"}，topic 写编号或者名字。除了 rename，还有 line 改名字下面那句简介，under 挪到树上哪儿（写全，像「做饭 › 煮面」），\
        merge 并进哪一页，star 写 true 或 false，"remove":true 整页删掉。新开一页写 {"topic":"名字","new":true,"under":"做饭 › 煮面"}。
        - 和原文对不上的，照原文改；他说了该是什么的，照他说的改。只有那一句和原文一样、他又没说该是什么，才不动，告诉他原文是怎么写的、问他要改成什么。
        - 他点着一句说的，只改那一句。别处也写着一样的错，还有写着「用户改过」「用户自己写的」的，他没点名就不动，答他的时候提一句在哪儿。
        - 往一页里添新的东西，把那条收藏补进去（下面的 keep）；分支怎么摆，你改不了。

        他叫你改提示词的，回：{"do":[{"prompt":["p12"],"title":"夜里的街角","category":"图片 › 风景"}]}
        - prompt 写哪几条：列出来过的写编号，没列出来的写题目里的几个字，编号不能猜。title 改题目，一回一条；category 挪到哪一类，前面写图片、视频、前端、文字里的一样，后面写里面的小类；star、trash 写 true 或 false。

        收藏的原文、提示词的原文你改不了，他要改就直说。
        """

    // MARK: - 认

    static func claims(_ one: JSONValue) throws(Unfit) -> Claims {
        var claims = Claims(ids: names(one["claim"]), on: text(one["on"]), text: text(one["text"]).map(plain), quote: try quoted(one["quote"]),
                            mark: text(one["mark"]), to: text(one["to"]), remove: one["remove"] == .bool(true), why: text(one["why"]))
        guard !claims.ids.isEmpty, claims.ids.allSatisfy({ KnowledgeID.isValid($0, .claim) }) else {
            throw Unfit(why: "claim 要写那一句的编号，像 s0000000012。先 read 那一页，每句前面写着")
        }
        guard claims.ids.count <= mostNamed else { throw Unfit(why: "一回最多点名 \(mostNamed) 句") }
        guard claims.text == nil || claims.ids.count == 1 else { throw Unfit(why: "text 一回只能改一句") }
        guard claims.text != nil || claims.mark != nil || claims.to != nil || claims.remove else {
            throw Unfit(why: "没写怎么改这一句：text、mark、to、remove 写一样")
        }
        if claims.text == nil { claims.quote = nil }
        return claims
    }

    static func page(_ one: JSONValue) throws(Unfit) -> Page {
        guard let name = text(one["topic"]) else { throw Unfit(why: "topic 要写知识库的哪一页：编号或者名字") }
        var page = Page(name: name, work: [], quote: try quoted(one["quote"]), why: text(one["why"]))
        if one["new"] == .bool(true) {
            guard let under = text(one["under"]) else { throw Unfit(why: "新开一页要写 under：放在树上哪儿") }
            page.work = [.make(under: under)]
            return page
        }
        if let was = text(one["was"]) {
            // 换成空的就是不要那几个字
            guard let new = one["text"].string else { throw Unfit(why: "was 写了要换掉的几个字，text 要写换成什么") }
            page.work.append(.word(section: text(one["section"]), was: plain(was), text: plain(new.trimmingCharacters(in: .whitespacesAndNewlines))))
        }
        if let line = one["line"].string { page.work.append(.line(line.trimmingCharacters(in: .whitespacesAndNewlines))) }
        if let star = bool(one["star"]) { page.work.append(.star(star)) }
        if let under = text(one["under"]) { page.work.append(.move(under)) }
        if let new = text(one["rename"]) { page.work.append(.rename(new)) }
        if let other = text(one["merge"]) { page.work.append(.merge(other)) }
        if one["remove"] == .bool(true) { page.work.append(.remove) }
        guard !page.work.isEmpty else { throw Unfit(why: "没写怎么改这一页：rename、line、under、merge、star、remove，或者 was 和 text，写一样") }
        return page
    }

    static func prompts(_ one: JSONValue) throws(Unfit) -> Prompts {
        let names = names(one["prompt"])
        guard !names.isEmpty else { throw Unfit(why: "prompt 要写哪几条提示词：编号，或者题目") }
        guard names.count <= mostNamed else { throw Unfit(why: "一回最多点名 \(mostNamed) 条") }
        let prompts = Prompts(names: names, title: text(one["title"]), shelf: text(one["category"]), star: bool(one["star"]), trash: bool(one["trash"]),
                              why: text(one["why"]))
        guard prompts.title == nil || names.count == 1 else { throw Unfit(why: "title 一回只能改一条") }
        guard prompts.title != nil || prompts.shelf != nil || prompts.star != nil || prompts.trash != nil else {
            throw Unfit(why: "没写怎么改这几条提示词：title、category、star、trash 写一样")
        }
        return prompts
    }

    /// {"from":"x/123","said":"原话"}；照答话里的写法 [[x/123|原话]] 也认
    private static func quoted(_ value: JSONValue) throws(Unfit) -> Quoted? {
        guard value != .null else { return nil }
        if let cite = value.string.flatMap({ AssistantCites.all(in: $0).first }), let said = cite.quote { return .init(from: cite.key, said: said) }
        guard let from = text(value["from"]), let said = text(value["said"]) else {
            throw Unfit(why: "quote 要写成 {\"from\":\"x/123\",\"said\":\"照抄的一句原话\"}")
        }
        return .init(from: from, said: said)
    }

    /// 要写进页里的字：给它看的记号、几处出处不跟着进去
    private static func plain(_ text: String) -> String {
        AssistantCites.bare(text).replacing(/〔[^〔〕]*说法 [0-9]+〕/, with: "").trimmingCharacters(in: .whitespacesAndNewlines)
    }
}
