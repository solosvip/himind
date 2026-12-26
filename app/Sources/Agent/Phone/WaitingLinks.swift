import Foundation
import Shared

// 收件箱（公众号这条线第 09、17 张）：手机发来、要在 Chrome 里打开才存得了的链接——收件箱里的小文件（PhoneInbox）、Telegram 的消息（TelegramBot）——
// 记进这份名单：公众号的文章、小红书的笔记、抖音的视频、Reddit 的帖子、YouTube 的视频、普通网页都进来（himind 自己不去取）；
// GitHub 的项目也先进来，himind 一个一个自己去收（GitHubCollector，GitHub这条线第 05 张），收好就划掉，没收成的写着为什么；
// 哔哩哔哩的视频、动态、专栏（BiliCollector，哔哩哔哩这条线第 10 张），Instagram 的公开帖子（InsCollector，Instagram这条线第 08 张）一样自己去收；
// X 的推文只有 himind 拿不全的进来（XLinkCollector）。
// 插件存下那一条（PluginRoutes 存下以后叫 collected），或者问「存过没有」时这一条早就存下了（叫 seen），就划掉。
// 名单记在核心库（WaitingRecords），界面上是侧栏齿轮右边的收件箱那一页（PhoneAPI.waiting），用户能把哪一条移出去、撤销放回来。
struct WaitingLinks: Sendable {
    let library: Library
    /// 小红书、抖音、Reddit、Instagram 的短链接、普通网页的地址问它跳到哪（小红书这条线、抖音这条线第 05 张，Reddit这条线第 06 张，网页这条线第 05 张）
    var short = ShortLinks()
    /// 自己去收 GitHub 项目的那件活（检查里只看名单的不给）
    var github: GitHubCollector?
    /// 自己去收哔哩哔哩的那件活
    var bili: BiliCollector?
    /// 自己去收 Instagram 的那件活
    var ins: InsCollector?

    /// 收下手机发来的一段字之前：里面的普通网页先问跳到哪，跳到支持的网站的归进那个来源（ShortLinks.follow）
    func follow(_ found: LinkText.Found) async -> LinkText.Found {
        await short.follow(found)
    }

    /// 一起记进名单；回每条怎样（照 links 的顺序）
    func record(_ links: [WaitingRecords.Link], via: PhoneAPI.Via) async throws -> [WaitingRecords.Added] {
        guard !links.isEmpty else { return [] }
        return try await library.addWaiting(links, via: via)
    }

    /// 小红书的笔记链接：短链接先问到是哪篇再记（问不到的照短链接记）
    func record(xhs links: [XhsLink], via: PhoneAPI.Via) async throws -> [WaitingRecords.Added] {
        guard !links.isEmpty else { return [] }
        return try await record(await short.resolve(links).map(WaitingRecords.Link.xhs), via: via)
    }

    /// 抖音的视频链接：短链接先问到是哪条再记（问不到的照短链接记）
    func record(douyin links: [DouyinLink], via: PhoneAPI.Via) async throws -> [WaitingRecords.Added] {
        guard !links.isEmpty else { return [] }
        return try await record(await short.resolve(links).map(WaitingRecords.Link.douyin), via: via)
    }

    /// Reddit 的帖子链接：App 的短链接先问到是哪篇再记（问不到的照短链接记）
    func record(reddit links: [RedditLink], via: PhoneAPI.Via) async throws -> [WaitingRecords.Added] {
        guard !links.isEmpty else { return [] }
        return try await record(await short.resolve(links).map(WaitingRecords.Link.reddit), via: via)
    }

    /// YouTube 的视频链接：链接里都写着视频编号，不用问（YouTube这条线第 07 张）
    func record(youtube links: [YouTubeLink], via: PhoneAPI.Via) async throws -> [WaitingRecords.Added] {
        guard !links.isEmpty else { return [] }
        return try await record(links.map(WaitingRecords.Link.youtube), via: via)
    }

    /// GitHub 的项目：记进名单就去收，不等收完
    func record(github links: [GitHubLink], via: PhoneAPI.Via) async throws -> [WaitingRecords.Added] {
        guard !links.isEmpty else { return [] }
        let added = try await record(links.map(WaitingRecords.Link.github), via: via)
        await github?.wake()
        return added
    }

    /// GitHub 的项目：记进名单、去收，最多等 limit，回每个怎样（照 links 的顺序）
    func collect(github links: [GitHubLink], via: PhoneAPI.Via, within limit: Duration) async throws -> [CollectQueue.Outcome] {
        try await collect(links.map(\.key), links.map(WaitingRecords.Link.github), github, via, limit)
    }

    /// 哔哩哔哩的视频、动态、专栏：和 GitHub 的项目一样
    func record(bili links: [BiliLink], via: PhoneAPI.Via) async throws -> [WaitingRecords.Added] {
        guard !links.isEmpty else { return [] }
        let added = try await record(links.map(WaitingRecords.Link.bili), via: via)
        await bili?.wake()
        return added
    }

