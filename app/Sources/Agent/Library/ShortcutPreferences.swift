import Foundation
import Shared

// 设置「快捷键」那一页存的（待定第 40 张，Shared 的 SettingsAPI）：用户改过的快捷键，操作 → 键，没有快捷键的是空字。
// 记在核心库 settings 表的一行里，关掉再开还在，跟着备份走。有哪些操作、默认是什么键是网页那份键表的事，这里只照原样记；
// 记着的读不懂就当一个都没改过。
extension Library {
    private static let shortcutsKey = "shortcuts"

    func shortcuts() throws -> [String: String] {
        guard let text = try database.setting(Self.shortcutsKey),
              let saved = try? JSONDecoder().decode([String: String].self, from: Data(text.utf8)) else { return [:] }
        return SettingsAPI.isShortcuts(saved) ? saved : [:]
    }

    func setShortcuts(_ shortcuts: [String: String]) throws {
        let encoder = JSONEncoder()
        encoder.outputFormatting = .sortedKeys
        try database.setSetting(Self.shortcutsKey, String(decoding: try encoder.encode(shortcuts), as: UTF8.self))
    }
}
