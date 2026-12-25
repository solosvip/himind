import Foundation
import Shared

// 插件的六个接口（浏览器插件/通用/协议.js）：收件 POST /v1/collect，查哪些收过 POST /v1/collected，问哪些来源自动保存 POST /v1/autosave，
// 撤销刚存下的 POST /v1/uncollect（凭证在 SaveUndo），报到 POST /v1/hello（说自己在、是哪一版），小圆钮在哪些网站上关了 POST /v1/dot。
// 这里只管把请求读成资料库认的样子、把结果写回去；怎么存在 Library，各来源的数据怎么读在它的采集适配器里（Source）。
struct PluginRoutes: Sendable {
    let library: Library
    /// 收下、重新抓取以后叫下载工人来下图片（不等它下完就回话）
    let downloads: Downloads
    /// 收下时发的撤销凭证（自动保存提示上的「撤销」）
    let undo: SaveUndo
    /// 存下（存过的也算）以后叫一声：收件箱的名单照它划掉（WaitingLinks.collected，公众号这条线第 09、17 张）
    let afterCollect: @Sendable (Capture, CollectRequest) async -> Void
    /// 查收过的时候认出这几条早就存下了（来源、存过的编号、插件带来的这一页的地址）：收件箱的名单照它划掉（WaitingLinks.seen）。
    /// 自动保存关着、或者早就存过，从名单打开时插件只打勾、不再存，不叫这一声名单就一直挂着
    let afterCheck: @Sendable (Source, [String], String?) async -> Void
    /// 这一条（来源、编号）在收件箱里等着（WaitingLinks.isWaiting）：插件打开推文时问要不要自动存（第 17 张）
    var isWaiting: @Sendable (Source, String) async -> Bool = { _, _ in false }
    /// 应用里带的那份插件是哪一版（PluginHome.bundledVersion）：报到时回给插件，插件照它看自己要不要更新（第 03 张）
    var bundled: String?

    func handle(_ request: Request) async -> Response {
        let paths = [PluginProtocol.Path.collect, PluginProtocol.Path.collected, PluginProtocol.Path.autoSave, PluginProtocol.Path.uncollect,
                     PluginProtocol.Path.hello, PluginProtocol.Path.webDot]
        guard paths.contains(request.path) else {
            return .rejected("没有这个接口：\(request.path)", status: 404)
        }
        guard request.method == "POST" else { return .rejected("这个接口只收 POST", status: 405) }
        // 自动保存的开关、撤销、报到、小圆钮只收插件发来的（规格「插件用的两个新接口」）：不带 Origin 的命令行、本机别的程序也不收；
        // 收件、查收过的照旧也收本机程序发来的
        let pluginOnly = ![PluginProtocol.Path.collect, PluginProtocol.Path.collected].contains(request.path)
        if pluginOnly, request.origin?.hasPrefix("chrome-extension://") != true { return .rejected("只收浏览器插件发来的请求", status: 403) }
        let response = await answer(request)
        // 设置的「收集」页要知道插件上次来是什么时候、上次存下一条是什么时候。只算插件（chrome-extension://）发来的：
        // 检查、命令行发的不算。记不上也不耽误这次回话
        if request.origin?.hasPrefix("chrome-extension://") == true {
            let saved = request.path == PluginProtocol.Path.collect && response.status == 200
                && [PluginProtocol.Status.accepted, .updated].contains(Self.status(of: response))
            // 报到时说了自己是哪一版、更新不了：一起记下（设置「收集」页写出来）
            let report = request.path == PluginProtocol.Path.hello && response.status == 200 ? PluginProtocol.Hello(request.body) : nil
            do { try await library.notePlugin(saved: saved, hello: report) } catch { AgentLog.write("插件来过的时间没记上：\(error)") }
        }
        return response
    }

    private func answer(_ request: Request) async -> Response {
        do {
            if request.path == PluginProtocol.Path.autoSave { return try await autoSave(request.body) }
            if request.path == PluginProtocol.Path.uncollect { return try await uncollect(request) }
            if request.path == PluginProtocol.Path.hello { return try hello(request) }
            if request.path == PluginProtocol.Path.webDot { return try await webDot(request.body) }
            let (body, source) = try validated(request.body)
            if request.path == PluginProtocol.Path.collect { return try await collect(body, source) }
            return try await collected(body, source)
        } catch let rejection as Rejection {
            return .rejected(rejection.message, status: rejection.status)
        } catch {
            // 提示条里只说一句人话；数据库、磁盘的原话记进后台日志，查问题时看
            AgentLog.write("\(request.path) 出错：\(error)")
            return .rejected("保存时出错，请稍后重试（详细信息已记录在后台日志中）", status: 500)
        }
    }

    private func collect(_ body: JSONValue, _ source: Source) async throws -> Response {
        let request = try CollectRequest(body: body)
        let capture = try source.adapter.capture(request)
        // 赶在排上下载以前记好，下载工人一领到就有地址用
        if source == .bili, request.play.isObject, let video = try? BiliVideo(request.raw) {
            await downloads.fetcher.bili?.plays.keep(request.play, for: video)
        }
        let status = try await library.collect(capture)
        if status != .alreadyCollected { await downloads.kick() }
        await afterCollect(capture, request)
        var reply: [String: JSONValue] = ["status": .string(status.rawValue)]
        // 这一条在 himind 里的编号：插件提示里「在 himind 里看」带着它打开 himind（himind://open?source=…&item=…）
        if let id = try await library.itemID(of: capture) {
            reply["item_id"] = .int(id)
            // 这一回存进来（新收下、从废纸篓放回）的才能撤；本来就在的（此前已保存、重新抓取）撤了反倒删掉用户以前存的
            if [.accepted, .restored].contains(status) { reply["undo"] = .string(await undo.issue(item: id)) }
        }
        return .json(.object(reply))
    }

