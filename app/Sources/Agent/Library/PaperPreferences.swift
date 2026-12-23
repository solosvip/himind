import Foundation
import Shared

// 设置「外观」那一页存的（第 1 段第 37 张工单，Shared 的 SettingsAPI）：窗口铺哪种纸、每种纸调到的不透明度，公众号列表怎么排。
// 一项一行记在核心库的 settings 表里，关掉再开还在。
// 以前还有一项「菜单栏图标显示不显示」（settings 表里的 menuBarIcon 那一行）：待定 33 去掉了菜单栏图标，那一行留着不用（只增不删）。
// 纸有哪几种是网页那份名单的事，这里只照原样记（写法不对的在 SettingsRoutes 就拒收了）；记着的读不懂就当没调过。
extension Library {
    private static let paperKey = "paper"
    private static let paperAlphaKey = "paper_alpha"
    private static let wechatLookKey = "wechat_look"

    func paper() throws -> String {
        try database.setting(Self.paperKey).flatMap { SettingsAPI.isPaperName($0) ? $0 : nil } ?? SettingsAPI.defaultPaper
    }

    func setPaper(_ name: String) throws { try database.setSetting(Self.paperKey, name) }

    /// 公众号列表怎么排（2026-12-05）：记着的读不懂就当一行一篇
    func wechatLook() throws -> String {
        try database.setting(Self.wechatLookKey).flatMap { SettingsAPI.wechatLooks.contains($0) ? $0 : nil } ?? SettingsAPI.defaultWechatLook
    }

    func setWechatLook(_ look: String) throws { try database.setSetting(Self.wechatLookKey, look) }

    func paperAlphas() throws -> [String: Int] {
        guard let text = try database.setting(Self.paperAlphaKey),
              let saved = try? JSONDecoder().decode([String: Int].self, from: Data(text.utf8)) else { return [:] }
        return saved.filter { SettingsAPI.isPaperName($0.key) && SettingsAPI.paperAlphas.contains($0.value) }
    }

    /// 这回调了的几种纸合进记着的，别的纸不动
    func mergePaperAlphas(_ tuned: [String: Int]) throws {
        let merged = try paperAlphas().merging(tuned) { _, new in new }
        let text = String(decoding: try JSONEncoder.sorted.encode(merged), as: UTF8.self)
        try database.setSetting(Self.paperAlphaKey, text)
    }
}

private extension JSONEncoder {
    /// 名字排好序写，核心库里那一行每回写出来一样
    static var sorted: JSONEncoder {
        let encoder = JSONEncoder()
        encoder.outputFormatting = .sortedKeys
        return encoder
    }
}
