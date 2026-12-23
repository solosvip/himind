import AVFoundation
import Foundation
import Shared

// 公众号原版里的视频点了现取、就在文章里放（公众号这条线第 20 张）：没存进资料库的，用户点播放时才取这一篇的文章页。
// 视频的地址文章页里就有（WechatVideoPage），可微信的视频服务器只认从公众号文章里来的请求：它对每个地址的第一次请求下判断，
// 带着公众号文章的来路（Referer）、像浏览器（User-Agent）才放行，判了以后记一阵——第一次没带的，之后带上也不放（2026-12-16 实验，见工单）。
// 窗口里的播放器自己去取，来路是 himind 的页面，过不了；所以由这里转：每次都带上来路和浏览器的样子，
// 向微信一次要一整块、记着，播放器要的小段从块里切给它，切完顺手取下一块（VideoBlocks，第 24 张：播放器一小段一小段地要，每段都去微信取就慢）。
// 地址带时效：取到的记着，微信不给了（403）就重新取一遍文章页再试一回。
// 取不到时说的原因，窗口原样放进提示条（「视频放不了：<原因>，已在浏览器中打开原文」）：写大白话，不带 HTTP 号、系统报错原文和冒号。
// 下载（第 23 张）：存好在资料库里的放本机那份（ListImageRoutes 先看它），不来这里；下载工人要下一整段时也找这里现取文章页拿新地址（request）。
actor WechatVideos {
    struct Endpoints: Sendable {
        /// 文章页去哪取（检查换成本机的假微信）
        var page: @Sendable (URL) -> URL
        /// 一次向微信要多大一块、最多记几块（检查换成小块，几千字节的假视频也分得出几块）
        var block: Int
        var kept: Int

        init(block: Int = 1 << 20, kept: Int = 32, page: @escaping @Sendable (URL) -> URL) {
            self.page = page
            self.block = block
            self.kept = kept
        }

        static let live = Endpoints { $0 }
    }

    /// 文章页最多取几回、隔多久（回来的不是文章时重取；删了、违规的不重取）
    static let pageAttempts = 2
    static let retryDelay: Duration = .milliseconds(500)
    /// 微信只放行像浏览器的请求：照 Mac 上的 Safari 写
    static let userAgent = "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/18.0 Safari/605.1.15"
    /// 从公众号文章里来的（根和文章全址都认，himind 自己的不认）
    static let referer = "https://mp.weixin.qq.com/"

    private struct Key: Hashable {
        let item: Int64
        let video: String
    }

    private let library: Library
    private let session: URLSession
    private let endpoints: Endpoints
    private var found: [Key: WechatVideoPage.Variant] = [:]
    /// 向微信取到的块，和每段视频一共多少字节（微信回的 Content-Range 里写的）
    private var blocks: VideoBlocks<Key>
    private var totals: [Key: Int] = [:]
    /// 正在取文章页的：点了播放时问一声和播放器的头一段几乎同时到，只取一回
    private var resolving: [Key: Task<WechatVideoPage.Variant, Error>] = [:]

    init(library: Library, network: URLSessionConfiguration, endpoints: Endpoints = .live) {
        self.library = library
        let configuration = network.copy() as! URLSessionConfiguration
        // 文章页给的饼干不留：每回都像头一次打开
        configuration.httpCookieStorage = nil
        configuration.urlCache = nil
        session = URLSession(configuration: configuration)
        self.endpoints = endpoints
        blocks = VideoBlocks(size: endpoints.block, kept: endpoints.kept)
    }

    /// 点了播放：取这段视频的头一块（顺带让微信记下放行；播放器接着就要读开头的目录，正好在这块里），回播放器要的样子；
    /// 取不到抛 Rejection，说清为什么
    func play(item: Int64, video: String) async throws -> WechatVideoAPI.Reply {
        guard ListImage.wechatVideo(video), let src = ListImage.wechatVideo(item: item, video: video) else {
            throw Rejection(status: 400, message: "视频编号不对：\(video)")
        }
        let file = try await library.wechatVideoFile(item: item, video: video)
        var reply: WechatVideoAPI.Reply
        if let stored = try await library.storedWechatVideo(item: item, video: video) {
            reply = await Self.reply(src: src.string, stored: stored)
        } else {
            let key = Key(item: item, video: video)
            _ = try await block(key, 0)
            let variant: WechatVideoPage.Variant
            if let known = found[key] { variant = known } else { variant = try await resolved(key) }
            reply = WechatVideoAPI.Reply(src: src.string, width: variant.width, height: variant.height, duration: variant.duration)
        }
        reply.file = file?.name
        reply.state = file?.state
        return reply
    }

    /// 存好的那份多宽多高多长：窗口只拿回话判断放不放得了，读不出也照放
    private static func reply(src: String, stored: URL) async -> WechatVideoAPI.Reply {
        let asset = AVURLAsset(url: stored)
        let track = try? await asset.loadTracks(withMediaType: .video).first
        let size = try? await track?.load(.naturalSize)
        let duration = (try? await asset.load(.duration)).map { $0.seconds.isFinite ? $0.seconds : 0 } ?? 0
        return WechatVideoAPI.Reply(src: src, width: Int(size?.width ?? 0), height: Int(size?.height ?? 0), duration: duration)
    }

    /// 下载工人要下这一整段（第 23 张：存文章时下、单独下载、导出）：下载可能排在几个小时以后，记着的地址早过期了，重新取一遍文章页拿新的；
    /// 回带好来路和浏览器样子的请求，由下载工人去要。取不到抛 Rejection（发布者删了、微信不许放的是 410）
    func request(item: Int64, video: String) async throws -> URLRequest {
        guard ListImage.wechatVideo(video) else { throw Rejection(status: 400, message: "视频编号不对：\(video)") }
        let key = Key(item: item, video: video)
        found[key] = nil
        return Self.request(try await resolved(key).url, timeout: 60)
    }

    /// 带着来路和浏览器的样子要这个地址
    private static func request(_ url: URL, timeout: TimeInterval) -> URLRequest {
        var request = URLRequest(url: address(url), cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: timeout)
        request.setValue(userAgent, forHTTPHeaderField: "User-Agent")
        request.setValue(referer, forHTTPHeaderField: "Referer")
        return request
    }

    /// 播放器按段要（Range 照它写的）：从块里切给它，一次最多一块那么长（「从这里到结尾」的，播放器会接着要）；取不到回 502 带原因
    func stream(item: Int64, video: String, range: String?) async -> Response {
        let key = Key(item: item, video: video)
        do {
            let total = try await total(key)
            let (start, end): (Int, Int)
            switch ByteRangeHeader.answer(range, total: total, largest: blocks.size) {
            case .outside: return Response(status: 416, headers: [("Content-Range", "bytes */\(total)")])
            case .whole: (start, end) = (0, min(blocks.size, total) - 1)
            case .part(let from, let to): (start, end) = (from, to)
            }
            let body = try await bytes(key, from: start, to: end)
            guard !body.isEmpty else { return Response(status: 416, headers: [("Content-Range", "bytes */\(total)")]) }
            readAhead(key, after: start + body.count - 1, total: total)
            return Response(status: 206, headers: [("Content-Type", "video/mp4"), ("Cache-Control", "no-store"), ("Accept-Ranges", "bytes"),
                                                   ("Content-Range", "bytes \(start)-\(start + body.count - 1)/\(total)")], body: body)
        } catch let rejection as Rejection {
            return .rejected(rejection.message, status: rejection.status)
        } catch {
            return .rejected("连不上微信", status: 502)
        }
    }

    /// 这段视频一共多少字节：头一块取回来时微信写在 Content-Range 里
    private func total(_ key: Key) async throws -> Int {
        if let known = totals[key] { return known }
        _ = try await block(key, 0)
        guard let known = totals[key] else { throw Rejection(status: 502, message: "微信没说这段视频有多大") }
        return known
    }

    /// [start, end] 这一截：一块一块拼（跨块的拼起来），视频到头了就停
    private func bytes(_ key: Key, from start: Int, to end: Int) async throws -> Data {
        var out = Data()
        var at = start
        while at <= end {
            let index = at / blocks.size
            let piece = blocks.cut(try await block(key, index), index: index, from: at, to: end)
            if piece.isEmpty { break }
            out.append(piece)
            at += piece.count
        }
        return out
    }

    /// 第 index 块：记着的直接给，正在取的等它，都没有就去微信取；取不到的不记，下回重取
    private func block(_ key: Key, _ index: Int) async throws -> Data {
        let slot = VideoBlocks<Key>.Slot(key: key, index: index)
        let task = blocks.task(slot) { Task { try await self.download(key, index) } }
        do { return try await task.value } catch {
            blocks.drop(slot, task)
            throw error
        }
    }

    /// 切完一截顺手取下一块：放的时候播放器往后读，到了那里块已经在了
    private func readAhead(_ key: Key, after end: Int, total: Int) {
        let next = end / blocks.size + 1
        guard next * blocks.size < total, !blocks.has(.init(key: key, index: next)) else { return }
        Task { _ = try? await self.block(key, next) }
    }

    /// 向微信要一整块，记下一共多少字节；微信不认 Range、回了整份的，从整份里切出这块
    private func download(_ key: Key, _ index: Int) async throws -> Data {
        let start = index * blocks.size
        let (_, reply) = try await fetch(key, start: start, end: start + blocks.size - 1)
        switch reply.statusCode {
        case 206:
            if let total = Self.total(in: reply.response) { totals[key] = total }
            return reply.body
        case 200:
            totals[key] = reply.body.count
            return Data(reply.body.dropFirst(start).prefix(blocks.size))
        default:
            throw Rejection(status: 502, message: "微信不给这段视频")
        }
    }

    /// Content-Range 里斜杠后面那个数（bytes 0-1048575/21153990）
    static func total(in response: HTTPURLResponse) -> Int? {
        guard let range = response.value(forHTTPHeaderField: "Content-Range"), let slash = range.lastIndex(of: "/") else { return nil }
        return Int(range[range.index(after: slash)...])
    }

    private struct Reply {
        let response: HTTPURLResponse
        let body: Data
        var statusCode: Int { response.statusCode }
    }

    /// 取这一段：用记着的地址，微信说不行（403）了重新取文章页再试一回；还没取过的先取文章页
    private func fetch(_ key: Key, start: Int, end: Int) async throws -> (WechatVideoPage.Variant, Reply) {
        let remembered = found[key]
        var variant: WechatVideoPage.Variant
        if let remembered { variant = remembered } else { variant = try await resolved(key) }
        var reply = try await slice(variant, start: start, end: end)
        if reply.statusCode == 403, remembered != nil {
            // 别的一段已经重新取过了就用它的，不然重新取（同时撞上 403 的几段只取一回）
            if let fresher = found[key], fresher != remembered {
                variant = fresher
            } else {
                found[key] = nil
                variant = try await resolved(key)
            }
            reply = try await slice(variant, start: start, end: end)
        }
        return (variant, reply)
    }

    /// 取文章页；同一段正在取的等它，不再取一回
    private func resolved(_ key: Key) async throws -> WechatVideoPage.Variant {
        if let running = resolving[key] { return try await running.value }
        let task = Task { try await self.resolve(key) }
        resolving[key] = task
        defer { resolving[key] = nil }
        return try await task.value
    }

    /// 取文章页。回来的不是文章（微信偶尔先给一页别的，WechatPageTrouble）：隔一会儿再取一回；还不是，照那一页说为什么，
    /// 后台日志记一行（几字节、像哪一种），下回撞到好查
    private func articlePage(_ address: URL) async throws -> String {
        var trouble = WechatPageTrouble.unknown
        for attempt in 1...Self.pageAttempts {
            if attempt > 1 { try? await Task.sleep(for: Self.retryDelay) }
            var request = URLRequest(url: address, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 20)
            request.setValue(Self.userAgent, forHTTPHeaderField: "User-Agent")
            request.setValue("zh-CN,zh;q=0.9", forHTTPHeaderField: "Accept-Language")
            let data: Data
            let response: URLResponse
            do { (data, response) = try await session.data(for: request) } catch {
                throw Rejection(status: 502, message: "连不上微信")
            }
            guard let http = response as? HTTPURLResponse, http.statusCode == 200 else {
                throw Rejection(status: 502, message: "微信没给文章页")
            }
            let page = String(decoding: data, as: UTF8.self)
            if WechatPageTrouble.isArticle(page) { return page }
            trouble = WechatPageTrouble(page: page)
            AgentLog.write("公众号视频：第 \(attempt) 次取文章页回来的不是文章（\(data.count) 字节，像「\(trouble.name)」）")
            if trouble.status == 410 { break }
        }
        throw Rejection(status: trouble.status, message: trouble.reason)
    }

    /// 取文章页，找到这段视频挑一档记下
    private func resolve(_ key: Key) async throws -> WechatVideoPage.Variant {
        guard let link = try await library.wechatArticleLink(item: key.item) else {
            throw Rejection(status: 404, message: "这条收藏不是公众号文章")
        }
        let page = try await articlePage(endpoints.page(link))
        guard let video = WechatVideoPage.videos(in: page)[key.video] else {
            found[key] = nil
            throw Rejection(status: 404, message: "原文里没找到这段视频，文章可能改过")
        }
        if video.deleted { throw Rejection(status: 410, message: "这段视频已被发布者删除") }
        if video.forbidden { throw Rejection(status: 410, message: "这段视频微信不允许播放") }
        guard let best = video.best else { throw Rejection(status: 404, message: "原文里这段视频没有能放的版本") }
        found[key] = best
        return best
    }

    /// 带着来路和浏览器的样子取一段
    private func slice(_ variant: WechatVideoPage.Variant, start: Int, end: Int) async throws -> Reply {
        var request = Self.request(variant.url, timeout: 30)
        request.setValue("bytes=\(start)-\(end)", forHTTPHeaderField: "Range")
        let (data, response) = try await session.data(for: request)
        guard let http = response as? HTTPURLResponse else { throw Rejection(status: 502, message: "微信没有回应") }
        return Reply(response: http, body: data)
    }

    /// 页面里写的地址补上「别跳转、直接给」（不补，微信回 302 跳到另一处，那里又不认）；写的是 http 的换成 https（本机的检查不换）
    static func address(_ url: URL) -> URL {
        guard var parts = URLComponents(url: url, resolvingAgainstBaseURL: false) else { return url }
        if parts.scheme == "http", parts.host != "127.0.0.1" { parts.scheme = "https" }
        var query = parts.percentEncodedQuery.map { $0 + "&" } ?? ""
        query += "support_redirect=0&mmversion=false"
        parts.percentEncodedQuery = query
        return parts.url ?? url
    }
}