    func collect(bili links: [BiliLink], via: PhoneAPI.Via, within limit: Duration) async throws -> [CollectQueue.Outcome] {
        try await collect(links.map(\.key), links.map(WaitingRecords.Link.bili), bili, via, limit)
    }

    /// Instagram 的帖子：分享链接先问到是哪一条，再和 GitHub 的项目一样
    func record(ins links: [InsLink], via: PhoneAPI.Via) async throws -> [WaitingRecords.Added] {
        guard !links.isEmpty else { return [] }
        let added = try await record(await short.resolve(links).map(WaitingRecords.Link.ins), via: via)
        await ins?.wake()
        return added
    }

    func collect(ins links: [InsLink], via: PhoneAPI.Via, within limit: Duration) async throws -> [CollectQueue.Outcome] {
        let known = await short.resolve(links)
        return try await collect(known.map { $0.code ?? $0.url }, known.map(WaitingRecords.Link.ins), ins, via, limit)
    }

    private func collect(_ keys: [String], _ links: [WaitingRecords.Link], _ collector: (any QueuedCollector)?, _ via: PhoneAPI.Via,
                         _ limit: Duration) async throws -> [CollectQueue.Outcome] {
        let added = try await record(links, via: via)
        let going = zip(keys, added).filter { $0.1 != .saved }.map(\.0)
        let outcomes = Dictionary(zip(going, await collector?.collect(going, within: limit) ?? [])) { first, _ in first }
        return zip(keys, added).map { $1 == .saved ? .saved(.alreadyCollected) : outcomes[$0] ?? .waiting }
    }

    /// 用户点了「重试」；回改完的名单
    func retry(_ url: String) async throws -> PhoneAPI.Waiting {
        try await library.setWaitingProblem(url, nil)
        if let link = GitHubLink(url) { try await library.retryStar(link) }
        if BiliLink(url) != nil { await bili?.retry() } else if InsLink(url) != nil { await ins?.retry() } else { await github?.retry() }
        return try await list()
    }

    /// 普通网页的链接（网页这条线第 05 张）：跳到哪已经在 follow 里问过了
    func record(web links: [LinkText.Web], via: PhoneAPI.Via) async throws -> [WaitingRecords.Added] {
        guard !links.isEmpty else { return [] }
        return try await record(links.map(WaitingRecords.Link.web), via: via)
    }

    /// 插件存下了一条收藏（存过的也算：从名单里打开的那一条正好是它），名单里对得上的划掉。出错只记日志，不耽误这次存
    /// - 公众号：长链接按文章编号，短链接按这一页的地址、文章给的链接；
    /// - 推文：整串里哪一条对得上都算（手机发来的可能是串里的一条回复）；
    /// - 小红书、抖音、Reddit、YouTube、Instagram：按笔记编号、作品编号、帖子编号、视频编号（短链接收下时已经问到了是哪条）；
    /// - 网页：认出的那一页对得上，或者发来的那个地址对得上；
    /// - 哔哩哔哩：按 BV 号、动态和专栏的编号（专栏还有老的 cv 号），和插件说的这一页的地址（老地址上的视频动态存的是那条视频）；
    ///   转发的动态没有自己的按钮，当网页存下的也算；
    /// - GitHub 的项目：按「作者/名字」；第 05 张以前手机发来的记的是网页，按项目主页的地址、插件说的这一页的地址
    func collected(_ capture: Capture, _ request: CollectRequest) async {
        switch capture.source {
        // 小绿书存进自己的来源（第 19 张），收件箱里记的还是公众号的链接
        case .wechat, .wechatNote: await crossOff(.wechat, [capture.sourceId], addresses: [request.pageURL, request.rootURL, capture.url])
        case .x: await crossOff(.x, capture.memberIds, addresses: [])
        case .xhs, .douyin, .reddit, .youtube, .ins: await crossOff(capture.source, [capture.sourceId], addresses: [])
        case .bili: await crossOffBili(capture.memberIds, request.pageURL)
        case .web:
            await crossOff(.web, [capture.sourceId] + [request.pageURL].compactMap { WebLink($0)?.key }, addresses: [])
            await crossOffBili([], request.pageURL)
        case .github: await crossOffGitHub(capture.url, request.pageURL)
        default: return
        }
    }

    /// himind 自己拿全存下了一条推文（手机又发来一回，这回拿到了）：收件箱里整串对得上的划掉
    func saved(_ capture: Capture) async {
        guard capture.source == .x else { return }
        await crossOff(.x, capture.memberIds, addresses: [])
    }

    /// 插件问「存过没有」，这几条早就存下了（从名单里打开、自动保存关着只打勾；或者早就存过、手机又发来别的链接）：一样划掉。
    /// 公众号的短链接按插件带来的这一页的地址，只在问的正好是一篇时对（几篇一起问，说不清这一页是哪篇）
    func seen(_ source: Source, articles: [String], pageURL: String?) async {
        switch source {
        case .wechat: for article in articles { await crossOff(.wechat, [article], addresses: articles.count == 1 ? [pageURL ?? ""] : []) }
        case .x, .xhs, .douyin, .reddit, .youtube, .ins: await crossOff(source, articles, addresses: [])
        case .web:
            await crossOff(.web, articles, addresses: [])
            await crossOffBili([], pageURL)
        case .bili: await crossOffBili(articles, pageURL)
        case .github: await crossOffGitHub(pageURL)
        default: return
        }
    }

