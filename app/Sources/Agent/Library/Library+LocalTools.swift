import Foundation
import Shared

// 上次找到的本机 AI 工具记在核心库的设置里（本机 AI 工具第 03 张）：关掉再开，读名单时先给上次的，后台同时再找一遍。
// 只记找到了什么、能不能用、找了哪里、每一家上次用的那个程序在哪；登录状态里的邮箱、账号这些从来不读，这里也没有。
extension Library {
    private static let localToolsKey = "local_ai_tools"

    struct StoredLocalTools: Codable, Sendable, Equatable {
        var tools: [AIModelAPI.LocalTool] = []
        var looked: [String] = []
        /// 编号 → 上次用的那个程序（下回先放进来一起核对，不当成可信的）
        var used: [String: String] = [:]
    }

    /// 读不懂的（比如以后改了写法）当成没找过：这只是上次找的结果，再找一遍就有，不能因为它整张 AI 模型名单都读不出来
    func storedLocalTools() throws -> StoredLocalTools {
        guard let text = try database.setting(Self.localToolsKey) else { return StoredLocalTools() }
        return (try? JSONDecoder().decode(StoredLocalTools.self, from: Data(text.utf8))) ?? StoredLocalTools()
    }

    /// 问本机 AI 工具时用的那一个：上次找到的记录（用它的哪个模型跟着功能走，问的时候另给）；没找到过回 nil
    func localToolInUse(_ id: String) throws -> AIModelAPI.LocalTool? {
        try storedLocalTools().tools.first(where: { $0.id == id })
    }

    func saveLocalTools(_ tools: StoredLocalTools) throws {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        try database.setSetting(Self.localToolsKey, String(decoding: try encoder.encode(tools), as: UTF8.self))
    }
}
