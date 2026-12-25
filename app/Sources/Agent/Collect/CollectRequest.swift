import Foundation

/// 插件交来的一次收件（浏览器插件/通用/协议.js 的 makeCollect），读出各来源一样的外壳；raw 是这个来源自己的原始数据，
/// 由它的适配器读（X 是对话编号和页面上加载到的推文）。旧版的请求先由 PluginProtocol.current 读成当前这一版
struct CollectRequest: Sendable {
    let kind: PluginProtocol.Kind
    var action: PluginProtocol.Action = .save
    /// 这条收藏在平台上的编号（X 是对话第一条推文的编号）；没写是空的，适配器说缺了什么
    let rootId: String
    var rootURL = ""
    var pageURL = ""
    var capturedAt = ""
    let raw: JSONValue
    /// 哔哩哔哩这一集的播放地址（哔哩哔哩这条线第 06 张）：两小时就失效、里面有账号，单独一格交，只进内存（BiliPlays），不进原始数据
    var play: JSONValue = .null

    /// 照当前这一版的请求体读（版本、来源已经核对过）：没写收的是哪种（推文、文章、笔记、视频、项目……）、是保存还是重新抓取的拒收
    init(body: JSONValue) throws(Rejection) {
        guard let kind = body["root"]["kind"].string.flatMap(PluginProtocol.Kind.init(rawValue:)) else {
            throw .badRequest("收件请求里没写收的是哪种内容（推文、文章、笔记、视频还是项目）")
        }
        guard let action = body["action"].string.flatMap(PluginProtocol.Action.init(rawValue:)) else {
            throw .badRequest("收件请求里没写是保存还是重新抓取")
        }
        self.kind = kind
        self.action = action
        rootId = body["root"]["id"].string ?? ""
        rootURL = body["root"]["url"].string ?? ""
        pageURL = body["page_url"].string ?? ""
        capturedAt = body["captured_at"].string ?? ""
        raw = body["raw"]
        play = body["play"]
    }

    init(kind: PluginProtocol.Kind, action: PluginProtocol.Action = .save, rootId: String, rootURL: String = "", pageURL: String = "",
         capturedAt: String = "", raw: JSONValue) {
        self.kind = kind
        self.action = action
        self.rootId = rootId
        self.rootURL = rootURL
        self.pageURL = pageURL
        self.capturedAt = capturedAt
        self.raw = raw
    }
}
