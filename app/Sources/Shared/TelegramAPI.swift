import Foundation

// 手机收集的 Telegram 机器人那一路（第 1 段第 26 张工单，施工地图「手机收集怎么拿到推文」）：
// 用户在 BotFather 那里建一个只给自己用的机器人，把口令贴进设置「收集」；后台问 Telegram 口令对不对，对了存进钥匙串（不写进资料库）。
// 给机器人发第一句话的那个账号，himind 从此只认它；它发来 X 的推文链接，后台收下（拿不到内容标「待补全」）、回一句「已存进 himind」，别的账号发的不理。
// 后台一直开着去 Telegram 等新消息（长轮询）；电脑关机超过 24 小时，那期间的消息 Telegram 就不替机器人留了。国内连 Telegram 要开代理。
// 网页经外框转过来（docs/adr/0007），后台只收不带 Origin 的；口令只往后台送，从不回给网页。样例在 app/Tests/Samples/WindowMessages.json。
public enum TelegramAPI {
    /// GET 机器人现在怎样，回 Bot
    public static let bot = "/v1/phone/telegram"
    /// POST 贴口令：正文 {"token": "…"}。后台先问 Telegram 这个口令对不对，对了存进钥匙串、等用户发第一句话，回 Bot；不对 400 说为什么，连不上 502
    public static let token = "/v1/phone/telegram/token"
    /// POST 换一个账号：忘掉认的那个账号，等下一个给机器人发话的（口令不动）；正文 {}，回 Bot
    public static let rebind = "/v1/phone/telegram/rebind"
    /// POST 断开：钥匙串里的口令删掉、认的账号忘掉，不再去 Telegram 等消息；正文 {}，回 Bot
    public static let remove = "/v1/phone/telegram/remove"
    public static let paths: Set<String> = [bot, token, rebind, remove]

    /// 口令最长多少（BotFather 给的是「数字:四十来个字母数字」）
    public static let maxToken = 200
    /// 在 Telegram 里建机器人的地方
    public static let botFather = "https://t.me/BotFather"

    public enum State: String, Codable, Sendable {
        /// 还没贴口令
        case off
        /// 口令对了，等用户给机器人发第一句话
        case waiting
        /// 认了一个账号，收着
        case bound
        /// 连不上 Telegram（国内要开代理）
        case unreachable
        /// 口令不对了（在 BotFather 那边换过口令、删了机器人）
        case badToken = "bad_token"
        /// Telegram 回了别的错（原话在 message），过一会儿自己再试
        case failed
    }

    public struct Bot: Codable, Sendable, Equatable {
        public var state: State
        /// 机器人的用户名（不带 @）；还没贴口令不写
        public var bot: String?
        /// 认的那个账号：有用户名写 @用户名，没有写名字；还没认不写
        public var user: String?
        /// 后台这回开起来以后收下了几条，上次收下是什么时候（还没收过不写）
        public var collected: Int
        public var collectedAt: Date?
        /// failed 时 Telegram 的原话
        public var message: String?

        public init(state: State, bot: String? = nil, user: String? = nil, collected: Int = 0, collectedAt: Date? = nil, message: String? = nil) {
            self.state = state
            self.bot = bot
            self.user = user
            self.collected = collected
            self.collectedAt = collectedAt
            self.message = message
        }
    }
}
