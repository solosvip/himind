import Foundation
import Shared

/// 照名字认分类：写全的「AI › 教程」，箭头写成别的、大小写空格不一样的也认；只写小类的名字，没有重的也认。
struct CategoryNames: Sendable {
    let all: [CategoryAPI.Category]
    private let paths: [Int64: String]

    init(_ all: [CategoryAPI.Category]) {
        let names = Dictionary(uniqueKeysWithValues: all.map { ($0.id, $0.name) })
        self.all = all
        paths = Dictionary(uniqueKeysWithValues: all.map { one in (one.id, one.parent.flatMap { names[$0] }.map { "\($0) › \(one.name)" } ?? one.name) })
    }

    func path(_ id: Int64) -> String { paths[id] ?? "" }

    /// source 是哪一套：图片、GitHub 各一套，共用的是 nil。没有的、认不准是哪一个的回 nil
    func find(_ name: String, in source: String?) -> Int64? {
        let mine = all.filter { $0.source == source }, asked = name.trimmingCharacters(in: .whitespacesAndNewlines.union(["「", "」", "\""]))
        if let same = mine.first(where: { paths[$0.id] == asked }) { return same.id }
        let key = Self.key(asked)
        guard !key.isEmpty else { return nil }
        for spelled in [{ self.path($0.id) }, \.name] as [(CategoryAPI.Category) -> String] {
            let hits = mine.filter { Self.key(spelled($0)) == key }
            if hits.count == 1 { return hits[0].id }
        }
        return nil
    }

    private static func key(_ name: String) -> String { String(name.lowercased().filter { $0.isLetter || $0.isNumber || "+#.".contains($0) }) }

    /// 一行一个，照侧栏的先后；说明跟在后面，counts 写了的带上有几条
    func listed(in source: String?, counts: [Int64: Int]? = nil) -> String {
        all.filter { $0.source == source }.map { one in
            let note = one.note.map { "：" + $0.split(whereSeparator: \.isNewline).joined(separator: " ") } ?? ""
            return "- \(path(one.id))" + (counts.map { "（\($0[one.id] ?? 0) 条）" } ?? "") + note
        }.joined(separator: "\n")
    }

    /// 各套分类怎么称呼
    static func title(_ source: String?) -> String {
        source.flatMap { id in Source.all.first { $0.id == id }?.folder }.map { "\($0) 单独的一套" } ?? "共用的一套（图片、GitHub 以外的都用它）"
    }
}
