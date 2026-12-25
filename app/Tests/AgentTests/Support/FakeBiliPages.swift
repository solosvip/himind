import Foundation
@testable import Agent

/// 本机的假哔哩哔哩网站（哔哩哔哩这条线第 10 张）：没登录时问得到的几样，照 2026-12-24 真网站的回话写，绝不连真的哔哩哔哩：
///   /x/web-interface/view?bvid=…|aid=…   { code, data }：一条视频
///   /x/tag/archive/tags?bvid=…           { code, data }：它的标签
///   /opus/<编号>                          网页里带着 window.__INITIAL_STATE__={…};(function(){…}：动态、专栏；视频动态、转发的动态跳去 t.bilibili.com
/// 内容是 BiliCollect.json 里那几条，每一层都夹上 himind 用不着的东西（真网站给的比插件交来的多得多）。
final class FakeBiliPages: @unchecked Sendable {
    /// 夹在每一层里的：资料库里哪都不该找得到它
    static let junk = "junk-never-stored"

    private let lock = NSLock()
    private var videos: [String: JSONValue] = [:]
    private var tags: [String: JSONValue] = [:]
    private var pages: [String: Response] = [:]
    /// 问到这个路径里带着这几个字的，回这个
    private var answers: [(about: String, reply: Response)] = []
    private var next: [Response] = []
    private var paths: [String] = []
    private var broken = false
    private var server: HTTPServer?

    static func start() throws -> FakeBiliPages {
        let fake = FakeBiliPages()
        let server = try HTTPServer(port: 0, maxBodyBytes: 1024) { [fake] request in fake.answer(request) }
        server.start()
        fake.server = server
        return fake
    }

    func stop() { server?.stop() }

    var endpoints: PublicPages.Endpoints {
        let port = server?.port ?? 0
        return PublicPages.Endpoints(ask: { [weak self] url in
            // 断网：指到没人听的端口上
            URL(string: "http://127.0.0.1:\(self?.offline == true ? 9 : port)\(url.path)" + (url.query(percentEncoded: true).map { "?" + $0 } ?? ""))!
        })
    }

    /// 问过哪几个地址，照先后
    var asked: [String] { lock.withLock { paths } }
    var offline: Bool {
        get { lock.withLock { broken } }
        set { lock.withLock { broken = newValue } }
    }

    /// 放上样例里的一条视频；id、aid 是另起的编号
    func put(video name: String, id: String? = nil, aid: Int = 0) {
        let raw = BiliCollectTests.samples[name]["raw"]
        guard case .object(var video) = Self.messy(raw["videoData"]) else { return }
        let id = id ?? video["bvid"]?.string ?? ""
        video["bvid"] = .string(id)
        lock.withLock {
            videos["bvid=" + id] = .object(video)
            videos["aid=\(aid)"] = .object(video)
            tags["bvid=" + id] = Self.messy(raw["tags"])
        }
    }

    /// 放上样例里的一条动态、专栏；id 是另起的编号
    func put(opus name: String, id: String? = nil) {
        guard case .object(var opus) = Self.messy(BiliCollectTests.samples[name]["raw"]["opus"]) else { return }
        if let id { opus["id_str"] = .string(id) }
        guard case .array(var modules) = opus["modules"] ?? .null else { return }
        modules.append(.object(["module_type": .string("MODULE_TYPE_BOTTOM"),
                                "module_bottom": .object(["share_info": .string(Self.junk)])]))
        opus["modules"] = .array(modules)
        let state = (try? JSONValue.object(["detail": .object(opus), "id": .string("1")]).encoded()) ?? Data()
        // 字里也可能有 }; 和 </script>，照真网站把 / 写成 \u002F
        let page = "<!DOCTYPE html><html><head><title>编的一条</title></head><body><div id=\"app\"></div><script>window.__INITIAL_STATE__="
            + String(decoding: state, as: UTF8.self).replacingOccurrences(of: "/", with: "\\u002F")
            + ";(function(){var s;(s=document.currentScript||document.scripts[document.scripts.length-1]).parentNode.removeChild(s);}());"
            + "</script></body></html>"
        lock.withLock { pages["/opus/" + (opus["id_str"]?.string ?? "")] = Self.html(page) }
    }

    /// 视频动态、转发的动态：跳去 t.bilibili.com
    func move(opus id: String) {
        lock.withLock { pages["/opus/" + id] = Response(status: 302, headers: [("Location", "https://t.bilibili.com/" + id)]) }
    }

    /// 问到 about 时接口回这个 code
    func say(_ code: Int64, about: String) {
        lock.withLock { answers.append((about, .json(.object(["code": .int(code), "message": .string("编的"), "data": .null])))) }
    }

    /// 接下来的几回都这么回
    func reply(_ status: Int, times: Int = 1) { lock.withLock { next += Array(repeating: Response(status: status), count: times) } }

    private func answer(_ request: Request) -> Response {
        lock.withLock {
            let query = request.query["bvid"].map { "bvid=" + $0 } ?? request.query["aid"].map { "aid=" + $0 } ?? ""
            let path = request.path + (query.isEmpty ? "" : "?" + query)
            paths.append(path)
            if !next.isEmpty { return next.removeFirst() }
            if let said = answers.first(where: { path.contains($0.about) }) { return said.reply }
            switch request.path {
            case "/x/web-interface/view": return Self.data(videos[query], missing: -404)
            case "/x/tag/archive/tags": return Self.data(tags[query], missing: -404)
            default: return pages[request.path] ?? Response(status: 404)
            }
        }
    }

    private static func data(_ value: JSONValue?, missing: Int64) -> Response {
        .json(.object(["code": .int(value == nil ? missing : 0), "message": .string("0"), "data": value ?? .null]))
    }

    private static func html(_ page: String) -> Response {
        Response(status: 200, headers: [("Content-Type", "text/html; charset=utf-8")], body: Data(page.utf8))
    }

    /// 每一层夹上用不着的字，和一堆空着的格子
    private static func messy(_ value: JSONValue) -> JSONValue {
        if let list = value.array { return .array(list.map(messy)) }
        guard case .object(let fields) = value else { return value }
        var out = fields.mapValues(messy)
        out["zz_more"] = .string(junk)
        out["module_nothing"] = .null
        // 真页面的列表两种写法都带着，摊平的那一种是空的
        if fields["style"] != nil, fields["children"] != nil { out["items"] = .array([]) }
        return .object(out)
    }
}
