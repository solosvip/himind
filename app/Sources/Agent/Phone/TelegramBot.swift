import Foundation
import Shared

// Telegram 机器人（第 1 段第 26 张工单，Shared 的 TelegramAPI）：用户贴进口令以后，后台一直开着去 Telegram 等新消息（长轮询）。
// 第一个给机器人发话的账号从此认下（贴口令之前攒着的消息不算：贴口令时清掉，防别人抢先发话被认下）；认下的账号发来 X 的推文链接
// 交给 XLinkCollector（和 iPhone 收件箱同一条路：拿得全就存整串，回一句「已存入 himind」；拿不全的进收件箱，回一句回电脑打开就能存，公众号这条线第 17 张）；
// GitHub 的项目、哔哩哔哩的视频和动态、专栏、Instagram 的帖子 himind 自己去收
// （GitHubCollector，GitHub这条线第 05 张；BiliCollector，哔哩哔哩这条线第 10 张；InsCollector，Instagram这条线第 08 张），等一小会儿：收好了、收不到、还排着各回一句；
// 公众号的文章、小红书、抖音、Reddit、YouTube、普通网页的链接记进收件箱的名单（WaitingLinks，公众号这条线第 09 张，后台不去取），
// 回一句回电脑打开就能存；没有存得了的链接回支持哪些；别的账号发的、群里的一律不理也不回。
// 口令在钥匙串（secrets，账户名 TelegramBot.account），不进资料库；机器人的名字、认的账号、读到哪一条（offset）记在核心库的 settings 表里。
// 读到哪一条每处理一条就记下：后台中途退出，下回接着读，收过的那条再收一次也只是「已经存过」。
// Telegram 替机器人留 24 小时没取走的消息：电脑关机超过 24 小时，那期间发的就没了（设置里写着）。
actor TelegramBot {
    static let live = URL(string: "https://api.telegram.org")!
    /// 长轮询一回等多久（秒）：有新消息 Telegram 马上回
    static let pollSeconds = 50
    static let account = "bot"
    /// 一条消息里最多收几个链接（防一大段字里几百个链接一口气去抓）
    static let maxLinks = 20
    /// himind 自己去收的最多等多久再回话：收一个两三秒，排着好多的不让人干等
    static let collectWait: Duration = .seconds(12)

    enum Problem: Error, Equatable {
        case badFormat
        case unauthorized
        case unreachable
        case refused(String)
        /// 钥匙串、资料库写不进去
        case notSaved(String)
    }

    private let library: Library
    private let collector: XLinkCollector
    private let waiting: WaitingLinks
    private let secrets: any AISecrets
    private let client: TelegramClient
    /// 连不上、Telegram 回别的错时隔多久再试
    private let retry: Duration
    private var loop: Task<Void, Never>?
    /// 换口令、断开时加一：上一圈还在等 Telegram 回话，回来发现不是自己这一圈了就不再动任何东西
    private var generation = 0
    private var state: TelegramAPI.State = .off
    private var message: String?
    private var collected = 0
    private var collectedAt: Date?

    init(library: Library, collector: XLinkCollector, waiting: WaitingLinks, secrets: any AISecrets, base: URL,
         network: URLSessionConfiguration, retry: Duration) {
        self.library = library
        self.collector = collector
        self.waiting = waiting
        self.secrets = secrets
        self.retry = retry
        client = TelegramClient(base: base, network: network)
    }

    /// 后台起来时：钥匙串里有口令就接着等消息
    func resume() async {
        guard let token = try? secrets.key(for: Self.account) else { return }
        state = (try? await library.telegramUser()) == nil ? .waiting : .bound
        start(token)
    }

    func status() async -> TelegramAPI.Bot {
        let saved = try? await library.telegram()
        return TelegramAPI.Bot(state: state, bot: state == .off ? nil : saved?.bot, user: saved?.userName, collected: collected,
                               collectedAt: collectedAt, message: state == .failed ? message : nil)
    }

    /// 贴口令：先看写法，再问 Telegram 是哪个机器人；对了清掉之前攒着的消息、存进钥匙串，等用户发第一句话
    func connect(_ token: String) async throws(Problem) -> TelegramAPI.Bot {
        let token = token.trimmingCharacters(in: .whitespacesAndNewlines)
        guard token.wholeMatch(of: /[0-9]{5,16}:[A-Za-z0-9_-]{30,64}/) != nil else { throw .badFormat }
        let name: String
        do throws(TelegramClient.Failure) {
            let me = try await client.call(token, "getMe")
            guard let username = me["username"].string, !username.isEmpty else { throw TelegramClient.Failure.refused("getMe 未返回机器人的名称") }
            name = username
            // 清掉贴口令之前攒着的消息（也撤掉机器人可能设过的网络钩子，不然 getUpdates 用不了）
            _ = try await client.call(token, "deleteWebhook", .object(["drop_pending_updates": .bool(true)]))
        } catch {
            switch error {
            case .unauthorized: throw .unauthorized
            case .unreachable: throw .unreachable
            case .refused(let said): throw .refused(said)
            }
        }
        stop()
        do {
            try secrets.setKey(token, for: Self.account)
            try await library.setTelegram(TelegramSaved(bot: name, offset: 0))
        } catch {
            AgentLog.write("存 Telegram 机器人的口令出错：\(error)")
            throw .notSaved("\(error)")
        }
        collected = 0
        collectedAt = nil
        state = .waiting
        start(token)
        return await status()
    }

    /// 换一个账号：忘掉认的那个，下一个发话的认下（口令不动）
    func rebind() async throws -> TelegramAPI.Bot {
        guard state != .off, var saved = try await library.telegram() else { return await status() }
        saved.userID = nil
        saved.userName = nil
        try await library.setTelegram(saved)
        if state == .bound { state = .waiting }
        return await status()
    }

    /// 断开：不再等消息，口令从钥匙串删掉，认的账号忘掉
    func disconnect() async throws -> TelegramAPI.Bot {
        stop()
        try secrets.removeKey(for: Self.account)
        try await library.setTelegram(nil)
        state = .off
        collected = 0
        collectedAt = nil
        return await status()
    }

    func stop() {
        generation += 1
        loop?.cancel()
        loop = nil
    }

    private func start(_ token: String) {
        stop()
        let mine = generation
        loop = Task {
            while !Task.isCancelled, await poll(token, generation: mine) {}
        }
    }

    /// 等一回消息、处理完；回 false 就不再等（口令不对了、换了一圈）
    private func poll(_ token: String, generation mine: Int) async -> Bool {
        guard mine == generation, let saved = try? await library.telegram() else { return false }
        let updates: JSONValue
        do {
            updates = try await client.call(token, "getUpdates", .object([
                "offset": .int(saved.offset), "timeout": .int(Int64(Self.pollSeconds)), "allowed_updates": .array([.string("message")]),
            ]))
        } catch {
            guard mine == generation else { return false }
            switch error {
            case .unauthorized:
                state = .badToken
                return false
            case .unreachable: state = .unreachable
            case .refused(let said):
                AgentLog.write("Telegram 回了：\(said)")
                state = .failed
                message = said
            }
            try? await Task.sleep(for: retry)
            return mine == generation
        }
        guard mine == generation else { return false }
        state = saved.userID == nil ? .waiting : .bound
        for update in updates.array ?? [] {
            guard mine == generation, let id = update["update_id"].int else { return mine == generation }
            await handle(update["message"], token)
            guard mine == generation, var now = try? await library.telegram() else { return false }
            now.offset = id + 1
            try? await library.setTelegram(now)
        }
        return mine == generation
    }

    private func handle(_ message: JSONValue, _ token: String) async {
        guard message["chat"]["type"].string == "private", let chat = message["chat"]["id"].int, let from = message["from"]["id"].int,
              var saved = try? await library.telegram() else { return }
        var first = false
        if saved.userID == nil {
            saved.userID = from
            saved.userName = Self.name(message["from"])
            try? await library.setTelegram(saved)
            state = .bound
            first = true
        }
        guard saved.userID == from else { return }  // 别的账号：不理也不回
        let links = await waiting.follow(Self.links(message))
        if links.isEmpty {
            await reply(chat, token, first ? TelegramText.bound : Self.isStart(message) ? TelegramText.howTo : TelegramText.unsupported)
            return
        }
        var got = 0, listed = 0
        for link in links.x {
            do {
                if try await collector.collect(link, via: .telegram) == .waiting { listed += 1 } else { got += 1 }
            } catch {
                AgentLog.write("Telegram 发来的链接没收下：\(error)")
            }
        }
        if got + listed > 0 {
            collected += got + listed
            collectedAt = library.now()
        }
        var said: [String] = []
        if got > 0 { said.append(TelegramText.saved(got)) }
        if listed > 0 { said.append(TelegramText.tweetsListed(listed)) }
        if got + listed < links.x.count { said.append(TelegramText.failed(links.x.count - got - listed)) }
        if !links.wechat.isEmpty { said.append(await wechat(links.wechat)) }
        if !links.xhs.isEmpty { said.append(await xhs(links.xhs)) }
        if !links.douyin.isEmpty { said.append(await douyin(links.douyin)) }
        if !links.reddit.isEmpty { said.append(await reddit(links.reddit)) }
        if !links.youtube.isEmpty { said.append(await youtube(links.youtube)) }
        if !links.github.isEmpty { said += await github(links.github) }
        if !links.bili.isEmpty { said += await bili(links.bili) }
        if !links.ins.isEmpty { said += await ins(links.ins) }
        if !links.web.isEmpty { said.append(await web(links.web)) }
        // 几样记进收件箱回的是同一句，只说一遍
        let text = said.reduce(into: [String]()) { if !$0.contains($1) { $0.append($1) } }.joined(separator: "\n")
        await reply(chat, token, first ? TelegramText.bound + "\n" + text : text)
    }

    /// 公众号的记进「还没存的公众号文章」，回一句
    private func wechat(_ links: [WechatLink]) async -> String {
        do {
            let added = try await waiting.record(links.map(WaitingRecords.Link.wechat), via: .telegram)
            return added.allSatisfy { $0 == .saved } ? TelegramText.wechatSaved(links.count) : TelegramText.wechatListed
        } catch {
            AgentLog.write("Telegram 发来的公众号链接没记下：\(error)")
            return TelegramText.failed(links.count)
        }
    }

    /// 小红书的记进收件箱（短链接先问到是哪篇），回一句（小红书这条线第 05 张）
    private func xhs(_ links: [XhsLink]) async -> String {
        do {
            let added = try await waiting.record(xhs: links, via: .telegram)
            return added.allSatisfy { $0 == .saved } ? TelegramText.xhsSaved(links.count) : TelegramText.wechatListed
        } catch {
            AgentLog.write("Telegram 发来的小红书链接没记下：\(error)")
            return TelegramText.failed(links.count)
        }
    }

    /// 抖音的记进收件箱（短链接先问到是哪条），回一句（抖音这条线第 05 张）
    private func douyin(_ links: [DouyinLink]) async -> String {
        do {
            let added = try await waiting.record(douyin: links, via: .telegram)
            return added.allSatisfy { $0 == .saved } ? TelegramText.douyinSaved(links.count) : TelegramText.wechatListed
        } catch {
            AgentLog.write("Telegram 发来的抖音链接没记下：\(error)")
            return TelegramText.failed(links.count)
        }
    }

    /// Reddit 的记进收件箱（App 的短链接先问到是哪篇），回一句（Reddit这条线第 06 张）
    private func reddit(_ links: [RedditLink]) async -> String {
        do {
            let added = try await waiting.record(reddit: links, via: .telegram)
            return added.allSatisfy { $0 == .saved } ? TelegramText.redditSaved(links.count) : TelegramText.wechatListed
        } catch {
            AgentLog.write("Telegram 发来的 Reddit 链接没记下：\(error)")
            return TelegramText.failed(links.count)
        }
    }

    /// YouTube 的记进收件箱，回一句（YouTube这条线第 07 张）
    private func youtube(_ links: [YouTubeLink]) async -> String {
        do {
            let added = try await waiting.record(youtube: links, via: .telegram)
            return added.allSatisfy { $0 == .saved } ? TelegramText.youtubeSaved(links.count) : TelegramText.wechatListed
        } catch {
            AgentLog.write("Telegram 发来的 YouTube 链接没记下：\(error)")
            return TelegramText.failed(links.count)
        }
    }

    /// GitHub 的项目自己去收，几种结果各回一句
    private func github(_ links: [GitHubLink]) async -> [String] {
        do {
            return TelegramText.collected(try await waiting.collect(github: links, via: .telegram, within: Self.collectWait), .gitHub)
        } catch {
            AgentLog.write("Telegram 发来的 GitHub 项目没记下：\(error)")
            return [TelegramText.failed(links.count)]
        }
    }

    /// 哔哩哔哩的也自己去收，和 GitHub 一样回（哔哩哔哩这条线第 10 张）
    private func bili(_ links: [BiliLink]) async -> [String] {
        let videos = links.allSatisfy { if case .video = $0.kind { true } else { false } }
        do {
            return TelegramText.collected(try await waiting.collect(bili: links, via: .telegram, within: Self.collectWait), videos ? .biliVideo : .bili)
        } catch {
            AgentLog.write("Telegram 发来的哔哩哔哩链接没记下：\(error)")
            return [TelegramText.failed(links.count)]
        }
    }

    /// Instagram 的也自己去收（Instagram这条线第 08 张）
    private func ins(_ links: [InsLink]) async -> [String] {
        do {
            return TelegramText.collected(try await waiting.collect(ins: links, via: .telegram, within: Self.collectWait),
                                          links.allSatisfy(\.isReel) ? .insReel : .ins)
        } catch {
            AgentLog.write("Telegram 发来的 Instagram 链接没记下：\(error)")
            return [TelegramText.failed(links.count)]
        }
    }

    /// 普通网页的记进收件箱，回一句（网页这条线第 05 张）
    private func web(_ links: [LinkText.Web]) async -> String {
        do {
            let added = try await waiting.record(web: links, via: .telegram)
            return added.allSatisfy { $0 == .saved } ? TelegramText.webSaved(links.count) : TelegramText.wechatListed
        } catch {
            AgentLog.write("Telegram 发来的网页链接没记下：\(error)")
            return TelegramText.failed(links.count)
        }
    }

    private func reply(_ chat: Int64, _ token: String, _ text: String) async {
        do {
            _ = try await client.call(token, "sendMessage", .object(["chat_id": .int(chat), "text": .string(text)]))
        } catch {
            AgentLog.write("回 Telegram 消息没发出去：\(error)")
        }
    }

    /// 发话的人怎么称呼：有用户名写 @用户名，没有写名字
    static func name(_ from: JSONValue) -> String {
        if let username = from["username"].string, !username.isEmpty { return "@" + username }
        return [from["first_name"].string, from["last_name"].string].compactMap { $0 }.joined(separator: " ")
    }

    static func isStart(_ message: JSONValue) -> Bool { message["text"].string?.hasPrefix("/start") == true }

    /// 一条消息里的 X 推文链接、公众号文章链接、小红书笔记链接、抖音视频链接、Reddit 帖子链接、YouTube 视频链接、GitHub 项目链接、哔哩哔哩链接、Instagram 链接和普通网页链接：字里的、图片说明里的，还有藏在字后面的链接（text_link）
    static func links(_ message: JSONValue) -> LinkText.Found {
        var found = LinkText.Found()
        let hidden = ((message["entities"].array ?? []) + (message["caption_entities"].array ?? [])).compactMap { $0["url"].string }
        for text in [message["text"].string, message["caption"].string].compactMap({ $0 }) + hidden { found.add(LinkText.find(in: text)) }
        return found.prefix(maxLinks)
    }
}

