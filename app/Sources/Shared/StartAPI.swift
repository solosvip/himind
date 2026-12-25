import Foundation

// 「开始使用」清单（第 1 段第 36 张第二件，推特这条线第 22 张定的样子）：第一次打开只问资料库放哪，别的列在侧栏下面的「开始使用」里，
// 做一件打一个勾，不想做的能整张关掉。哪件做没做，后台照资料库里本来就记着的算，不另记：插件来和后台说过话、iPhone 存进来过或 Telegram 配对好了、填过 GitHub 用户名、
// 加过备份的地方、加过 AI 模型、旧推文导完了、语义搜索下好了并开着。关掉记在资料库里（跟着资料库走，换电脑、重装都不再出来）。
// 网页经外框转过来（docs/adr/0007），后台只收不带 Origin 的。网页那边照同一份写（web/src/bridge/lib/startProtocol.ts），样例在 app/Tests/Samples/WindowMessages.json。
public enum StartAPI {
    /// GET 清单现在怎样，回 State；PUT 关掉：正文 {"hidden": true}，回 State
    public static let path = "/v1/start"
    public static let paths: Set<String> = [path]

    /// 清单上的几件，照这个顺序列（后台开机自启在第一屏点「开始使用」时就登记好了：后台不在，清单也读不到，不列）
    public enum Key: String, Codable, Sendable, CaseIterable {
        /// 装浏览器插件：插件来和后台说过话
        case plugin
        /// 手机收集：收件箱开着、iPhone 的快捷指令存进来过（收件箱在「看着」），或者 Telegram 机器人和你配对好了（只填了口令不算）
        case phone
        /// 收藏 GitHub 星标：填过用户名（GitHub这条线第 19 张）
        case github
        /// 备份：加了至少一个备份的地方
        case backup
        /// AI 模型：加了至少一个网上模型，或者有功能分给了本机 AI 工具（翻译、整理转出的文字要用）
        case ai
        /// 导入旧推文：导完了
        case oldTweets = "old_tweets"
        /// 语义搜索：本地模型下好了、开着（下好了又关掉不算）
        case semantic
    }

    public struct Item: Codable, Sendable, Equatable {
        public var key: Key
        public var done: Bool
        public init(key: Key, done: Bool) {
            self.key = key
            self.done = done
        }
    }

    public struct State: Codable, Sendable, Equatable {
        /// 照 Key 的顺序，一件一个
        public var items: [Item]
        /// 用户关掉了清单
        public var hidden: Bool
        public init(items: [Item], hidden: Bool) {
            self.items = items
            self.hidden = hidden
        }
    }

    public struct Change: Codable, Sendable, Equatable {
        public var hidden: Bool
        public init(hidden: Bool) { self.hidden = hidden }
    }
}
