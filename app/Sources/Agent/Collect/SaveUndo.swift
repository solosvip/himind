import Foundation

// 自动保存存好的提示上的「撤销」（公众号这条线第 06 张）：收下一条（或从废纸篓放回）时发一张撤销凭证，
// 插件几分钟内拿它来（POST /v1/uncollect，PluginRoutes），后台把这一条移进废纸篓（撤错了在 himind 的废纸篓里放回）。
// 凭证只撤它对应的那一条、只能用一回，过期作废；只记在后台的内存里，后台重开就都作废（几分钟的事，不值得存）。
actor SaveUndo {
    /// 凭证几分钟内有效：提示条只停 8 秒，留宽一点给鼠标停在提示上、切走又切回这个标签页再点的
    static let lifetime: TimeInterval = 5 * 60
    private var tickets: [String: (item: Int64, until: Date)] = [:]
    private let now: @Sendable () -> Date

    init(now: @escaping @Sendable () -> Date) {
        self.now = now
    }

    /// 给这一条发一张凭证（顺手扔掉过期的）
    func issue(item: Int64) -> String {
        let at = now()
        tickets = tickets.filter { $0.value.until > at }
        let token = (0..<16).map { _ in String(format: "%02x", UInt8.random(in: .min ... .max)) }.joined()
        tickets[token] = (item, at.addingTimeInterval(Self.lifetime))
        return token
    }

    /// 凭证换回它对应的那一条的编号；没有、用过、过期的是 nil
    func redeem(_ token: String) -> Int64? {
        guard let ticket = tickets.removeValue(forKey: token), ticket.until > now() else { return nil }
        return ticket.item
    }
}
