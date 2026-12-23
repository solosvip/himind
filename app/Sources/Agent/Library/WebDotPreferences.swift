import Foundation
import Shared

// 普通网页右下角的小圆钮（网页这条线第 04 张）：整个出不出现、在哪些网站上关了。记在核心库 settings 表里，跟着备份走。
// 关是在网页上右键关的（插件经 /v1/dot 交来），恢复和总开关在设置「收集」页；插件自己记一份，himind 没开时照那一份走。
extension Library {
    private static let webDotKey = "web_dot"
    private static let webDotHiddenKey = "web_dot_hidden"

    /// 没有这一行、读不懂的当出现着
    func webDot() throws -> Bool {
        try database.setting(Self.webDotKey) != "0"
    }

    func setWebDot(_ on: Bool) throws {
        try database.setSetting(Self.webDotKey, on ? "1" : "0")
    }

    /// 关了的网站，后关的在前
    func webDotHidden() throws -> [String] {
        guard let text = try database.setting(Self.webDotHiddenKey) else { return [] }
        return (try? JSONDecoder().decode([String].self, from: Data(text.utf8))) ?? []
    }

    /// 在这几个网站上关掉；早就关了的不动
    func hideWebDot(on sites: [String]) throws {
        let hidden = try webDotHidden()
        var fresh: [String] = []
        for site in sites where !hidden.contains(site) && !fresh.contains(site) { fresh.append(site) }
        if !fresh.isEmpty { try writeHidden(fresh.reversed() + hidden) }
    }

    func restoreWebDot(on site: String) throws {
        let hidden = try webDotHidden()
        if hidden.contains(site) { try writeHidden(hidden.filter { $0 != site }) }
    }

    /// 写成一个域名的样子（可以带端口）：小写、没有空格和斜杠
    static func isSite(_ text: String) -> Bool {
        (1...260).contains(text.count) && text == text.lowercased() && !text.contains { $0.isWhitespace || "/\\\"<>".contains($0) }
    }

    private func writeHidden(_ sites: [String]) throws {
        try database.setSetting(Self.webDotHiddenKey, String(decoding: try JSONEncoder().encode(sites), as: UTF8.self))
    }
}
