import Foundation
import Shared

// 浏览器插件和后台之间的约定。唯一来源是 浏览器插件/通用/协议.js，这里照抄；
// 两边对不对得上由 PluginProtocolTests 核对（它直接读 协议.js）。
enum PluginProtocol {
    /// 第 2 版（2026-12-03，公众号这条线第 01 张）：各来源的原始数据放进 raw，收藏的种类加「文章」。
    /// 第 1 版的推文请求照收（current 读成第 2 版的样子），旧插件还没更新时照样存得进来
    static let version: Int64 = 2
    /// 一次收件请求体的上限，超过的拒收
    static let maxBodyBytes = 16 * 1024 * 1024
    /// 一页的原版（Path.page）最多多大，别的接口照上面那个数
    static let maxPageBytes = 60 * 1024 * 1024

    enum Path {
        static let collect = "/v1/collect"
        static let collected = "/v1/collected"
        /// 哪些来源自动保存（公众号这条线第 05 张，设置「收集」页的开关）：回 {"status": "ok", "auto_save": {来源: 开没开}}，现在只有公众号
        static let autoSave = "/v1/autosave"
        /// 撤销刚自动存下的那一条（公众号这条线第 06 张）：收件回话里的 undo 凭证换这一条进废纸篓，只收插件发来的
        static let uncollect = "/v1/uncollect"
        /// 插件报到（插件跟着himind走第 02 张）：装上、Chrome 启动、之后每两分钟说一声自己在、是哪一版（Hello）；
        /// 回 {"status": "ok", "plugin": 应用里那份的版本}（没打包的不带 plugin），插件照它看自己要不要更新（第 03 张）。只收插件发来的
        static let hello = "/v1/hello"
        /// 普通网页的原版（网页这条线第 03 张，PagePackRoutes）：正文存好以后接着交，正文是 Chrome 的整页打包，不是 JSON。只收插件发来的
        static let page = "/v1/page"
        /// 会动的网页的源代码（网页这条线第 09 张，LivePageRoutes）：原版交完以后接着交，拼法见 LivePack，不是 JSON。只收插件发来的
        static let live = LiveAddress.prefix
        /// 正文是一整个网页的那两样：多大照 maxPageBytes，别的照 maxBodyBytes
        static let heavy: Set<String> = [page, live]
        /// 普通网页的小圆钮（网页这条线第 04 张）：hide 是用户刚在网页上右键关掉的网站（没有就空着）；
        /// 回 {"status": "ok", "on": 整个出不出现, "hidden": [关了的网站]}。恢复、总开关只在 himind 的设置里。只收插件发来的
        static let webDot = "/v1/dot"
    }

    /// 报到时插件说的：自己是哪一版（plugin）；stuck：为了 himind 带的新版重新加载过，读到的还是旧的
    /// （插件不是从 himind 的文件夹装的，插件跟着himind走第 03 张），设置页照它请用户重新安装
    struct Hello: Equatable, Sendable {
        let plugin: String
        let stuck: Bool

        /// 报到的请求体：不是合法的 JSON、没说版本、版本写法不对的是 nil
        init?(_ data: Data) {
            let body = try? JSONValue.parse(data)
            guard let plugin = PluginProtocol.pluginVersion(body?["plugin"].string) else { return nil }
            self.plugin = plugin
            stuck = body?["stuck"] == .bool(true)
        }
    }

    /// 插件报的版本认不认：Chrome 认的写法，1 到 4 段数字、点隔开（manifest 的 version）；不认的是 nil
    static func pluginVersion(_ text: String?) -> String? {
        guard let text, text.count <= 32, text.wholeMatch(of: /\d{1,9}(\.\d{1,9}){0,3}/) != nil else { return nil }
        return text
    }

    /// 一条收藏是什么：推文（X 的一整个对话）、文章（公众号等）、笔记（小红书，小红书这条线第 02 张）、视频（抖音，抖音这条线第 02 张）、
    /// 帖子（Reddit，Reddit这条线第 02 张）
    enum Kind: String, Sendable, CaseIterable {
        case tweet
        case article
        case note
        case video
        case post
        case project
    }

    enum Action: String, Sendable {
        case save
        case refresh  // 用户点了已存过的（蓝勾）：用这次页面上加载到的内容更新
    }

    enum Status: String, Sendable {
        case accepted
        case alreadyCollected = "already_collected"
        case updated
        case restored  // 在废纸篓里的再存一次：从废纸篓放回来（第 15 张工单）
        case rejected
    }
}

extension PluginProtocol {
    /// 请求体读成当前这一版的样子；版本认不得的拒收。
    /// 第 1 版只有 X、对话编号和推文放在最外层：挪进 raw、种类记成推文，和第 2 版一样交给 X 的适配器（查哪些收过的请求只改版本号）
    static func current(_ body: JSONValue) throws(Rejection) -> JSONValue {
        let mismatch = Rejection.badRequest("插件与 himind 的版本不匹配，请将两者更新到最新版本")
        guard case .object(var fields) = body, let given = body["version"].int, (1...version).contains(given) else { throw mismatch }
        guard given == 1 else { return body }
        guard body["source"].string == Source.x.id else { throw mismatch }
        let raw = ["conversation_id", "tweets"].reduce(into: [String: JSONValue]()) { raw, key in raw[key] = fields.removeValue(forKey: key) }
        if !raw.isEmpty { fields["raw"] = .object(raw) }
        if case .object(var root)? = fields["root"] {
            root["kind"] = .string(Kind.tweet.rawValue)
            fields["root"] = .object(root)
        }
        fields["version"] = .int(version)
        return .object(fields)
    }
}

/// 拒收：message 会显示在插件的提示条里，所以写给用户看；status 是 HTTP 状态码。
struct Rejection: Error, Equatable {
    let status: Int
    let message: String

    static func badRequest(_ message: String) -> Rejection { Rejection(status: 400, message: message) }
}