    /// 这条推文在收件箱里等着（插件打开它时问要不要自动存，第 17 张）。出错当不在，不自动存
    func isWaiting(_ source: Source, _ article: String) async -> Bool {
        (try? await library.isWaiting(source, article)) ?? false
    }

    /// 名单里这几条划掉（公众号的短链接只认 addresses 里对得上的）。出错只记日志，不耽误插件这一回
    private func crossOff(_ source: Source, _ articles: [String], addresses: [String]) async {
        let short = addresses.compactMap(WechatLink.init).filter { $0.article == nil }.map(\.url)
        do { try await library.crossOffWaiting(source, articles: articles, addresses: short) } catch {
            AgentLog.write("\(source.folder) 的收藏存下了，划掉手机发来的链接时出错：\(error)")
        }
    }

    private func crossOffBili(_ articles: [String], _ page: String?) async {
        let keys = articles + [page.flatMap(BiliLink.init)?.key].compactMap { $0 }
        if !keys.isEmpty { await crossOff(.bili, keys, addresses: []) }
    }

    private func crossOffGitHub(_ addresses: String?...) async {
        let links = addresses.compactMap { $0.flatMap(GitHubLink.init) }
        do { try await library.crossOffStars(links) } catch { AgentLog.write("GitHub 的收藏存下了，划掉点过星没收成的时出错：\(error)") }
        await crossOff(.github, links.map(\.key), addresses: [])
        await crossOff(.web, Self.pages(addresses), addresses: [])
    }

    /// 一个 GitHub 项目以前当网页记着的编号：这一页的地址，和去掉尾巴的项目主页
    private static func pages(_ addresses: [String?]) -> [String] {
        addresses.compactMap { $0 }.flatMap { [$0, GitHubLink($0)?.url].compactMap { $0 } }.compactMap { WebLink($0)?.key }
    }

    func list() async throws -> PhoneAPI.Waiting {
        var links: [PhoneAPI.WaitingLink] = []
        for row in try await library.waitingLinks() {
            // 网页写是哪个网站：照认出的那一页（短链接写跳到的网站，不写短链接的域名）
            let site = row.source == Source.web.id ? row.article.flatMap { WebLink("https://" + $0)?.host } : nil
            let fetch: PhoneAPI.Fetch? = switch row.source {
            case Source.github.id: await github?.fetch(row.url, problem: row.problem)
            case Source.bili.id: await bili?.fetch(row.url, problem: row.problem, again: row.problem != BiliCollector.needsChrome)
            case Source.ins.id: await ins?.fetch(row.url, problem: row.problem, again: InsCollector.canRetry(row.problem))
            default: nil
            }
            links.append(.init(source: row.source, url: row.url, receivedAt: row.receivedAt, via: row.via, site: site, fetch: fetch))
        }
        // 跟着 GitHub 星标没收成的（GitHub这条线第 07 张）也列在这里，照没收成的时间插进去；手机也发来过的只列一行
        let sent = Set(links.compactMap { GitHubLink($0.url)?.key })
        for star in try await library.failedStars() where !sent.contains(star.link.key) {
            let fetch = await github?.fetch(star.link.url, problem: star.problem)
            links.append(.init(source: Source.github.id, url: star.link.url, receivedAt: star.at, via: .stars, fetch: fetch))
        }
        return PhoneAPI.Waiting(links: links.sorted { $0.receivedAt > $1.receivedAt })
    }

    /// 移出收件箱、撤销；回改完的名单。名单里没有这一条（刚存好了）也照常回名单
    func setRemoved(_ url: String, _ removed: Bool) async throws -> PhoneAPI.Waiting {
        _ = try await library.setWaitingRemoved(url, removed)
        if let link = GitHubLink(url) { try await library.dropStar(link, removed) }
        // 放回来的可能是 himind 自己去收、还没收的
        if !removed {
            await github?.wake()
            await bili?.wake()
            await ins?.wake()
        }
        return try await list()
    }
}

extension Library {
    func addWaiting(_ links: [WaitingRecords.Link], via: PhoneAPI.Via) throws -> [WaitingRecords.Added] {
        try database.waiting.add(links, via: via, at: now())
    }

    func savedKey(_ link: WaitingRecords.Link) throws -> String? { try database.waiting.key(of: link) }

    func waitingLinks() throws -> [WaitingRecords.Row] { try database.waiting.waiting() }

    func isWaiting(_ source: Source, _ article: String) throws -> Bool { try database.waiting.isWaiting(source: source, article: article) }

    func setWaitingRemoved(_ url: String, _ removed: Bool) throws -> Bool { try database.waiting.setRemoved(url, removed, at: now()) }

    func crossOffWaiting(_ source: Source, articles: [String], addresses: [String]) throws {
        try database.waiting.crossOff(source: source, articles: articles, addresses: addresses, at: now())
    }
}
