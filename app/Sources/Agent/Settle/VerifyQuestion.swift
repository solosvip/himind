import Foundation

/// 「查证」的一问：几句话，各写着撑着它的、反着说的、别处提到的。S1、C1 是这一问里临时编的号：S 是一句话，C 是收藏里说到它的一处。
struct VerifyQuestion: Sendable {
    /// 一问最多几句：试的时候最多就是六句
    static let most = 6
    /// 「别处提到的」一段多长
    static let longest = 200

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

        var line: String {
            let head = ["《\(SettleText.line(title, limit: 80))》", author, day, local ? "" : url].filter { !$0.isEmpty }.joined(separator: "，")
            return SettleText.line(head) + "：「" + SettleText.line(text, limit: VerifyQuestion.longest) + "」"
        }

        /// 算谁说的
        var voice: String { KnowledgeStore.voice(nil, nil, author: author, item: item) }
    }

    struct Claim: Sendable, Equatable {
        var key: Key
        var text: String
        var kind: Knowledge.Kind
        var supports: [SettleSource] = []
        var against: [SettleSource] = []
        var elsewhere: [Elsewhere] = []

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

    /// 能不能上网
    let online: Bool
    /// 照先后；第一句是 S1
    let claims: [Claim]
    /// 每一句下面的几处，和 claims 一样的先后
    let places: [[Place]]
    let numbers: SettleNumbers
    /// 一份条目分几问查的，只有最后一问写总评
    var review: Review?
    private let lines: [String]

    /// 几句分成几问：用户自己的文件撑着的单独问，不开上网。放在最后：总评由最后一问写，能上网的那几问里看不到他文件里的话
    static func split(_ claims: [Claim], today: String) -> [VerifyQuestion] {
        [(claims.filter { !$0.own }, true), (claims.filter(\.own), false)].flatMap { claims, online in
            stride(from: 0, to: claims.count, by: most).map { start in
                VerifyQuestion(Array(claims[start..<min(start + most, claims.count)]), online: online, today: today)
            }
        }
    }

    init(_ claims: [Claim], online: Bool, today: String) {
        self.online = online
        self.claims = claims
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
            // 开着上网的那一问，用户自己文件里的话一句不带
            lines += claim.elsewhere.filter { !(online && $0.local) }.map { "　别处提到的：" + $0.line }
            places.append(here)
        }
        (self.lines, self.numbers, self.places) = (lines, numbers, places)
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
        return texts.joined(separator: "\n")
    }

    /// 材料里就有的网址：那条收藏里给它看过的几段话
    func given(_ url: String) -> [String] {
        // 不写成一整串接起来的式子：那样编译器认它就要一两秒
        var said: [String] = []
        for claim in claims {
            for one in claim.supports + claim.against where SettleSource.same(one.url, url) { said += one.quotes + [one.text] }
            for one in claim.elsewhere where SettleSource.same(one.url, url) { said.append(one.text) }
        }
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
