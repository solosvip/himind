import Foundation
import Shared

// 手机的两种入口（快捷指令 PhoneInbox、Telegram TelegramBot）都调用这里：只交链接；取回的数据继续交同一套 Library.collect 和 Downloads。
// 拿得全（XLinkClient 拿到整串和第一页评论）才存进 X 的列表；拿不全的不存，进收件箱，在 Chrome 里打开再存（公众号这条线第 17 张）。
struct XLinkCollector: Sendable {
    let library: Library
    let downloads: Downloads
    let client: XLinkClient
    let waiting: WaitingLinks
    /// 已经存着的推文里，缺了地址的视频补上
    let videos: XVideoFiller

    init(library: Library, downloads: Downloads, client: XLinkClient, waiting: WaitingLinks) {
        (self.library, self.downloads, self.client, self.waiting) = (library, downloads, client, waiting)
        videos = XVideoFiller(library: library, downloads: downloads, client: client)
    }

    enum Outcome: Equatable, Sendable {
        /// 存下了，或者早就存过（插件那边的说法）
        case saved(PluginProtocol.Status)
        /// 拿不全，没存，在收件箱里等着
        case waiting
    }

    func collect(_ url: String, via: PhoneAPI.Via) async throws -> Outcome {
        let link = try XLink(url)
        let snapshot = try await library.snapshot(source: .x, member: link.id)
        // 存过、只是后面几页评论上回没拿到的：再拿一回，拿到了补上
        let retry = snapshot.rawData?["completion_errors"].array?.isEmpty == false
        if !retry, try await library.hasContent(source: .x, member: link.id) { return .saved(.alreadyCollected) }
        guard case var .success(capture) = await client.capture(link) else {
            if retry { return .saved(.alreadyCollected) }
            // 等的那会儿插件已经存好了的，名单那边认得出存过，不进收件箱
            let added = try await waiting.record([.x(link)], via: via)
            return added == [.saved] ? .saved(.alreadyCollected) : .waiting
        }
        if retry { capture.action = .refresh }
        try Task.checkCancellation()
        let status = try await library.collect(capture, ifUnchanged: snapshot)
        if status != .alreadyCollected { await downloads.kick() }
        await waiting.saved(capture)
        return .saved(status)
    }
}
