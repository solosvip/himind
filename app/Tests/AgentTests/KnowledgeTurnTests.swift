import Foundation
import Testing
@testable import Agent

// 能退回的那几张表只有一个门（KnowledgeTurn）。绕过它写一行，那一行就退不回去、用户定过的也拦不住，而且看不出来，所以扫源代码守着。
@Suite struct KnowledgeTurnTests {
    @Test("记一笔、能退回的那几张表，别处不直接写") func oneDoor() throws {
        let sources = URL(filePath: #filePath).deletingLastPathComponent().appending(path: "../../Sources/Agent").standardizedFileURL
        let tables = KnowledgeTable.allCases.filter { $0 != .directions }.map(\.rawValue).joined(separator: "|")
        let verbs = "(INSERT( OR [A-Z]+)? INTO|UPDATE( OR [A-Z]+)?|DELETE FROM) +"
        let named = try Regex(verbs + "(" + tables + #")\b"#), spliced = try Regex(verbs + #"\\\("#)
        var writers: Set<String> = [], splicers: Set<String> = [], read = 0
        for case let file as URL in try #require(FileManager.default.enumerator(at: sources, includingPropertiesForKeys: nil)) {
            // 数据库一步步升级的那几份不算：那时换的是表，不是哪一回的内容
            guard file.pathExtension == "swift", !file.lastPathComponent.hasPrefix("CoreDatabase+Migrations") else { continue }
            let text = try String(contentsOf: file, encoding: .utf8)
            read += 1
            if text.contains(named) { writers.insert(file.lastPathComponent) }
            if file.pathComponents.contains("Knowledge"), text.contains(spliced) { splicers.insert(file.lastPathComponent) }
        }
        #expect(read > 50, "源代码没找着")
        // 两条收藏并成一条时把条目、出处挪过去，原话跟着原文走时出处里抄的那份一起换；表名拼进去的：记录那一道本身，原话跟着原文走的那两格，和开资料库时改好以前写坏的几处（指纹它自己换）
        #expect(writers == ["KnowledgeStore+Items.swift", "KnowledgeStore+Split.swift"])
        #expect(splicers == ["KnowledgeTurn.swift", "KnowledgeStore+Split.swift", "KnowledgeStore+Mend.swift"])
    }
}
