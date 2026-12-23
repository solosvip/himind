import Foundation

// 默认用哪种排版样式（公众号这条线第 10 张）：记在核心库的设置里，跟着资料库备份走。只记名字，那份在不在由 TypesetStyles 每回现看。
extension Library {
    private static let defaultStyleKey = "typeset_default_style"

    /// 没设是 nil
    func defaultStyleName() throws -> String? {
        guard let name = try database.setting(Self.defaultStyleKey), !name.isEmpty else { return nil }
        return name
    }

    /// nil 是不设（设置表没有删一项的写法，写空的当没设）
    func setDefaultStyleName(_ name: String?) throws {
        try database.setSetting(Self.defaultStyleKey, name ?? "")
    }
}
