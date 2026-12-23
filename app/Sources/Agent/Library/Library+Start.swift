import Foundation

// 「开始使用」清单（第 1 段第 36 张第二件）在资料库这边的：用户关没关掉，记在核心库的设置里（跟着资料库走）。
// 每一件做没做不记在这里，StartRoutes 照各自记着的算。
extension Library {
    private static let startHiddenKey = "start_hidden"

    func startHidden() throws -> Bool { try database.setting(Self.startHiddenKey) == "yes" }

    func setStartHidden(_ hidden: Bool) throws { try database.setSetting(Self.startHiddenKey, hidden ? "yes" : "no") }
}