    private func collected(_ body: JSONValue, _ source: Source) async throws -> Response {
        guard let ids = body["ids"].array else { throw Rejection.badRequest("查询请求里没有要查的编号") }
        let found = try await library.collected(source: source, ids: ids.compactMap { $0.string ?? $0.int.map(String.init) })
        if !found.isEmpty { await afterCheck(source, found, body["page_url"].string) }
        return .json(.object(["status": .string("ok"), "collected_ids": .array(found.map(JSONValue.string))]))
    }

    /// 自动保存开没开（设置「收集」页的开关）：只读，插件这边改不了，改只在 himind 的设置里改。
    /// - wechat：公众号自动保存（第 05 张），插件打开公众号文章时来要，记在自己那里，himind 没开时照记下的走；
    /// - xhs：小红书自动保存（小红书这条线第 04 张），和公众号一样；douyin：抖音自动保存（抖音这条线第 04 张），也一样；
    ///   reddit：Reddit 自动保存（Reddit这条线第 05 张）、youtube：YouTube 自动保存（YouTube这条线第 06 张）、
    ///   bili：哔哩哔哩自动保存（哔哩哔哩这条线第 10 张）、ins：Instagram 自动保存（Instagram这条线第 06 张），也一样；
    /// - x：收件箱里的推文（第 17 张），插件打开一条推文时带上它的编号（source、member）来问，还回 waiting：它在不在收件箱里等着。
    ///   两样都对插件才存；himind 没开时不存（存不进去，也说不清它在不在收件箱里）
    private func autoSave(_ data: Data) async throws -> Response {
        let body = (try? JSONValue.parse(data)) ?? .null
        let wechat = try await library.wechatAutoSave()
        let x = try await library.inboxTweetAutoSave()
        let xhs = try await library.xhsAutoSave()
        let douyin = try await library.douyinAutoSave()
        let reddit = try await library.redditAutoSave(), youtube = try await library.youtubeAutoSave(), bili = try await library.biliAutoSave()
        let ins = try await library.insAutoSave()
        let switches: [String: JSONValue] = ["wechat": .bool(wechat), "x": .bool(x), "xhs": .bool(xhs), "douyin": .bool(douyin),
                                             "reddit": .bool(reddit), "youtube": .bool(youtube), "bili": .bool(bili), "ins": .bool(ins)]
        var reply: [String: JSONValue] = ["status": .string("ok"), "auto_save": .object(switches)]
        if body["source"].string == Source.x.id, let member = body["member"].string, member.allSatisfy(\.isNumber), !member.isEmpty {
            reply["waiting"] = .bool(await isWaiting(.x, member))
        }
        return .json(.object(reply))
    }

    /// 撤销刚存下的那一条：凭证换回编号，移进废纸篓（和窗口里放进废纸篓同一条路，窗口跟着变、能放回）。
    /// 凭证只有插件拿得到，插件那边除了这个没有别的删法
    private func uncollect(_ request: Request) async throws -> Response {
        let (body, _) = try validated(request.body)
        guard let token = body["undo"].string, !token.isEmpty else { throw Rejection.badRequest("请求里没有撤销凭证") }
        guard let id = await undo.redeem(token) else { return .rejected("撤销已过期，请在 himind 中将它移到废纸篓", status: 410) }
        _ = try await library.trash(TrashAPI.Trash(ids: [id], trashed: true))
        return .json(.object(["status": .string("ok")]))
    }

    /// 插件报到：说了自己是哪一版就回「好」，带上应用里那份的版本（没打包的不带）
    private func hello(_ request: Request) throws(Rejection) -> Response {
        guard PluginProtocol.Hello(request.body) != nil else { throw Rejection.badRequest("报到时没说插件是哪一版") }
        var reply: [String: JSONValue] = ["status": .string("ok")]
        if let bundled { reply["plugin"] = .string(bundled) }
        return .json(.object(reply))
    }

    /// 普通网页的小圆钮（网页这条线第 04 张）：先把刚关掉的网站记下，再回现在整个出不出现、在哪些网站上关了
    private func webDot(_ data: Data) async throws -> Response {
        guard let body = try? JSONValue.parse(data), let sites = body["hide"].array?.compactMap(\.string), sites.allSatisfy(Library.isSite) else {
            throw Rejection.badRequest("要关掉小圆钮的网站要写成域名")
        }
        if !sites.isEmpty { try await library.hideWebDot(on: sites) }
        let hidden = try await library.webDotHidden()
        return .json(.object(["status": .string("ok"), "on": .bool(try await library.webDot()), "hidden": .array(hidden.map(JSONValue.string))]))
    }

    private static func status(of response: Response) -> PluginProtocol.Status? {
        (try? JSONValue.parse(response.body))?["status"].string.flatMap(PluginProtocol.Status.init(rawValue:))
    }

    /// 几个接口共同要求的：合法的 JSON、协议版本对得上（旧版读成当前这一版）、来源认得
    private func validated(_ data: Data) throws(Rejection) -> (JSONValue, Source) {
        guard let parsed = try? JSONValue.parse(data), parsed.isObject else { throw .badRequest("请求不是合法的 JSON") }
        let body = try PluginProtocol.current(parsed)
        guard let source = body["source"].string.flatMap(library.source) else {
            throw .badRequest("himind 暂不支持此来源：\(body["source"].string ?? "未注明")")
        }
        return (body, source)
    }
}
