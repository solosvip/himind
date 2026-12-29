import Foundation
import Shared

// 缺了地址的视频（XLostVideos）在资料库这一头：哪几条缺，记在设置里排着；补上了照原始数据重写这一条，用它做的提示词跟着换上视频。
extension Library {
    private struct Lost: Codable {
        var tries = 0
        var after: Date?
    }

    private static let lostVideosKey = "x-lost-videos"
    private static let lostVideosFoundKey = "x-lost-videos-found"
    private static let lostVideoTries = 3

    /// 刚存下、重新抓取的一条：缺就排上
    func noteLostVideos(_ item: Int64, _ source: Source) {
        guard source == .x, (try? lostTweets(item))?.isEmpty == false else { return }
        do {
            try changeLostVideos { $0[item] = Lost() }
            lostVideoBell.ring()
        } catch { AgentLog.write("第 \(item) 条收藏缺一段视频，没排上：\(error)") }
    }

    /// 以前存的翻一遍，只翻一回。一条一条来，中间让别的请求插进来
    func findLostVideos() async {
        do {
            guard try database.setting(Self.lostVideosFoundKey) == nil else { return }
            for item in try database.previews.filmed(source: Source.x.id) {
                guard !Task.isCancelled else { return }
                if try !lostTweets(item).isEmpty { try changeLostVideos { $0[item] = $0[item] ?? Lost() } }
                await Task.yield()
            }
            try database.setSetting(Self.lostVideosFoundKey, "1")
        } catch { AgentLog.write("以前存的推文没翻完有没有缺视频，下次开后台再翻：\(error)") }
    }

    /// 到时候了的头一条，和要去问的是哪几条推文
    func nextLostVideo() throws -> (item: Int64, tweets: [String])? {
        for item in try lostVideos().filter({ ($0.value.after ?? .distantPast) <= now() }).keys.sorted() {
            let tweets = try lostTweets(item)
            if !tweets.isEmpty { return (item, tweets) }
            try changeLostVideos { $0[item] = nil }  // 这会儿已经补上了、删掉了
        }
        return nil
    }

    /// 排着的还要多久才到时候
    func lostVideoWait() throws -> TimeInterval? { try lostVideos().values.compactMap(\.after).min().map { max(1, $0.timeIntervalSince(now())) } }

    /// 照问到的补上，回有没有补上；没补上的隔一天再问，问过几回都没有的不再问
    func fillLostVideos(_ item: Int64, from fresh: [JSONValue]) throws -> Bool {
        var done = false
        if let found = try lostPlace(item), let raw = XLostVideos.filled(found.raw, from: fresh) {
            try rebuild(item: item, source: .x, raw: raw, saved: found.saved, in: found.folder, rule: .init(download: try downloadsMedia(.x)))
            try bringPromptFilms(of: item)
            done = true
        }
        let left = try !lostTweets(item).isEmpty
        try changeLostVideos { list in
            var one = list[item] ?? Lost()
            one.tries += 1
            one.after = now().addingTimeInterval(86400)
            list[item] = left && one.tries < Self.lostVideoTries ? one : nil
        }
        return done
    }

    private func lostTweets(_ item: Int64) throws -> [String] { try lostPlace(item).map { XLostVideos.tweets(in: $0.raw) } ?? [] }

    private func lostPlace(_ id: Int64) throws -> (raw: JSONValue, folder: URL, saved: Date)? {
        guard let item = try database.detailItem(id), !item.needsCompletion else { return nil }
        let folder = root.appending(path: item.folder, directoryHint: .isDirectory)
        return try existingRawData(in: folder).map { ($0, folder, item.savedAt) }
    }

    private func lostVideos() throws -> [Int64: Lost] {
        guard let text = try database.setting(Self.lostVideosKey) else { return [:] }
        return (try? JSONDecoder().decode([Int64: Lost].self, from: Data(text.utf8))) ?? [:]
    }

    private func changeLostVideos(_ change: (inout [Int64: Lost]) -> Void) throws {
        var list = try lostVideos()
        change(&list)
        try database.setSetting(Self.lostVideosKey, String(decoding: try JSONEncoder().encode(list), as: UTF8.self))
    }
}
