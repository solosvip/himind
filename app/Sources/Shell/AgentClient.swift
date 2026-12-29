import Foundation
import Shared

// 外框和后台之间（Shared 的 WindowAPI）：网页要的东西照原样转给后台，再一直问后台有没有新东西。
// 本机程序发的请求不带 Origin，后台才收。
final class AgentClient: Sendable {
    struct Reply: Sendable, Equatable {
        let status: Int
        let body: Data
        let contentType: String?
        let cacheControl: String?
        /// 按段回的（206）是哪一段（媒体下载第 03 张：视频）
        var contentRange: String? = nil

        init(status: Int, body: Data, contentType: String? = nil, cacheControl: String? = nil, contentRange: String? = nil) {
            self.status = status
            self.body = body
            self.contentType = contentType
            self.cacheControl = cacheControl
            self.contentRange = contentRange
        }
    }

    /// 后台没开、没回话
    struct Unreachable: Error, CustomStringConvertible {
        let description: String
    }

    private let base: URL
    private let session: URLSession

    /// 后台在哪个端口（窗口里嵌的 YouTube 中转页只认这个端口上的，YouTubeEmbed）
    var port: UInt16? { base.port.flatMap { UInt16(exactly: $0) } }

    /// configuration 给检查换成假后台
    init(port: UInt16, configuration: URLSessionConfiguration = AgentClient.network) {
        base = LocalEndpoint.url(port: port)
        session = URLSession(configuration: configuration)
    }

    /// 等推送要等 WindowAPI.holdSeconds，超时要比它长
    static var network: URLSessionConfiguration {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.timeoutIntervalForRequest = WindowAPI.holdSeconds + 10
        configuration.httpMaximumConnectionsPerHost = 64
        return configuration
    }

    /// path 带着问号后面那段，例如 /v1/items?limit=50
    /// range：按段要（窗口里的播放器放视频时写的 Range，原样转给后台）
    func send(_ method: String, _ path: String, body: Data? = nil, range: String? = nil) async throws(Unreachable) -> Reply {
        // 只连本机的后台：path 写成整个网址时 URL 会照它连到别处，拦下
        guard path.hasPrefix("/"), let url = URL(string: path, relativeTo: base), url.host() == base.host(), url.port == base.port else {
            throw Unreachable(description: "地址无效：\(path)")
        }
        var request = URLRequest(url: url)
        request.httpMethod = method
        // 翻译要问模型，长文一回问不完（网页这条线第 06 张）：平常的时限会让窗口报「无法连接后台」，后台其实还在翻
        if TranslateAPI.paths.contains(url.path) || url.path == PromptAPI.translate { request.timeoutInterval = TranslateAPI.patience }
        // 试画一张图：一张要一两分钟
        if url.path == AIModelAPI.draw { request.timeoutInterval = AIModelAPI.drawingPatience }
        // 收拖进来的文件：大文件认重复要把两份从头读一遍算校验值
        if url.path == LocalFilesAPI.add { request.timeoutInterval = LocalFilesAPI.patience }
        request.httpBody = body
        if body != nil { request.setValue("application/json", forHTTPHeaderField: "Content-Type") }
        if let range { request.setValue(range, forHTTPHeaderField: "Range") }
        do {
            let (data, response) = try await session.data(for: request)
            let http = response as? HTTPURLResponse
            return Reply(status: http?.statusCode ?? 0, body: data, contentType: http?.value(forHTTPHeaderField: "Content-Type"),
                         cacheControl: http?.value(forHTTPHeaderField: "Cache-Control"), contentRange: http?.value(forHTTPHeaderField: "Content-Range"))
        } catch {
            throw Unreachable(description: error.localizedDescription)
        }
    }

    /// 等后台有新东西（最多等 WindowAPI.holdSeconds）
    func events(after: Int, instance: String?) async throws(Unreachable) -> WindowAPI.Events {
        var path = WindowAPI.events + "?after=\(after)"
        if let instance { path += "&instance=\(instance.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? instance)" }
        let reply = try await send("GET", path)
        guard reply.status == 200, let events = try? WindowAPI.decoder.decode(WindowAPI.Events.self, from: reply.body) else {
            throw Unreachable(description: "后台版本不兼容（\(reply.status)），请更新 himind")
        }
        return events
    }

    /// 问后台还在不在（AgentPulse，待定 33）：status 要过资料库那一关，等 patience 秒还没回话算卡住；连不上算没开。
    /// 问到一半电脑睡了（合上盖子）的，醒来时也是没等到，这一回不算数：两种钟走的差了一截就是睡过。
    /// 电脑太忙时慢在窗口这边（待定 207）：这一问迟迟没发出去的，后台根本没收到，不算数，发出去以后至少等满一半才算它不回话；
    /// 后台已经回了话、窗口还没来得及看就到了时限的，算回话了（2026-12-23 00:12，回话 0.15 秒就到了，5 秒后还是报了超时）
    func pulse(patience: TimeInterval) async -> AgentPulse.Answer {
        var request = URLRequest(url: base.appending(path: String(AgentStatus.path.dropFirst())))
        request.timeoutInterval = patience
        let wall = ContinuousClock.now, awake = SuspendingClock.now
        let sent = SentClock()
        do {
            let (data, response) = try await session.data(for: request, delegate: sent)
            guard (response as? HTTPURLResponse)?.statusCode == 200 else { return .alive(pid: nil) }
            return .alive(pid: (try? JSONDecoder().decode(AgentStatus.self, from: data))?.pid)
        } catch let error as URLError where error.code == .timedOut {
            if sent.answered { return .alive(pid: nil) }
            let slept = (ContinuousClock.now - wall) - (SuspendingClock.now - awake) > .seconds(1)
            return slept || !sent.waited(patience / 2) ? .unsure : .noAnswer
        } catch {
            return .unreachable
        }
    }

    @MainActor
    func buildState() async throws -> AgentLifecycle.State {
        let reply: Reply
        do { reply = try await send("GET", AgentStatus.path) } catch { return .offline }
        if reply.status == 404 { return .legacy }
        guard reply.status == 200 else { throw Unreachable(description: "后台状态读取失败（\(reply.status)）") }
        guard let status = try? JSONDecoder().decode(AgentStatus.self, from: reply.body) else { return .legacy }
        return .build(status.build)
    }
}
