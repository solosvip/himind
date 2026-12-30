import Foundation
@testable import Agent

/// 写一页最上面那几样、跟着用户改整句，假的模型照常怎么答：只看材料，材料里没有的不编
extension StudyModel {
    /// 「结论」照头一行没有误的写一条，每节一句写它叫什么、有几行，没有名字的几行照抄前几个字补上
    static func top(_ material: String) -> String {
        let lines = material.components(separatedBy: "\n")
        var facets: [(code: String, name: String, count: Int)] = [], rows: [(code: String, line: String)] = []
        for line in lines {
            if let found = line.firstMatch(of: /^# (F[0-9]+) (.+)$/) { facets.append((String(found.output.1), String(found.output.2), 0)) }
            if let found = line.firstMatch(of: /^(S[0-9]+)［/) {
                rows.append((String(found.output.1), line))
                facets[facets.count - 1].count += 1
            }
        }
        var parts: [String] = []
        if material.contains("# J0 结论［"), let first = rows.first(where: { !$0.line.contains("［有误］") }) {
            parts.append("J0\n| 情况 | 选择 | 代价 |\n| --- | --- | --- |\n| 平常冲 | 照这一条做[^\(first.code)] | 要自己试一杯 |")
        }
        parts.append(facets.map { "\($0.code)：讲的是\($0.name)" }.joined(separator: "\n"))
        let names = rows.filter { $0.line.hasPrefix($0.code + "［没有名字］") }.map { row in
            let said = row.line.dropFirst(row.code.count + "［没有名字］".count).prefix { !"［（".contains($0) }
            return "补 \(row.code)｜\(said.prefix(4))｜\(said.prefix(20))"
        }
        return (parts + [names.joined(separator: "\n")]).filter { !$0.isEmpty }.joined(separator: "\n\n")
    }

    /// 整句、别的页上的短句，都照他写的那几个字
    static func reworded(_ material: String) -> String {
        let lines = material.components(separatedBy: "\n")
        func value(_ name: String) -> String { lines.first { $0.hasPrefix(name) }.map { String($0.dropFirst(name.count)) } ?? "" }
        let after = value("现在：").replacing(/^［[^］]*］/, with: ""), pages = material.matches(of: /(?m)^(P[0-9]+)「/).map { String($0.output.1) }
        return (["整句：手冲的时候，" + after] + pages.map { "\($0)：别处也" + after }).joined(separator: "\n")
    }
}
