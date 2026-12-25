import Foundation

/// 向哔哩哔哩问一条公开内容（哔哩哔哩这条线第 10 张）：不登录、不带任何用户信息，拿到的和没登录的人看到的一样，写成和插件交来的一个样（BiliKeep）。
/// - 视频：问公开的信息接口和标签接口。没有字幕（要登录）和评论。
/// - 动态、专栏：打开它的页面，页面自带这一条（__INITIAL_STATE__.detail）。
/// - 视频动态、转发的动态会跳去 t.bilibili.com，那里的数据、老专栏的网址，不登录都拿不到：说一声要在 Chrome 里打开，不想办法绕。
/// 哔哩哔哩嫌太快、不肯给时有几种说法，都算太快了，由叫的地方停下来等。2026-12-24 照真网站的回话写的。
struct BiliClient: Sendable {
    enum Trouble: Error, Equatable {
        /// 删掉了、没有这一条
        case gone
        /// 视频正在审核
        case reviewing
        /// 不登录拿不到，要在 Chrome 里打开再存
        case needsChrome
        /// 页面里没有要的那一份
        case unreadable
        case tooFast
        /// 哔哩哔哩自己出错
        case down
        case offline
    }

    /// 收到的一条：照插件的写法
    struct Found: Sendable {
        let kind: PluginProtocol.Kind
        let id: String
        let raw: JSONValue
    }

    private static let api = "https://api.bilibili.com/x/"
    private let pages: PublicPages

    init(network: URLSessionConfiguration, endpoints: PublicPages.Endpoints = .live) {
        pages = PublicPages(network: network, endpoints: endpoints)
    }

    func read(_ link: BiliLink) async throws(Trouble) -> Found {
        switch link.kind {
        case .video(let part): try await video(link.key, part: part)
        case .opus: try await opus(link.key)
        case .column: throw .needsChrome
        }
    }

    private func video(_ key: String, part: Int?) async throws(Trouble) -> Found {
        let query = key.hasPrefix("av") ? "aid=" + key.dropFirst(2) : "bvid=" + key
        let video = try await ask("web-interface/view?" + query)
        guard let id = video["bvid"].string else { throw .unreadable }
        var tags = JSONValue.array([])
        do {
            let got = try await ask("tag/archive/tags?bvid=" + id)
            if got.array != nil { tags = got }
        } catch {
            // 标签没要到不耽误存；太快了、连不上的停下，等会儿整个再来
            if [.tooFast, .offline].contains(error) { throw error }
            AgentLog.write("哔哩哔哩视频 \(id) 的标签没要到：\(error)")
        }
        var raw = ["videoData": BiliKeep.trimmed(video, as: "videoData"), "tags": BiliKeep.trimmed(tags, as: "tags")]
        if let part { raw["page"] = .int(Int64(part)) }
        return Found(kind: .video, id: id, raw: .object(raw))
    }

    private func opus(_ id: String) async throws(Trouble) -> Found {
        let (data, reply) = try await get(BiliOpus.page(id), accept: "text/html")
        switch reply.statusCode {
        case 200:
            guard let detail = Self.state(in: data)?["detail"], detail["id_str"].string == id else { throw .unreadable }
            return Found(kind: .note, id: id, raw: .object(["opus": BiliKeep.trimmed(detail, as: "opus")]))
        case 300..<400: throw .needsChrome
        case 404, 410: throw .gone
        default: throw Self.tooFast(reply) ? .tooFast : .down
        }
    }

    /// 问一个接口，回 data 那一格
    private func ask(_ path: String) async throws(Trouble) -> JSONValue {
        let (data, reply) = try await get(Self.api + path, accept: "application/json")
        if Self.tooFast(reply) { throw .tooFast }
        guard reply.statusCode == 200, let body = try? JSONValue.parse(data) else { throw .down }
        switch body["code"].int {
        case 0: return body["data"]
        // -400 是没有这个编号
        case -400, -404, 62002, 62012: throw .gone
        case 62004: throw .reviewing
        // 没登录看不了的（要登录、要权限）
        case -101, -403: throw .needsChrome
        case -352, -412, -509, -799: throw .tooFast
        default: throw .down
        }
    }

    private func get(_ address: String, accept: String) async throws(Trouble) -> (Data, HTTPURLResponse) {
        guard let url = URL(string: address) else { throw .unreadable }
        guard let got = await pages.get(url, accept: accept) else { throw .offline }
        return got
    }

    private static func tooFast(_ reply: HTTPURLResponse) -> Bool { [403, 412, 429].contains(reply.statusCode) }

    /// 页面自带的那一份：从 window.__INITIAL_STATE__= 起，到配上对的那个右括号（字里面的括号不算）
    static func state(in page: Data) -> JSONValue? {
        guard let start = page.firstRange(of: Data("window.__INITIAL_STATE__=".utf8))?.upperBound, start < page.endIndex,
              page[start] == UInt8(ascii: "{") else { return nil }
        var depth = 0, quoted = false, escaped = false
        for at in start..<page.endIndex {
            let byte = page[at]
            if quoted {
                if escaped { escaped = false } else if byte == UInt8(ascii: "\\") { escaped = true } else if byte == UInt8(ascii: "\"") { quoted = false }
                continue
            }
            switch byte {
            case UInt8(ascii: "\""): quoted = true
            case UInt8(ascii: "{"): depth += 1
            case UInt8(ascii: "}"):
                depth -= 1
                if depth == 0 { return try? JSONValue.parse(page[start...at]) }
            default: break
            }
        }
        return nil
    }
}
