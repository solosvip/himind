import Foundation
import Shared

// 收下一个网址，说清收成了没有（知识库第 07 张：其他 AI 说「把这个链接存进 himind」）。和手机发来的走同一条路：
// X 的推文 XLinkCollector 当场拿；GitHub、哔哩哔哩、Instagram 的 himind 自己去收，最多等一会儿；别的记进收件箱，等用户在 Chrome 里打开。
struct LinkSaver: Sendable {
    enum Outcome: Equatable, Sendable {
        /// 存下了；key 是「来源/平台编号」
        case saved(key: String?)
        /// 早就存过
        case known(key: String?)
        /// 进了收件箱，要在 Chrome 里打开才存得了
        case inbox
        /// himind 自己收着，还没轮到
        case queued
        /// himind 自己去收、没收成，为什么；留在收件箱里
        case failed(String)
        /// 存不了的网址（本机、局域网的，几个不支持的网站）
        case unsupported

        /// 写给 AI 看的一句，它照着跟用户说
        func said() throws(Rejection) -> String {
            func number(_ key: String?) -> String { key.map { "　编号 \($0)" } ?? "" }
            return switch self {
            case .saved(let key): "已存入 himind\(number(key))"
            case .known(let key): "这一条早就存过了，没有重复存\(number(key))"
            case .inbox: "已放进 himind 的收件箱。这个网站要在 Chrome 里打开才存得下来：请用户在 himind 左下角打开收件箱，点它，再保存"
            case .queued: "正在排队，himind 会自己收取，进度在 himind 左下角的收件箱里"
            case .failed(let why): "没有收成：\(why)。已留在 himind 左下角的收件箱里，可以重试"
            case .unsupported: throw .badRequest("himind 存不了这个网址")
            }
        }
    }

    let library: Library
    let collector: XLinkCollector
    let waiting: WaitingLinks
    /// 自己去收的最多等多久再回话
    var patience: Duration = .seconds(20)

    func save(_ url: String, via: PhoneAPI.Via) async throws -> Outcome {
        let found = await waiting.follow(LinkText.one(url))
        if let link = found.x.first {
            let tweet = WaitingRecords.Link.x(try XLink(link))
            return switch try await collector.collect(link, via: via) {
            case .waiting: .inbox
            case .saved(.alreadyCollected): .known(key: try await library.savedKey(tweet))
            case .saved: .saved(key: try await library.savedKey(tweet))
            }
        }
        if let link = found.github.first {
            return try await outcome(await waiting.collect(github: [link], via: via, within: patience), .github(link))
        }
        if let link = found.bili.first { return try await outcome(await waiting.collect(bili: [link], via: via, within: patience), .bili(link)) }
        if let link = await waiting.short.resolve(found.ins).first {
            return try await outcome(await waiting.collect(ins: [link], via: via, within: patience), .ins(link))
        }
        if let link = await waiting.short.resolve(found.xhs).first { return try await list(.xhs(link), via) }
        if let link = await waiting.short.resolve(found.douyin).first { return try await list(.douyin(link), via) }
        if let link = await waiting.short.resolve(found.reddit).first { return try await list(.reddit(link), via) }
        if let link = found.wechat.first { return try await list(.wechat(link), via) }
        if let link = found.youtube.first { return try await list(.youtube(link), via) }
        if let page = found.web.first { return try await list(.web(page), via) }
        return .unsupported
    }

    /// himind 自己去收的那几家
    private func outcome(_ outcomes: [CollectQueue.Outcome], _ link: WaitingRecords.Link) async throws -> Outcome {
        switch outcomes.first {
        case .saved(.alreadyCollected): .known(key: try await library.savedKey(link))
        case .saved: .saved(key: try await library.savedKey(link))
        case .failed(let why): .failed(why)
        case .waiting, nil: .queued
        }
    }

    /// 要在 Chrome 里打开的：记进收件箱
    private func list(_ link: WaitingRecords.Link, _ via: PhoneAPI.Via) async throws -> Outcome {
        try await waiting.record([link], via: via) == [.saved] ? .known(key: try await library.savedKey(link)) : .inbox
    }
}
