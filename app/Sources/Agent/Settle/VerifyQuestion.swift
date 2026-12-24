import Foundation

/// 「查证」的一问：几句话，各写着撑着它的、反着说的、别处提到的。S1、S2 是这一问里临时编的号。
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

    /// 能不能上网
    let online: Bool
    /// 照先后；第一句是 S1
    let claims: [Claim]
    let material: String
    let numbers: SettleNumbers

    /// 几句分成几问：用户自己的文件撑着的单独问，不开上网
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
        var lines = ["今天是 \(today)。", ""], numbers = SettleNumbers()
        for (index, claim) in claims.enumerated() {
            let code = "S\(index + 1)"
            numbers.add(code, call: String(KnowledgeTurn.brief(claim.text).dropFirst().dropLast()))
            lines.append(code + " " + SettleText.line(claim.text) + "［\(claim.kind.rawValue)］")
            lines += claim.supports.map { "　撑着它的：" + $0.line } + claim.against.map { "　反着说的：" + $0.line }
            // 开着上网的那一问，用户自己文件里的话一句不带
            lines += claim.elsewhere.filter { !(online && $0.local) }.map { "　别处提到的：" + $0.line }
        }
        material = lines.joined(separator: "\n")
        self.numbers = numbers
    }

    var codes: [String] { claims.indices.map { "S\($0 + 1)" } }

    func claim(_ code: String) -> Claim? { Int(code.dropFirst()).flatMap { claims.indices.contains($0 - 1) ? claims[$0 - 1] : nil } }

    /// 这几句自己的字：里头本来就写着的「S3」不当成号
    var source: String { claims.map(\.text).joined(separator: "\n") }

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
