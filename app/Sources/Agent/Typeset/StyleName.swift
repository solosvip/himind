import Foundation
import Shared

// 排版样式的名字就是文件名去掉 .md（公众号这条线第 10 张）。用户敲的不合规就说清楚哪里不对；导入的文件名不拒收，把不合规的换掉。
enum StyleName {
    /// 文件名最多 255 字节（APFS）：名字最多占 200，给「.md」和重名时的「 2」留出余地。一个字带一串附加符号（拼起来的表情）时，几十个字就能超
    static let maxBytes = 200

    /// 这个文件是哪种样式
    static func of(_ file: URL) -> String {
        file.deletingPathExtension().lastPathComponent
    }

    /// 用户敲的名字（新建、改名）：去掉两头的空白和末尾的 .md
    static func checked(_ typed: String) throws(Rejection) -> String {
        var name = typed.trimmingCharacters(in: .whitespacesAndNewlines)
        if name.lowercased().hasSuffix(".md") { name = String(name.dropLast(3)).trimmingCharacters(in: .whitespaces) }
        guard !name.isEmpty else { throw .badRequest("排版样式要起个名字") }
        guard name.count <= TypesetStyleAPI.maxName, name.utf8.count <= maxBytes else { throw .badRequest("名字最多 \(TypesetStyleAPI.maxName) 个字") }
        guard !name.hasPrefix(".") else { throw .badRequest("名字不能用「.」开头：访达里会看不见这个文件") }
        if name.contains(where: invisible) { throw .badRequest("名字里不能有换行、制表这类看不见的字") }
        if let bad = name.first(where: slash) { throw .badRequest("名字里不能有「\(bad)」") }
        return name
    }

    /// 导入的文件叫什么：不合规的字换成「-」，开头的「.」去掉，太长的截掉；什么都不剩时叫「导入的样式」
    static func fromFile(_ url: URL) -> String {
        var name = String(of(url).map { invisible($0) || slash($0) ? "-" : $0 })
        while name.hasPrefix(".") { name.removeFirst() }
        name = String(name.trimmingCharacters(in: .whitespaces).prefix(TypesetStyleAPI.maxName))
        while name.utf8.count > maxBytes { name.removeLast() }
        name = name.trimmingCharacters(in: .whitespaces)
        return name.isEmpty ? "导入的样式" : name
    }

    /// 文件系统是不是当它们是同一个名字：Mac 的磁盘默认不分大小写，同一个字的不同写法（é 拆成两个记号的）也算一个
    static func same(_ one: String, _ other: String) -> Bool {
        key(one) == key(other)
    }

    private static func key(_ name: String) -> String {
        name.precomposedStringWithCanonicalMapping.lowercased()
    }

    private static func invisible(_ character: Character) -> Bool {
        character.unicodeScalars.contains { CharacterSet.controlCharacters.contains($0) }
    }

    /// 斜杠、冒号（访达里冒号显示成斜杠）、反斜杠：拿去当路径时会被拆开
    private static func slash(_ character: Character) -> Bool {
        "/:\\".contains(character)
    }
}
