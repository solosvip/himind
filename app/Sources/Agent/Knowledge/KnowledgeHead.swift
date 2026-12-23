import Foundation

/// 给 AI 看的全文前头那几行：来源、作者、哪天发的、标题、网址，和 himind 记下的几个数。有几样写几样，没有的那一行不写。
/// 数和「发出多久」都照存下来那一刻的：「写作方法」靠它们看出一条是看的人多、还是存的人多。
struct KnowledgeHead {
    var source = ""
    var author = ""
    var published = ""
    var title = ""
    var url = ""
    var views: Int?
    var likes: Int?
    var saves: Int?
    /// 存下来的时候发出多少秒了
    var age: TimeInterval?
    /// 同一个来源的收藏，每 100 个看到的人存几个，中间那条是多少
    var usual: Double?

    /// 头几样照 内容.md 开头那几行：各来源的作者写在不同的名目下，时间都是「2026-10-22 16:00」这个样子
    init(_ contents: Contents, title: String, saves: Int?) {
        let lines = FrontMatter.split(contents.text).lines.compactMap(DirectionFile.parted)
        let values = Dictionary(lines.map { ($0.title, Self.unquoted($0.value)) }, uniquingKeysWith: { a, _ in a })
        source = values["来源"] ?? ""
        author = ["作者", "频道", "公众号", "网站"].lazy.compactMap { values[$0] }.first { !$0.isEmpty } ?? ""
        published = values["发布"].map { String($0.prefix(10)) } ?? ""
        url = values["链接"] ?? ""
        self.title = title
        (views, likes, self.saves) = (contents.preview?.stats?.views.map(Int.init), contents.preview?.stats?.likes.map(Int.init), saves)
        if let sent = values["发布"].flatMap(Self.minute), let kept = values["保存"].flatMap(Self.minute), kept > sent { age = kept.timeIntervalSince(sent) }
    }

    private static func unquoted(_ text: String) -> String {
        guard text.hasPrefix("\""), let plain = try? JSONDecoder().decode(String.self, from: Data(text.utf8)) else { return text }
        return plain
    }

    /// 两个时间只拿来相减，照哪个时区读都一样
    private static func minute(_ text: String) -> Date? { try? Date(text + ":00Z", strategy: .iso8601.dateTimeSeparator(.space)) }

    var text: String {
        let lines = [("来源", source), ("作者", author), ("发于", published), ("标题", title), ("网址", url), ("himind 记下的", counted)]
        return lines.filter { !$0.1.isEmpty }.map { $0.0 + "：" + $0.1 }.joined(separator: "\n")
    }

    /// 1.2 万人看，180 个赞，310 个存，发出 20 小时。每 100 个看到的人存 2.6 个，你收的推文里，中间那条是 1.4 个。
    private var counted: String {
        var parts = [views.map { Self.many($0) + "人看" }, likes.map { Self.many($0) + "个赞" }, saves.map { Self.many($0) + "个存" }].compactMap { $0 }
        guard !parts.isEmpty else { return "" }
        if let age { parts.append("发出" + Self.long(age)) }
        let said = parts.joined(separator: "，") + "。"
        guard let views, let saves, views > 0 else { return said }
        let mine = source == Source.x.folder ? "推文" : source
        return said + "每 100 个看到的人存 \(Self.few(Double(saves) * 100 / Double(views))) 个" + (usual.map { "，你收的\(mine)里，中间那条是 \(Self.few($0)) 个" } ?? "") + "。"
    }

    /// 「980 」「1.2 万」：后面接着写量词
    private static func many(_ count: Int) -> String {
        for (unit, name) in [(100_000_000, "亿"), (10_000, "万")] where count >= unit { return "\(few(Double(count) / Double(unit))) \(name)" }
        return "\(count) "
    }

    /// 一位小数，不到一的留两位；末尾的 0 不写
    private static func few(_ value: Double) -> String {
        value.formatted(.number.precision(.fractionLength(0...(value < 1 ? 2 : 1))).grouping(.never).locale(Locale(identifier: "en_US_POSIX")))
    }

    private static func long(_ seconds: TimeInterval) -> String {
        let hours = Int(seconds / 3600), days = hours / 24
        return switch days {
        case 0..<2: hours < 1 ? "不到 1 小时" : " \(hours) 小时"
        case 2..<60: " \(days) 天"
        case 60..<730: " \(days / 30) 个月"
        default: " \(days / 365) 年"
        }
    }
}

extension KnowledgeStore {
    /// 少于这么多条，「中间那条」说明不了什么，不写
    static let enough = 30

    /// 拆过的收藏里，这个来源每 100 个看到的人存几个，中间那条是多少
    func usual(source: String) throws -> Double? {
        let filter = "FROM kb_items k JOIN items i ON i.id = k.item_id WHERE i.source = ? AND k.views > 0 AND k.saves IS NOT NULL"
        let count = try database.rows("SELECT COUNT(*) \(filter)", [.text(source)])[0][0].integer ?? 0
        guard count >= Self.enough else { return nil }
        let row = try database.rows("SELECT k.views, k.saves \(filter) ORDER BY k.saves * 1.0 / k.views, k.id LIMIT 1 OFFSET ?",
            [.text(source), .integer(count / 2)]).first
        guard let views = row?[0].integer, let saves = row?[1].integer else { return nil }
        return Double(saves) * 100 / Double(views)
    }
}
