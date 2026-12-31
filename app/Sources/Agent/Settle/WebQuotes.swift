import Foundation
import PDFKit

/// 查证交回来的每一处「查过」，打开那一页找原话。试的时候真出过：网页打开过、话题也对，可那一页上没有这句话，光看格式看不出来。
/// 不冒充浏览器：冒充了，有的网站反而弹验证页，回的还是 200，照着找就成了「这一页没有这句话」。
/// 网址是 AI 写的，网页里的话能教它写什么，所以只开公开的网站：本机、局域网的、带着账号的、换了端口的都不开，跳过去的每一步也一样。
struct WebQuotes: Sendable {
    enum Found: Sendable, Equatable {
        case there, missing
        /// 打不开、要登录、要验证，或者是图片视频
        case closed
    }

    /// 同时开几页、最多跟着跳几回、一页最多收多少
    static let together = 6
    static let hops = 5
    static let largest = 8 << 20

    private let network: URLSessionConfiguration
    /// 检查里换到本机的假网站
    private let ask: @Sendable (URL) -> URL

    init(network: URLSessionConfiguration = Downloads.network, ask: @escaping @Sendable (URL) -> URL = { $0 }) {
        // 收得慢的一页最多等这么久：一问等着它。另抄一份：给的那份别处也用着
        let own = network.copy() as? URLSessionConfiguration ?? network
        own.timeoutIntervalForResource = 40
        self.network = own
        self.ask = ask
    }

    /// 每一处在不在
    func find(_ pages: [VerifyAnswer.Page]) async -> [VerifyAnswer.Page: Found] {
        let quotes = Dictionary(grouping: Set(pages), by: \.url), urls = quotes.keys.sorted()
        var found: [VerifyAnswer.Page: Found] = [:]
        for start in stride(from: 0, to: urls.count, by: Self.together) {
            await withTaskGroup(of: [(VerifyAnswer.Page, Found)].self) { group in
                for url in urls[start..<min(start + Self.together, urls.count)] {
                    let here = quotes[url] ?? []
                    group.addTask { await look(url, here) }
                }
                for await some in group { for (page, one) in some { found[page] = one } }
            }
        }
        return found
    }

    /// 每一处「查过」核下来怎样。given：材料里就有这个网址的，给它看过的那几段话，不用再去网上找；opened：它真打开过的网址，我们打不开时信它。
    /// online：这一问开没开上网。没开的，网址是它凭记忆写的，不替它打开：打开一个网址，也是往外说一句
    func prove(_ pages: [VerifyAnswer.Page], given: (String) -> [String], online: Bool, opened: [String]) async -> [VerifyAnswer.Page: VerifyReader.Found] {
        let pages = pages.filter { SettleText.letters($0.quote).count >= VerifyReader.shortest }
        var found: [VerifyAnswer.Page: VerifyReader.Found] = [:]
        for page in pages where PageWords(text: given(page.url).joined(separator: "\n")).has([page.quote]) == [true] { found[page] = .there }
        guard online else { return found }
        for (page, there) in await find(pages.filter { found[$0] == nil }) {
            found[page] = switch there {
            case .there: .there
            case .missing: .missing
            case .closed: opened.contains { SettleSource.same($0, page.url) } ? .there : .unseen
            }
        }
        return found
    }

    /// 一页打开一回，要找的几句一起找
    private func look(_ url: String, _ pages: [VerifyAnswer.Page]) async -> [(VerifyAnswer.Page, Found)] {
        guard let words = await open(url) else { return pages.map { ($0, .closed) } }
        return zip(pages, words.has(pages.map(\.quote))).map { ($0, $1 ? .there : words.blocked ? .closed : .missing) }
    }

    /// 公开的网站
    static func isPublic(_ url: URL) -> Bool {
        guard let scheme = url.scheme?.lowercased(), scheme == "https" || scheme == "http", let host = url.host(), !PageButton.isLocal(host),
              url.user() == nil, url.password() == nil else { return false }
        return url.port == nil || url.port == (scheme == "https" ? 443 : 80)
    }

    // MARK: - 开一页

    private func open(_ address: String) async -> PageWords? { (try? await fetch(address)).flatMap { Self.words($0.body, $0.type) } }

