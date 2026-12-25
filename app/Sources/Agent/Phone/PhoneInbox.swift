import Foundation
import Shared

// 收手机发来的（第 1 段第 25 张工单，Shared 的 PhoneAPI）：设置「收集」里打开以后，看着提醒事项里的「himind」列表（PhoneList），
// 里面一有变动就去看，另外隔一会儿也看一眼。有网址的一条，收下就从列表里删掉，不管是什么网站（2026-12-14 用户定「不管分享的是什么，himind 收下了就不用留了」）：
// - X 的推文：交给 XLinkCollector（Telegram 也走它：拿得全就存整串，拿不全的进收件箱，公众号这条线第 17 张）；
// - 公众号的文章、普通网页这些：记进收件箱的名单（WaitingLinks，公众号这条线第 09 张），界面上在收件箱那一页，插件存下那一篇就划掉；
//   普通网页先问跳到哪，跳到支持的网站照那个来源收（网页这条线第 05 张）；
// - GitHub 的项目，哔哩哔哩的视频和动态、专栏，Instagram 的帖子：也记进名单，himind 自己去收
//   （GitHubCollector，GitHub这条线第 05 张；BiliCollector，哔哩哔哩这条线第 10 张；InsCollector，Instagram这条线第 08 张）；
// - 没处点保存的地址（本机和局域网、插件不放小圆钮的网站上不是单条内容的）：悄悄记着（Library.keepLinks），哪儿都不提（2026-12-03 用户定），哪天支持了再存。
// 记的时候出错（资料库写不进去）留着，下一眼再收。一个网址都没有的是用户自己记的，不碰。
// 开没开记在核心库的 settings 表里，关掉再开还在；没开时一眼都不看，也就不会弹窗问能不能读提醒事项。
actor PhoneInbox {
    private let library: Library
    private let collector: XLinkCollector
    private let waiting: WaitingLinks
    private let list: PhoneList
    private let every: Duration
    private var loop: Task<Void, Never>?
    private var state: PhoneAPI.State = .off
    private var message: String?
    private var collected = 0
    private var collectedAt: Date?
    private let qr: String?

    /// every 是没有变动时隔多久也看一眼
    init(library: Library, collector: XLinkCollector, waiting: WaitingLinks, list: PhoneList, every: Duration) {
        self.library = library
        self.collector = collector
        self.waiting = waiting
        self.list = list
        self.every = every
        qr = ShortcutQR.dataURL(PhoneAPI.shortcutLink)
    }

    /// 后台起来时：上次开着就接着看
    func resume() async {
        if (try? await library.phoneInboxOn()) == true { start() }
    }

    func status() -> PhoneAPI.Inbox {
        let on = loop != nil
        return PhoneAPI.Inbox(on: on, state: on ? state : .off, message: on ? message : nil,
                              collected: collected, collectedAt: collectedAt, shortcut: PhoneAPI.shortcutLink, qr: qr)
    }

    /// 打开、关掉；打开时马上看第一眼（不等它看完就回：第一次读提醒事项系统会弹窗问，回话不跟着等）
    func turn(_ on: Bool) async throws -> PhoneAPI.Inbox {
        try await library.setPhoneInboxOn(on)
        if on { start() } else { stop() }
        return status()
    }

    func stop() {
        loop?.cancel()
        loop = nil
        state = .off
        message = nil
    }

    private func start() {
        guard loop == nil else { return }
        state = .checking
        message = nil
        loop = Task { [weak self, list, every] in
            // 变动和到点都按同一个铃，一眼看完才看下一眼；看的时候按了几回也只再看一眼
            let (rings, bell) = AsyncStream.makeStream(of: Void.self, bufferingPolicy: .bufferingNewest(1))
            // 先登记「有变动叫我」再看第一眼：反过来的话，看完、还没登记上的那一下手机正好记了一条，这声就漏了，要等下一个到点
            let changes = list.changes()
            bell.yield()
            await withTaskGroup(of: Void.self) { group in
                group.addTask { for await _ in changes { bell.yield() } }
                group.addTask {
                    while !Task.isCancelled {
                        try? await Task.sleep(for: every)
                        bell.yield()
                    }
                }
                for await _ in rings { await self?.look() }
                group.cancelAll()
            }
        }
    }

    /// 看一眼列表
    private func look() async {
        let entries: [PhoneList.Entry]
        do { entries = try await list.entries() } catch PhoneList.Problem.denied {
            return note(.denied)
        } catch PhoneList.Problem.noICloud {
            return note(.noICloud)
        } catch {
            return note(.failed, "无法读取提醒事项：\(error.localizedDescription)")
        }
        var problem: String?
        for one in entries {
            guard !Task.isCancelled else { return }
            let found = LinkText.find(in: one.text)
            guard !found.isEmpty || !found.other.isEmpty else { continue }
            let links = await waiting.follow(found)
            do {
                // 拿不全进了收件箱的也算收下了：从提醒事项里拿走了，回电脑在收件箱里打开
                for link in links.x { _ = try await collector.collect(link, via: .inbox) }
                _ = try await waiting.record(links.wechat.map(WaitingRecords.Link.wechat), via: .inbox)
                _ = try await waiting.record(xhs: links.xhs, via: .inbox)
                _ = try await waiting.record(douyin: links.douyin, via: .inbox)
                _ = try await waiting.record(reddit: links.reddit, via: .inbox)
                _ = try await waiting.record(youtube: links.youtube, via: .inbox)
                _ = try await waiting.record(github: links.github, via: .inbox)
                _ = try await waiting.record(bili: links.bili, via: .inbox)
                _ = try await waiting.record(ins: links.ins, via: .inbox)
                _ = try await waiting.record(web: links.web, via: .inbox)
                try await library.keepLinks(links.other)
                try await library.setPhoneInboxReceived()
                try await list.remove([one])
                if !links.x.isEmpty {
                    collected += links.x.count
                    collectedAt = library.now()
                }
            } catch {
                AgentLog.write("手机发来的一条没收下：\(error)")
                problem = "有一条未能接收，请稍后再试（详细信息已记录在后台日志中）"
            }
        }
        guard !Task.isCancelled else { return }
        note(problem == nil ? .watching : .failed, problem)
    }

    private func note(_ next: PhoneAPI.State, _ text: String? = nil) {
        guard loop != nil else { return }  // 看的时候被关掉了：照关掉的样子
        state = next
        message = text
    }
}

// 开没开（一项一行记在核心库的 settings 表里）
extension Library {
    private static let phoneInboxKey = "phoneInbox"
    private static let receivedKey = "phoneInboxReceived"

    func phoneInboxOn() throws -> Bool { try database.setting(Self.phoneInboxKey) == "on" }

    func setPhoneInboxOn(_ on: Bool) throws { try database.setSetting(Self.phoneInboxKey, on ? "on" : "off") }

    /// iPhone 发来过没有（「开始使用」清单里「手机收集」照它勾）：收下第一条时记，以后一直算做过
    func phoneInboxReceived() throws -> Bool { try database.setting(Self.receivedKey) != nil }

    func setPhoneInboxReceived() throws {
        if try !phoneInboxReceived() { try database.setSetting(Self.receivedKey, "yes") }
    }
}
