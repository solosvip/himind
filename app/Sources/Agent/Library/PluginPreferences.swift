import Foundation
import Shared

// 设置「收集」页存的（Shared 的 SettingsAPI）：公众号自动保存开没开（公众号这条线第 05 张），收件箱里的推文自动保存开没开（第 17 张），
// 小红书自动保存开没开（小红书这条线第 04 张），抖音自动保存开没开（抖音这条线第 04 张），
// Reddit 自动保存开没开（Reddit这条线第 05 张），YouTube 自动保存开没开（YouTube这条线第 06 张），
// 哔哩哔哩自动保存开没开（哔哩哔哩这条线第 10 张），Instagram 自动保存开没开（Instagram这条线第 06 张）。
// 记在核心库 settings 表的一行里，关掉再开还在，跟着备份走；默认关，没有这一行、读不懂的都当关着。
// 插件经本地接口来要（PluginRoutes 的 /v1/autosave），在插件自己那里记一份：himind 没开时照记下的走。
extension Library {
    private static let wechatAutoSaveKey = "wechat_auto_save"
    private static let inboxTweetAutoSaveKey = "inbox_tweet_auto_save"
    private static let xhsAutoSaveKey = "xhs_auto_save"
    private static let douyinAutoSaveKey = "douyin_auto_save"
    private static let redditAutoSaveKey = "reddit_auto_save"
    private static let youtubeAutoSaveKey = "youtube_auto_save"
    private static let biliAutoSaveKey = "bili_auto_save"
    private static let insAutoSaveKey = "ins_auto_save"

    func wechatAutoSave() throws -> Bool {
        try database.setting(Self.wechatAutoSaveKey) == "1"
    }

    func setWechatAutoSave(_ on: Bool) throws {
        try database.setSetting(Self.wechatAutoSaveKey, on ? "1" : "0")
    }

    func inboxTweetAutoSave() throws -> Bool {
        try database.setting(Self.inboxTweetAutoSaveKey) == "1"
    }

    func setInboxTweetAutoSave(_ on: Bool) throws {
        try database.setSetting(Self.inboxTweetAutoSaveKey, on ? "1" : "0")
    }

    func xhsAutoSave() throws -> Bool {
        try database.setting(Self.xhsAutoSaveKey) == "1"
    }

    func setXhsAutoSave(_ on: Bool) throws {
        try database.setSetting(Self.xhsAutoSaveKey, on ? "1" : "0")
    }

    func douyinAutoSave() throws -> Bool {
        try database.setting(Self.douyinAutoSaveKey) == "1"
    }

    func setDouyinAutoSave(_ on: Bool) throws {
        try database.setSetting(Self.douyinAutoSaveKey, on ? "1" : "0")
    }

    func redditAutoSave() throws -> Bool {
        try database.setting(Self.redditAutoSaveKey) == "1"
    }

    func setRedditAutoSave(_ on: Bool) throws {
        try database.setSetting(Self.redditAutoSaveKey, on ? "1" : "0")
    }

    func youtubeAutoSave() throws -> Bool {
        try database.setting(Self.youtubeAutoSaveKey) == "1"
    }

    func setYoutubeAutoSave(_ on: Bool) throws {
        try database.setSetting(Self.youtubeAutoSaveKey, on ? "1" : "0")
    }

    func biliAutoSave() throws -> Bool {
        try database.setting(Self.biliAutoSaveKey) == "1"
    }

    func setBiliAutoSave(_ on: Bool) throws {
        try database.setSetting(Self.biliAutoSaveKey, on ? "1" : "0")
    }

    func insAutoSave() throws -> Bool {
        try database.setting(Self.insAutoSaveKey) == "1"
    }

    func setInsAutoSave(_ on: Bool) throws {
        try database.setSetting(Self.insAutoSaveKey, on ? "1" : "0")
    }
}