    /// 打开一页收回来的：跳了几回以后真在哪个网址、是哪种、内容
    struct Page: Sendable { let url: URL, type: String, body: Data }
    /// 打不开：不是公开的网站、那边回的不是 200、没连上
    enum Miss: Error, Equatable { case local, status(Int), lost }

    /// patience 是等多少秒没有动静算没连上。助手上网查也用它
    func fetch(_ address: String, patience: Double = 20) async throws(Miss) -> Page {
        guard var url = URL(string: address, encodingInvalidCharacters: true) else { throw .local }
        let session = URLSession(configuration: network)
        defer { session.invalidateAndCancel() }  // 作废例外：太长的一页只收前面一截，要掐断剩下的；Linux 上这个会话里没有任务
        for _ in 0...Self.hops {
            guard Self.isPublic(url) else { throw .local }
            guard let (body, response) = try? await load(url, session, patience) else { throw .lost }
            if (300..<400).contains(response.statusCode) {
                guard let next = response.value(forHTTPHeaderField: "Location").flatMap({ URL(string: $0, relativeTo: url)?.absoluteURL }) else { throw .lost }
                url = next
                continue
            }
            guard response.statusCode == 200 else { throw .status(response.statusCode) }
            return .init(url: url, type: (response.value(forHTTPHeaderField: "Content-Type") ?? "").lowercased(), body: body)
        }
        throw .lost
    }

    private func load(_ url: URL, _ session: URLSession, _ patience: Double) async throws -> (Data, HTTPURLResponse) {
        var request = URLRequest(url: ask(url), timeoutInterval: patience)
        request.setValue("*/*", forHTTPHeaderField: "Accept")
        request.setValue("*", forHTTPHeaderField: "Accept-Language")
        request.setValue("PageCheck/1.0", forHTTPHeaderField: "User-Agent")
        let (bytes, response) = try await session.bytes(for: request, delegate: StayHere())
        guard let response = response as? HTTPURLResponse else { throw URLError(.badServerResponse) }
        var body = Data()
        guard response.statusCode == 200 else { return (body, response) }
        for try await byte in bytes {
            body.append(byte)
            if body.count == Self.largest { break }
        }
        return (body, response)
    }

    // MARK: - 是哪种、什么编码

    private static func words(_ body: Data, _ type: String) -> PageWords? {
        if isPDF(body, type) { return pdf(body).map { PageWords(text: $0) } }
        guard !["image/", "video/", "audio/", "font/"].contains(where: type.hasPrefix) else { return nil }
        return type.hasPrefix("text/plain") ? PageWords(text: text(body, type)) : PageWords(html: text(body, type))
    }

    /// 图书、论文多半是 PDF。一页用完就放掉取字时占的内存
    static func pdf(_ body: Data) -> String? {
        guard let document = PDFDocument(data: body), !document.isLocked else { return nil }
        let pages = (0..<min(document.pageCount, 500)).map { index in autoreleasepool { document.page(at: index)?.string ?? "" } }
        return pages.joined(separator: "\n")
    }

    static func isPDF(_ body: Data, _ type: String) -> Bool { type.hasPrefix("application/pdf") || body.starts(with: Array("%PDF".utf8)) }

    /// 先当 UTF-8 读；不是的照回话头、网页自己说的编码；都没说的，中文老网站多半是 GBK
    static func text(_ body: Data, _ type: String) -> String {
        if let text = String(data: body, encoding: .utf8) { return text }
        let start = String(decoding: body.prefix(4096), as: UTF8.self).lowercased()
        let said = (type.firstMatch(of: /charset="?([\w-]+)/) ?? start.firstMatch(of: /charset=["']?([\w-]+)/)).map { String($0.output.1) } ?? "gb18030"
        guard !said.hasPrefix("utf") else { return String(decoding: body, as: UTF8.self) }
        let plain = String(decoding: body, as: UTF8.self), name = said.hasPrefix("gb") ? "gb18030" : said
        let known = CFStringConvertIANACharSetNameToEncoding(name as CFString)
        guard known != kCFStringEncodingInvalidId else { return plain }
        return String(data: body, encoding: String.Encoding(rawValue: CFStringConvertEncodingToNSStringEncoding(known))) ?? plain
    }
}