/// 机器人回的话
enum TelegramText {
    static let unsupported = "这里面没有能保存的链接。推文、公众号文章、小红书笔记、抖音视频、Reddit 帖子、YouTube 视频、"
        + "哔哩哔哩视频和动态、Instagram 帖子、GitHub 项目和网页都可以发：" + ways
    /// 公众号的文章、小红书的笔记、抖音的视频、Reddit 的帖子、YouTube 的视频、普通网页记进了收件箱（后台不去取，回电脑以后在 Chrome 里打开、插件存下）
    static let wechatListed = "收到了，回电脑在 himind 里打开就能存"
    /// 推文拿不全、进了收件箱（公众号这条线第 17 张）
    static func tweetsListed(_ count: Int) -> String {
        (count == 1 ? "这条推文" : "有 \(count) 条推文") + "暂时拿不全，已放进收件箱，回电脑在 himind 里打开就能存"
    }
    static func wechatSaved(_ count: Int) -> String { count == 1 ? "这篇公众号文章已经存过了" : "这几篇公众号文章都已经存过了" }
    static func xhsSaved(_ count: Int) -> String { count == 1 ? "这篇小红书笔记已经存过了" : "这几篇小红书笔记都已经存过了" }
    static func douyinSaved(_ count: Int) -> String { count == 1 ? "这条抖音视频已经存过了" : "这几条抖音视频都已经存过了" }
    static func redditSaved(_ count: Int) -> String { count == 1 ? "这篇 Reddit 帖子已经存过了" : "这几篇 Reddit 帖子都已经存过了" }
    static func youtubeSaved(_ count: Int) -> String { count == 1 ? "这个 YouTube 视频已经存过了" : "这几个 YouTube 视频都已经存过了" }
    static func webSaved(_ count: Int) -> String { count == 1 ? "这个网页已经存过了" : "这几个网页都已经存过了" }
    /// himind 自己去收的叫什么、论什么数
    struct Kind {
        let name: String
        let unit: String
        static let gitHub = Kind(name: " GitHub 项目", unit: "个"), biliVideo = Kind(name: "哔哩哔哩视频", unit: "个"), bili = Kind(name: "哔哩哔哩内容", unit: "条")
        static let ins = Kind(name: " Instagram 帖子", unit: "条"), insReel = Kind(name: " Instagram 短视频", unit: "条")
    }

