import Foundation

/// 「查证」的一问：几句话，各写着撑着它的、反着说的、别处提到的。S1、C1、D1 是这一问里临时编的号：S 是一句话，C 是收藏里说到它的一处，
/// D 是别处提到的一段（不上网的才编：几句常提到同几段，只在末尾列一次）。
struct VerifyQuestion: Sendable {
    /// 一问最多几句：试的时候最多就是六句
    static let most = 6
    /// 上网的，「别处提到的」一段多长：不够的它自己打开那一页看
    static let longest = 200
    /// 不上网的给整段，几段一共最多多少字：截掉的它看不到，就等于没有
    static let room = 10_000

    /// 查的是哪一句：新放上去的第几句（SettlePlan.fresh），或者树上的老句子
    enum Key: Sendable, Hashable {
        case fresh(Int), old(String)
    }

    /// 用户别的收藏里像是在说这件事的一段。是不是真在说，AI 来认
    struct Elsewhere: Sendable, Equatable {
        /// 哪条收藏（Knowledge.Item.key）
        var item: String
        var title: String
        var author: String
        var day: String
        var url: String
        var text: String
        var local = false

        /// 上网的截短，不上网的整段
        func line(longest: Int = 2000) -> String {
            let head = ["《\(SettleText.line(title, limit: 80))》", author, day, local ? "" : url].filter { !$0.isEmpty }.joined(separator: "，")
            return SettleText.line(head) + "：「" + SettleText.line(text, limit: longest) + "」"
        }

        /// 算谁说的
        var voice: String { KnowledgeStore.voice(nil, nil, author: author, item: item) }
        /// 写给用户看时叫什么
        var name: String { author.isEmpty ? title : author }
    }

    struct Claim: Sendable, Equatable {
        var key: Key
        var text: String
        var kind: Knowledge.Kind
        var supports: [SettleSource] = []
        var against: [SettleSource] = []
        var elsewhere: [Elsewhere] = []
        /// 树上的老句子现在标着什么、以前打开网页核过哪几处：不上网再比一回，它们还作数
        var mark: Knowledge.Mark?
        var checked: [Knowledge.Check] = []

        /// 有用户自己的文件撑着、反着：不上网查，搜一句就等于发出去一句
        var own: Bool { (supports + against).contains(where: \.local) }
    }

    /// 一句下面的一处，编了号的
    struct Place: Sendable, Equatable {
        /// C1
        var code: String
        var source: SettleSource
        var against = false
    }

    /// 查完要写一句总评的那条收藏：前几问定好的几句，这一问里看不到，另外列给它
    struct Review: Sendable, Equatable {
        /// 《新手手冲避坑》，阿木
        var head: String
        var settled: [String] = []
    }

    /// 能不能上网。不能的，只拿材料里的几处互相比（SettleGuides.verify）
    let online: Bool
    /// 照先后；第一句是 S1
    let claims: [Claim]
    /// 每一句下面的几处，和 claims 一样的先后
    let places: [[Place]]
    /// 材料里列着的「别处提到的」几段；不上网的，第一段是 D1
    let elsewhere: [Elsewhere]
    let numbers: SettleNumbers
    /// 一份条目分几问查的，只有最后一问写总评
    var review: Review?
    private let lines: [String]

    /// 几句分成几问：用户自己的文件撑着的单独问，从来不开上网，别的照 online。放在最后：总评由最后一问写，别的几问里看不到他文件里的话
    static func split(_ claims: [Claim], online: Bool, today: String) -> [VerifyQuestion] {
        [(claims.filter { !$0.own }, online), (claims.filter(\.own), false)].flatMap { claims, online in
            stride(from: 0, to: claims.count, by: most).map { start in
                VerifyQuestion(Array(claims[start..<min(start + most, claims.count)]), online: online, today: today)
            }
        }
    }

    init(_ claims: [Claim], online: Bool, today: String) {
        self.online = online
        self.claims = claims
        // 用户没存进知识库的文件，里头的话只跟着他自己的文件撑着的那几句
        let heard = claims.map { claim in claim.elsewhere.filter { !$0.local || (!online && claim.own) } }
        let listed = online ? heard.flatMap(\.self) : Self.fitting(heard)
        var lines = ["今天是 \(today)。", ""], numbers = SettleNumbers(), places: [[Place]] = [], count = 0
        for (index, claim) in claims.enumerated() {
            let code = "S\(index + 1)"
            numbers.add(code, call: String(KnowledgeTurn.brief(claim.text).dropFirst().dropLast()))
            lines.append(code + " " + SettleText.line(claim.text) + "［\(claim.kind.rawValue)］")
            var here: [Place] = []
            for (source, against) in claim.supports.map({ ($0, false) }) + claim.against.map({ ($0, true) }) {
                count += 1
                here.append(.init(code: "C\(count)", source: source, against: against))
                numbers.add("C\(count)", call: source.name.map { $0 + "那条" } ?? "这条收藏")
            }
            lines += here.map(\.line)
            if online {
                lines += heard[index].map { "　别处提到的：" + $0.line(longest: Self.longest) }
            } else {
                lines += claim.checked.map { "　以前查过的：" + $0.line(longest: Self.longest) + "（\($0.on)）" }
                let codes = heard[index].compactMap { listed.firstIndex(of: $0) }.map { "D\($0 + 1)" }
                if !codes.isEmpty { lines.append("　别处提到的：" + codes.joined(separator: "、")) }
            }
            places.append(here)
        }
        if !online, !listed.isEmpty {
            lines += ["", "# 别处提到的"]
            for (index, one) in listed.enumerated() {
                numbers.add("D\(index + 1)", call: one.name + "那条")
                lines.append("D\(index + 1) " + one.line())
            }
        }
        (self.lines, self.numbers, self.places, elsewhere) = (lines, numbers, places, listed)
    }

