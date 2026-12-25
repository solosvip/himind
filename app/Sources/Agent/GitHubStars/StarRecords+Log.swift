import Foundation
import Shared

// 跟着星标收藏的记录（GitHub这条线第 17 张）：哪天收了哪几个、取消星标归档了哪几个、没收成的为什么。不另记一份，照各自那一行上写的算：
// 收的看 github_stars 的 settled_at，归档的看收藏上归档的时间，没收成的看 failed_at。只给最近的，再早的不列。
extension StarRecords {
    /// 往前看几天、最多几条；没收成的不管多早都列
    static let logDays = 30
    static let logMost = 500

    func log(at time: Date) throws -> [GitHubStarsAPI.LogEntry] {
        let since = CoreDatabase.timestamp(time.addingTimeInterval(-Double(Self.logDays) * 86_400))
        let saved = try database.rows("""
            SELECT name, settled_at FROM github_stars WHERE state = 'got' AND settled_at >= ? ORDER BY settled_at DESC, name LIMIT \(Self.logMost)
            """, [.text(since)]).compactMap { Self.entry(.saved, $0[0].text, $0[1]) }
        let archived = try database.rows("""
            SELECT url, trashed_at FROM items WHERE source = 'github' AND archived = 'unstarred' AND trashed_at >= ?
            ORDER BY trashed_at DESC, id DESC LIMIT \(Self.logMost)
            """, [.text(since)]).compactMap { Self.entry(.archived, $0[0].text.flatMap { GitHubLink($0)?.fullName }, $0[1]) }
        let failed = try self.failed().compactMap { one in
            one.problem.map { GitHubStarsAPI.LogEntry(kind: .failed, name: one.link.fullName, at: one.at, problem: $0) }
        }
        return (saved + archived + failed).enumerated().sorted { ($1.element.at, $0.offset) < ($0.element.at, $1.offset) }.map(\.element)
    }

    private static func entry(_ kind: GitHubStarsAPI.LogEntry.Kind, _ name: String?, _ at: SQLite.Value) -> GitHubStarsAPI.LogEntry? {
        guard let name, let at = at.text.flatMap(CoreDatabase.date(from:)) else { return nil }
        return .init(kind: kind, name: name, at: at)
    }
}
