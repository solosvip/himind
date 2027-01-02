import Foundation
import Shared

// 自动做的几样的开关（待定第 302 张，SettingsAPI.Automatic）：一样一行记在核心库的设置里，没有这一行的当开着。
// 关了只管以后：排着的归类不问了（问也不花多少，留着反而说不清），别的已经排上的做完。
extension Library {
    func automatic(_ one: SettingsAPI.Automatic) throws -> Bool { try database.setting("auto_" + one.rawValue) != "0" }

    func automatics() throws -> [String: Bool] {
        try Dictionary(uniqueKeysWithValues: SettingsAPI.Automatic.allCases.map { ($0.rawValue, try automatic($0)) })
    }

    func setAutomatic(_ one: SettingsAPI.Automatic, _ on: Bool) throws {
        guard try automatic(one) != on else { return }
        let stuck = one == .filing ? try database.categories.filing.stuck().map(\.item) : []
        try database.setSetting("auto_" + one.rawValue, on ? "1" : "0")
        switch one {
        case .filing:
            // 侧栏底部写着的「没能归类」跟着没
            changes.record(stuck, content: false)
            filingBell.ring()
        case .prompts:
            // 开着的提示词那一页写着会不会自己认
            changes.recordPrompts([])
            filingBell.ring()
        case .check: checkBell.ring()
        case .pictures, .intros, .drill, .web: break
        }
    }
}