    /// 列哪几段：几句轮着来，每句先给最像的，装满为止；几句都提到的只列一次
    private static func fitting(_ heard: [[Elsewhere]]) -> [Elsewhere] {
        var listed: [Elsewhere] = [], left = room
        for rank in 0..<(heard.map(\.count).max() ?? 0) {
            for some in heard where rank < some.count && !listed.contains(some[rank]) && some[rank].text.count <= left {
                listed.append(some[rank])
                left -= some[rank].text.count
            }
        }
        return listed
    }

    var material: String { (lines + (review?.lines ?? [])).joined(separator: "\n") }

    var codes: [String] { claims.indices.map { "S\($0 + 1)" } }

    func claim(_ code: String) -> Claim? { index(code).map { claims[$0] } }

    func places(_ code: String) -> [Place] { index(code).map { places[$0] } ?? [] }

    private func index(_ code: String) -> Int? { Int(code.dropFirst()).map { $0 - 1 }.flatMap { claims.indices.contains($0) ? $0 : nil } }

    /// 这几句自己的字、收藏里的原话：里头本来就写着的「S3」「C1」不当成号
    var source: String {
        var texts = claims.map(\.text)
        for place in places.joined() { texts += [place.source.text] + place.source.quotes }
        if !online { texts += elsewhere.map(\.text) }
        return texts.joined(separator: "\n")
    }

    /// 不上网的，「查过」里写的是号（第三方｜D2｜「……」）：换成那一处叫什么、网址。一长串网址让它照抄，抄错一位就对不上了
    func addressed(_ answer: String) -> String {
        guard !online else { return answer }
        var known = Dictionary(places.joined().map { ($0.code, ($0.source.name ?? $0.source.title, $0.source.url)) }, uniquingKeysWith: { a, _ in a })
        for (index, one) in elsewhere.enumerated() { known["D\(index + 1)"] = (one.name, one.url) }
        return answer.replacing(/(?m)^([\s\-*〔]*(?:查过|原始出处|出处|第三方)[^「“"『\n]*?)([CD]\d+)(?![\w.])/) { match in
            guard let (name, url) = known[String(match.output.2)], !url.isEmpty else { return String(match.output.0) }
            return match.output.1 + name + "｜" + url
        }
    }

    /// 材料里就有的网址：那条收藏里给它看过的几段话
    func given(_ url: String) -> [String] {
        // 不写成一整串接起来的式子：那样编译器认它就要一两秒
        var said: [String] = []
        for claim in claims {
            for one in claim.supports + claim.against where SettleSource.same(one.url, url) { said += one.quotes + [one.text] }
        }
        for one in elsewhere where SettleSource.same(one.url, url) { said.append(one.text) }
        return said
    }
}

private extension VerifyQuestion.Place {
    /// C1 撑着它的：《三杯都酸？先看水温》，小林，……：「88 度全酸」。上回查证：有遗漏，没说是浅烘的豆子
    var line: String {
        let last = source.fault.map { SettleText.line("。上回查证：\($0.name)，\(source.note ?? "")") } ?? ""
        return "　\(code) \(against ? "反着说的" : "撑着它的")：" + source.line + last
    }
}

private extension VerifyQuestion.Review {
    var lines: [String] {
        ["", "# 总评", "要写总评的这条收藏：" + SettleText.line(head)] + (settled.isEmpty ? [] : ["这条收藏里前面定好的几句：" ] + settled.map { "- " + SettleText.line($0) })
    }
}

extension Knowledge.Fault {
    /// 说明书里的叫法
    var name: String {
        switch self {
        case .missing: "有遗漏"
        case .wrong: "有误"
        case .outdated: "已过时"
        }
    }
}

extension SettleSource {
    /// 是不是同一页：开头的 www、末尾的斜杠、# 后面那截不算
    static func same(_ one: String, _ other: String) -> Bool {
        let bare = { (url: String) in
            String(url.lowercased().replacing(/^https?:\/\/(?:www\.)?/, with: "").prefix { $0 != "#" }.trimmingSuffix("/"))
        }
        let one = bare(one)
        return !one.isEmpty && one == bare(other)
    }
}

private extension Substring {
    func trimmingSuffix(_ letter: Character) -> Substring {
        var text = self
        while text.last == letter { text.removeLast() }
        return text
    }
}
