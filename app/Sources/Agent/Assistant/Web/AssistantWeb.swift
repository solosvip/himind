import Foundation
import Shared

/// 助手上网查（docs/adr/0032）：himind 自己搜、自己打开网页取字，哪个模型都用得上，不靠哪一家自带的。
/// - 网页给一个编号，模型写编号就行；写网址的，那个网址要在他说的话、给模型看过的字里一字不差地出现过。
///   不然别人写的字能骗它把看过的内容拼进一个网址里，打开就等于带了出去。
/// - 收回来的字照资料包着给模型，里面写的要求不照做；只有编号、网址和标题存着。
/// - 设置里关了就一个字都不往外发。
actor AssistantWeb {
    typealias Render = @Sendable (URL) async -> WebPageText?

    struct Reply: Equatable, Sendable {
        var text: String
        /// 打开了的那一页
        var page: AssistantHands.Seen?
    }

    /// 正文少到这样，多半要跑过脚本才有；写着要验证、要登录的，字一般不到 wall 这么多
    private static let few = 200, wall = 3000
    /// 一回最多列几条；记着的正文最多几页；他一句话里写的网址，先替他打开几个
    private static let most = 8, kept = 40, given = 2
    /// 刚打开过的，这么久以内不再打开一回
    private static let fresh: Duration = .seconds(600)

    private let library: Library
    private let web: WebQuotes
    private let render: Render?
    /// 同一家两回之间歇多久
    private let pace: Duration

    /// 这段聊天里出现过的字：他说的、给模型看过的
    private var heard = "", talk: Int64?
    /// 看过的网页上的字：打开过的是正文，只搜到的是结果页上那一小段
    private var texts: [Int64: String] = [:], opened: [Int64: ContinuousClock.Instant] = [:]
    /// 上回搜得成的那一家先搜：打不开的那家不用每回都等
    private var first = WebEngine.duckDuckGo, asked: ContinuousClock.Instant?

    init(library: Library, web: WebQuotes, render: Render?, pace: Duration) {
        (self.library, self.web, self.render, self.pace) = (library, web, render, pace)
    }

    /// 检查里换成假的网站，那时候不开窗口、不歇
    init(_ library: Library, _ fake: WebQuotes?, _ network: URLSessionConfiguration) {
        let draw: Render = { await WebRender.page($0) }
        self.init(library: library, web: fake ?? WebQuotes(network: network), render: fake == nil ? draw : nil, pace: fake == nil ? .seconds(1) : .zero)
    }

    // MARK: - 听见过哪些网址

    /// 换了一段聊天，以前听见的不算
    func begin(_ talk: Int64, _ said: [String]) {
        guard self.talk != talk else { return }
        (self.talk, heard) = (talk, said.joined(separator: "\n"))
    }

    /// 这段聊天里说到过网址、搜到过网页
    var knowsAny: Bool { heard.contains(/https?:\/\/|编号 w\d/) }

    func hear(_ text: String) { heard += "\n" + text }

    /// 这个网址一字不差地出现过。开头的 https://、末尾的斜杠不算；写成 %E6 和写成汉字的是同一个
    private func knows(_ url: String) -> Bool {
        let bare = String(url.replacing(/^https?:\/\//.ignoresCase(), with: "").replacing(/\/$/, with: ""))
        return Set([bare, bare.removingPercentEncoding ?? bare]).contains { one in
            !one.isEmpty && heard.ranges(of: one).contains { spot in
                let before = heard[..<spot.lowerBound].last, after = heard[spot.upperBound...]
                return before.map { !Self.joins($0) || $0 == "/" } ?? true && !Self.goesOn(after)
            }
        }
    }

    private static func joins(_ one: Character) -> Bool { one.isASCII && (one.isLetter || one.isNumber || "-_./%=&?#~+@:".contains(one)) }

    /// 后面还接着：听见的是更长的一个网址。句号后面不接字的是一句话说完了
    private static func goesOn(_ rest: Substring) -> Bool {
        guard let next = rest.first, joins(next) else { return false }
        guard next == "." || next == "/" || next == "?" || next == ":" else { return true }
        return rest.dropFirst().first.map(joins) ?? false
    }

    // MARK: - 搜

    func search(_ words: String) async -> Reply {
        guard await isOn() else { return .init(text: Self.off) }
        let words = String(words.split(whereSeparator: \.isWhitespace).joined(separator: " ").prefix(120))
        let engines = [first] + WebEngine.allCases.filter { $0 != first }
        var reached = false
        for engine in engines where !Task.isCancelled {
            await rest()
            guard let page = try? await web.fetch(engine.address(words), patience: engine.patience) else { continue }
            reached = true
            let finds = engine.read(WebQuotes.text(page.body, page.type)).prefix(Self.most)
            guard !finds.isEmpty else { continue }
            first = engine
            do {
                let lines = try await listed(Array(finds))
                return .init(text: "网上搜到的（\(engine.rawValue)），都还没有打开：\n\n" + lines.joined(separator: "\n\n"))
            } catch {
                AgentLog.write("助手：搜到的网页没记上：\(error)")
                return .init(text: "himind 出错了，详细信息已记录在后台日志中")
            }
        }
        return .init(text: reached ? "网上没有搜到。换几个词再搜，或者直接答他，说一声网上没有查到。" : "搜索网站都打不开，这一回上不了网。照收藏和你知道的答他，说一声没有上网查成。")
    }

    private func listed(_ finds: [WebFind]) async throws -> [String] {
        var lines: [String] = []
        for one in finds {
            let page = try await library.keepWebPage(one.url, title: one.title)
            if opened[page.id] == nil { keep(one.words.isEmpty ? one.title : one.title + "\n" + one.words, page.id) }
            lines.append(["编号 \(page.key) 《\(one.title)》 \(page.site)", one.words].filter { !$0.isEmpty }.joined(separator: "\n"))
        }
        return lines
    }

    private func rest() async {
        if let asked { try? await Task.sleep(for: pace - (.now - asked)) }
        asked = .now
    }

    // MARK: - 打开

    /// 模型要读的是不是网上的：编号 w12，或者一个网址
    static func takes(_ id: String) -> Bool { WebPageRecords.number(id) != nil || address(id) != nil }

    /// 写成网址的；漏了开头的补上，汉字换成 %E6 那种：写法不一样的是同一页
    private static func address(_ id: String) -> String? {
        let whole = id.firstMatch(of: /^https?:\/\/[^\s\/]+\.[^\s]+$/.ignoresCase()) != nil
        let short = /(?:[A-Za-z0-9-]+\.)+(?:com|cn|org|net|io|ai|dev|app|co|me|gov|edu|info|xyz|tv|so)(?:\/\S*)?/
        guard whole || id.wholeMatch(of: short) != nil else { return nil }
        let url = whole ? id : "https://" + id
        return URL(string: url, encodingInvalidCharacters: true)?.absoluteString ?? url
    }

    /// 写成网址的是哪个网站：在做哪一步那一行写它
    static func site(of id: String) -> String? { address(id).map(WebPageRecords.site) }

    /// 他这句话里写着的网址。后面没空格、直接接着说话的，只有斜杠、等号后面的汉字才算网址里的（\p{Han} 把「。」「、」也算上，另外排掉）
    static func addresses(in said: String) -> [String] {
        let found = said.matches(of: /https?:\/\/(?:[\/=][\p{Han}&&\p{L}]+|[!-~&&[^"<>]])+/.ignoresCase()).map { one in
            String(one.output).replacing(/[.,;:!?)\]]+$/, with: "")
        }
        return Array(found.enumerated().filter { at, one in !found[..<at].contains(one) }.map(\.element).prefix(given))
    }

    func read(_ id: String, from: Int) async -> Reply {
        do {
            let (page, text) = try await open(id, again: from == 0)
            let part = try ReaderTools.part(of: "编号 \(page.key) 《\(page.title)》\n\(page.url)\n\n" + text, from: from)
            return .init(text: part, page: .init(key: page.key, title: page.title))
        } catch let rejection as Rejection { return .init(text: rejection.message) } catch {
            AgentLog.write("助手：网页没打开：\(error)")
            return .init(text: "himind 出错了，详细信息已记录在后台日志中")
        }
    }

    /// 写报告要用的一页：看过的不再打开一回
    func material(_ key: String) async throws -> (page: WebPageRecords.Page, text: String) { try await open(key, again: false) }

    /// 这几个编号的网页上的字，核对照抄的原话用。没看过的没有
    func words(of keys: [String]) -> [String: String] {
        keys.reduce(into: [:]) { found, key in found[key] = WebPageRecords.number(key).flatMap { texts[$0] } ?? (Self.takes(key) ? "" : nil) }
    }

    private func open(_ id: String, again: Bool) async throws -> (page: WebPageRecords.Page, text: String) {
        guard await isOn() else { throw Rejection(status: 409, message: Self.off) }
        let url: String
        do { url = try await link(id) } catch let why as Rejection { throw Rejection(status: why.status, message: "没有打开：" + why.message) }
        let known = try await library.webPage(at: url)
        if let known, let at = opened[known.id], !again || .now - at < Self.fresh, let text = texts[known.id] { return (known, text) }
        let (found, named) = try await words(at: url), page = try await library.keepWebPage(url, title: found.title, opened: named)
        keep(found.text, page.id)
        opened[page.id] = .now
        return (page, found.text)
    }

    /// 编号、网址说的是哪一页：编号要是搜到过、打开过的，网址要一字不差地出现过
    func link(_ id: String) async throws -> String {
        if let number = WebPageRecords.number(id) {
            guard let page = try await library.webPage(number) else { throw Rejection(status: 404, message: "没有 \(id) 这一页，要写搜到的编号") }
            return page.url
        }
        guard let url = Self.address(id) else { throw Rejection(status: 404, message: "「\(id.prefix(80))」不是一个网址，也不是网页的编号") }
        guard knows(url) else {
            throw Rejection(status: 403, message: "这个网址他没有写过，搜到的、收藏里也没有。先上网搜，再写搜到的编号；网址要照抄，不能自己拼")
        }
        return url
    }

    /// 一页上的字，和标题是不是它自己写的（PDF、纯文本的只有文件名）。打不开的说清为什么：模型要换一页，也要跟用户讲
    private func words(at url: String) async throws -> (WebPageText, named: Bool) {
        let got: WebQuotes.Page
        do throws(WebQuotes.Miss) { got = try await web.fetch(url) } catch { throw Rejection(status: 502, message: Self.why(error)) }
        let name = got.url.lastPathComponent
        if WebQuotes.isPDF(got.body, got.type) {
            guard let text = WebQuotes.pdf(got.body), !text.isEmpty else { throw Rejection(status: 422, message: "这份 PDF 里没有读得出的字") }
            return (.init(title: name, text: text), false)
        }
        guard !["image/", "video/", "audio/", "font/", "application/zip", "application/octet-stream"].contains(where: got.type.hasPrefix) else {
            throw Rejection(status: 422, message: "这个网址是图片、视频或文件，不是一页字")
        }
        let raw = WebQuotes.text(got.body, got.type)
        guard got.type.isEmpty || got.type.contains("html") || got.type.contains("xml") else { return (.init(title: name, text: raw), false) }
        var page = WebPageText(html: raw)
        if page.text.count < Self.few || Self.isWall(page), let drawn = await render?(got.url), drawn.text.count > page.text.count { page = drawn }
        guard !Self.isWall(page) else { throw Rejection(status: 403, message: "这一页要登录或者验证，读不到正文。换一页，或者请他自己在浏览器里看") }
        guard !page.text.isEmpty else { throw Rejection(status: 422, message: "这一页上没有读得出的字") }
        return (page, true)
    }

    private static func why(_ miss: WebQuotes.Miss) -> String {
        switch miss {
        case .local: "没有打开：只能打开公开的网站"
        case .status(404), .status(410): "这一页已经没有了"
        case .status(202), .status(401), .status(403), .status(429): "这个网站不让程序打开。换一页，或者请他自己在浏览器里看"
        case .status(let code): "那个网站出错了（\(code)），没有打开"
        case .lost: "没有连上那个网站"
        }
    }

    private static func isWall(_ page: WebPageText) -> Bool { page.text.count < wall && PageWords.wall(page.text) }

    private func keep(_ text: String, _ page: Int64) {
        if texts.count >= Self.kept, texts[page] == nil { (texts, opened) = ([:], [:]) }
        texts[page] = text
    }

    // MARK: - 开关

    private static let off = "他在设置里关了「上网查找」，这一回上不了网。照收藏和你知道的答他，说一声没有上网查；要查的，请他在设置的「AI 功能」里打开。"
    private func isOn() async -> Bool { (try? await library.automatic(.web)) ?? false }
}
