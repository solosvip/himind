import Foundation

// 缺了地址的视频，himind 自己按推文编号去免费接口再问一回（提示词第 17 张；为什么会缺见 XLostVideos）。不用用户在 Chrome 里一条条重新抓取。
// 一条一条问，隔几秒；没网过一会儿再来；问到了那边也没有的，隔一天再试，三回还没有就算了。
actor XVideoFiller {
    static let gap: TimeInterval = 5, offline: TimeInterval = 900

    private let library: Library
    private let downloads: Downloads
    private let client: XLinkClient
    private lazy var loop = StepLoop { [weak self] in await self?.step() ?? .rest(nil) }

    init(library: Library, downloads: Downloads, client: XLinkClient) {
        self.library = library
        self.downloads = downloads
        self.client = client
    }

    func wake() async { await loop.wake() }
    func stop() async { await loop.stop() }
    /// 等眼下能补的都补完（检查用）
    func idle() async { await loop.idle() }

    private func step() async -> StepLoop.Next {
        do {
            await library.findLostVideos()
            guard !Task.isCancelled, let next = try await library.nextLostVideo() else { return .rest(try await library.lostVideoWait()) }
            var fresh: [JSONValue] = []
            for tweet in next.tweets {
                do { fresh += try await client.tweet(tweet) } catch let failure as XLinkClient.Failure {
                    AgentLog.write("X 的 \(tweet) 缺一段视频，没问到：\(failure.message)")
                }
            }
            guard !Task.isCancelled else { return .rest(nil) }
            if try await library.fillLostVideos(next.item, from: fresh) { await downloads.kick() }
            return .rest(Self.gap)
        } catch {
            if !Task.isCancelled { AgentLog.write("补 X 的视频地址：这一回没问成，过一会儿再来：\(error.localizedDescription)") }
            return .rest(Self.offline)
        }
    }
}
