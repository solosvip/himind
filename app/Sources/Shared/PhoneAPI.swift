import Foundation

// 手机收集的 iPhone 快捷指令那一路（第 1 段第 25 张工单，施工地图「手机收集怎么拿到推文」）：
// iPhone 上分享菜单里点「存到 himind」，快捷指令只把链接记进提醒事项里的「himind」列表，iCloud 同步到这台 Mac；
// 设置「收集」里打开以后，后台看着这个列表，收下的当场就删：X 的推文收下；公众号的文章进窗口里的收件箱
// （Waiting，在 Chrome 里打开、插件存下以后自己移走，Telegram 发来的也进去）；还不支持的网站悄悄记着，哪儿都不提。
// 网页经外框转过来（docs/adr/0007），后台只收不带 Origin 的。网页那边照同一份格式写（web/src/bridge），样例在 app/Tests/Samples/WindowMessages.json。
public enum PhoneAPI {
    /// GET 收件箱现在怎样，回 Inbox；PUT 打开、关掉：正文 {"on": true}，回 Inbox
    public static let inbox = "/v1/phone/inbox"
    /// GET 收件箱那一页：手机发来、要在 Chrome 里打开才存得了的链接，回 Waiting
    public static let waiting = "/v1/phone/waiting"
    /// POST 移出收件箱、撤销（放回去）：正文 {"url": "…"}，回改完的 Waiting
    public static let removeWaiting = "/v1/phone/waiting/remove"
    public static let restoreWaiting = "/v1/phone/waiting/restore"
    /// POST 没收成的、停着的再试一回（只有 himind 自己去收的有，GitHub这条线第 05 张）：正文 {"url": "…"}，回改完的 Waiting
    public static let retryWaiting = "/v1/phone/waiting/retry"
    /// POST 在窗口里贴的 GitHub 项目网址（GitHub这条线第 12 张）：和手机发来的走同一条队，正文 {"url": "…"}，回改完的 Waiting；不是项目主页的 400
    public static let addWaiting = "/v1/phone/waiting/add"
    /// POST 存一个网址，哪个网站的都行：正文 {"url": "…"}，回 Saved；存不了的 400，没收成的 502（留在收件箱里）
    public static let save = "/v1/phone/save"
    public static let paths: Set<String> = [inbox, waiting, removeWaiting, restoreWaiting, retryWaiting, addWaiting, save]

    /// 提醒事项里放链接的那个列表叫什么：后台建它、看它，快捷指令（工具/做快捷指令.py）往里加
    public static let listName = "himind"

    /// 「存到 himind」快捷指令的 iCloud 链接：iPhone 扫设置里的二维码打开它、点「添加快捷指令」。
    /// 快捷指令由 工具/做快捷指令.py 做出来、用户在快捷指令 App 里拷出 iCloud 链接填在这里；v0.4.477 以前的链接加的存进 iCloud 云盘，himind 不再看那里；没有时是 nil，设置里写还不能扫码添加
    public static let shortcutLink: String? = "https://www.icloud.com/shortcuts/6d77f440510846c6a956a5f49561db5d"

    /// 系统设置 › 隐私与安全性 › 提醒事项（拒绝过时，设置里的按钮叫外框打开它）
    public static let privacySettings = "x-apple.systempreferences:com.apple.preference.security?Privacy_Reminders"

    /// 收件箱现在怎样
    public enum State: String, Codable, Sendable {
        /// 没打开：一眼都不看
        case off
        /// 刚打开，还没看完第一眼（第一次要等用户在系统的弹窗里点允许）
        case checking
        /// 开着，看着列表
        case watching
        /// 这台 Mac 的 iCloud 没打开提醒事项
        case noICloud = "no_icloud"
        /// 系统不让 himind 读提醒事项（拒绝过那个弹窗）
        case denied
        /// 别的出错，原话在 message
        case failed
    }

    public struct Inbox: Codable, Sendable, Equatable {
        public var on: Bool
        public var state: State
        /// failed 时的原话
        public var message: String?
        /// 打开以来收下了几条 X 的链接
        public var collected: Int
        /// 上次收下一条的时间；还没收过不写
        public var collectedAt: Date?
        /// 快捷指令的 iCloud 链接（shortcutLink），和照它画的二维码（PNG 的 data: 地址）；还没有链接时都不写
        public var shortcut: String?
        public var qr: String?

        public init(on: Bool, state: State, message: String? = nil, collected: Int = 0, collectedAt: Date? = nil,
                    shortcut: String? = nil, qr: String? = nil) {
            self.on = on
            self.state = state
            self.message = message
            self.collected = collected
            self.collectedAt = collectedAt
            self.shortcut = shortcut
            self.qr = qr
        }
    }

    /// 收件箱那一页的一条从哪来
    public enum Via: String, Codable, Sendable {
        /// iPhone 快捷指令发来的
        case inbox
        /// 发给 Telegram 机器人的
        case telegram
        /// 跟着 GitHub 星标没收成的（GitHubStarsAPI，GitHub这条线第 07 张）
        case stars
        /// 在窗口里贴的网址（GitHub这条线第 12 张）
        case window
        /// 其他 AI 替用户存的（知识库第 07 张）
        case assistant
        /// himind 自己的助手替用户存的（助手第 15 张）
        case helper
    }

    /// himind 自己去收的一条走到哪了（GitHub这条线第 05 张：GitHub 的项目）
    public struct Fetch: Codable, Sendable, Equatable {
        public enum State: String, Codable, Sendable {
            /// 排着
            case queued
            /// 正在收
            case running
            /// 整队停着，到 until 自己接着
            case paused
            /// 没收成，等用户点「重试」
            case failed
        }

        public var state: State
        /// 为什么停着、为什么没收成
        public var why: String?
        public var until: Date?
        /// 点「重试」有没有用：GitHub 说了等到几点的，提前去也是白去
        public var canRetry: Bool

        public init(state: State, why: String? = nil, until: Date? = nil, canRetry: Bool = false) {
            self.state = state
            self.why = why
            self.until = until
            self.canRetry = canRetry
        }
    }

    /// 收件箱那一页的一条
    public struct WaitingLink: Codable, Sendable, Equatable {
        /// 哪个来源（Source.id）：公众号的文章、X 的推文、小红书的笔记、抖音的视频、Reddit 的帖子、YouTube 的视频、GitHub 的项目、网页
        public var source: String
        /// 在 Chrome 里打开的地址（只留认得出是哪篇、打得开的几项）
        public var url: String
        public var receivedAt: Date
        public var via: Via
        /// 哪个网站（只有网页有：发来的可能是短链接，写的是它跳到的网站）
        public var site: String?
        /// 走到哪了（只有 himind 自己去收的有）
        public var fetch: Fetch?

        public init(source: String, url: String, receivedAt: Date, via: Via, site: String? = nil, fetch: Fetch? = nil) {
            self.source = source
            self.url = url
            self.receivedAt = receivedAt
            self.via = via
            self.site = site
            self.fetch = fetch
        }
    }

    /// 一个网址存成了什么样，写成一句话
    public struct Saved: Codable, Sendable, Equatable {
        public var said: String

        public init(said: String) { self.said = said }
    }

    /// 收件箱那一页，最近收到的在前；存下了的、移出去的不在里面
    public struct Waiting: Codable, Sendable, Equatable {
        public var links: [WaitingLink]

        public init(links: [WaitingLink]) {
            self.links = links
        }
    }
}