    /// himind 自己去收的：收好几个、早就存过几个、没收成几个、还排着几个，有的才说
    static func collected(_ outcomes: [CollectQueue.Outcome], _ kind: Kind) -> [String] {
        let one = "这\(kind.unit)\(kind.name)"
        func some(_ count: Int) -> String { "\(count) \(kind.unit)\(kind.name)" }
        let old = outcomes.filter { $0 == .saved(.alreadyCollected) }.count, waiting = outcomes.filter { $0 == .waiting }.count
        let failed = outcomes.compactMap { if case .failed(let why) = $0 { why } else { nil } }
        let new = outcomes.count - old - waiting - failed.count
        var said: [String] = []
        if new > 0 { said.append((new == 1 ? kind.name.trimmingCharacters(in: .whitespaces) : some(new)) + "已存入 himind") }
        if old > 0 { said.append((old == 1 ? one : some(old)) + "已经存过了") }
        if waiting > 0 { said.append((waiting == 1 ? one : some(waiting)) + "正在排队，himind 会自动收取，进度在收件箱里") }
        if failed.count == 1 { said.append("\(one)未能收取：\(failed[0])。已放进收件箱") }
        if failed.count > 1 { said.append("\(some(failed.count))未能收取，已放进收件箱，原因写在里面") }
        return said
    }
    /// 几种怎么发过来
    private static let ways = "在 X 中点分享，选择 Telegram 发送给我；公众号文章在微信里点右上角「复制链接」后发给我；"
        + "小红书笔记、抖音视频、Reddit 帖子、YouTube 视频、哔哩哔哩视频和动态、Instagram 帖子在 App 里点分享，"
        + "选「复制链接」后发给我；"
        + "GitHub 项目和网页在浏览器里点分享，选择 Telegram，或者拷贝链接发给我。"
    static let howTo = "在 X 中点推文的分享，选择 Telegram 发送给我，即可存入 himind；GitHub 项目、哔哩哔哩视频和动态、Instagram 帖子的链接发给我，"
        + "也会自动存入；"
        + "别的链接发给我以后，回电脑在 himind 里打开就能存："
        + "公众号文章在微信里点右上角「复制链接」，小红书笔记、抖音视频、Reddit 帖子和 YouTube 视频在 App 里点分享选「复制链接」，"
        + "网页在浏览器里点分享，选择 Telegram 或拷贝链接。"
    static let bound = "已连接 himind，仅接收此账号发送的内容。" + howTo
    static func saved(_ count: Int) -> String { count == 1 ? "已存入 himind" : "已存入 himind：\(count) 条" }
    static func failed(_ count: Int) -> String { "有 \(count) 条保存失败，请稍后重新发送" }
}

// 机器人的名字、认的账号、读到哪一条（一项 JSON 记在核心库的 settings 表里，跟着资料库备份走；口令不在这里，在钥匙串）
struct TelegramSaved: Codable, Equatable {
    var bot: String
    var userID: Int64?
    var userName: String?
    var offset: Int64

    init(bot: String, userID: Int64? = nil, userName: String? = nil, offset: Int64) {
        self.bot = bot
        self.userID = userID
        self.userName = userName
        self.offset = offset
    }
}

extension Library {
    private static let telegramKey = "telegram"

    func telegram() throws -> TelegramSaved? {
        guard let text = try database.setting(Self.telegramKey), !text.isEmpty else { return nil }
        return try JSONDecoder().decode(TelegramSaved.self, from: Data(text.utf8))
    }

    /// nil 是断开了：记成空的
    func setTelegram(_ saved: TelegramSaved?) throws {
        try database.setSetting(Self.telegramKey, try saved.map { String(decoding: try JSONEncoder().encode($0), as: UTF8.self) } ?? "")
    }

    func telegramUser() throws -> Int64? { try telegram()?.userID }
}
