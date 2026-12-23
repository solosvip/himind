import Foundation
import Testing
@testable import Agent

/// PDF 按意思搜要带得出第几页（电脑上的文件，第 03 张）
@Suite struct PagedPassageTests {
    @Test("一页一页各自切：不跨页攒成一段，每段记着第几页") func splitByPage() {
        let long = String(repeating: "很长的一句话。", count: 150)
        let passages = Passages.make(pages: [(1, "第一页短短一句。"), (2, long), (4, "第四页的话。")])
        #expect(passages.first == Contents.Passage(text: "第一页短短一句。", page: 1))
        #expect(passages.last == Contents.Passage(text: "第四页的话。", page: 4))
        #expect(passages.count == 4)
        #expect(passages.dropFirst().dropLast().map(\.page) == [2, 2])
    }

    private func folder() -> URL { TestTemp.root.appending(path: "himind-paged-\(UUID().uuidString)") }

    private func stored(_ index: SemanticIndex, _ passages: [Contents.Passage]) throws {
        try index.enqueue([7], urgent: true)
        let job = try #require(try index.next())
        #expect(try index.store(job, passages.map { ($0, Data([0, 0])) }))
    }

    @Test("存进索引再读出来，页码还在；没有页的还是没有") func storedPage() throws {
        let folder = folder()
        defer { try? FileManager.default.removeItem(at: folder) }
        let index = try SemanticIndex(folder: folder)
        try stored(index, [Contents.Passage(text: "有页的", page: 12), Contents.Passage(text: "没页的")])
        #expect(try index.passage(item: 7, seq: 0)?.page == 12)
        #expect(try index.passage(item: 7, seq: 1)?.page == nil)
    }

    @Test("以前建的索引库原地补上页码这一列，算好的段一条不丢") func upgraded() throws {
        let folder = folder()
        defer { try? FileManager.default.removeItem(at: folder) }
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        do {
            // 没有页码这一列时的建表写法
            let old = try SQLite(path: folder.appending(path: SemanticIndex.fileName).path)
            try old.script("""
                CREATE TABLE passages (item_id INTEGER NOT NULL, seq INTEGER NOT NULL, comment INTEGER NOT NULL, text TEXT NOT NULL,
                  vector BLOB, kind INTEGER NOT NULL DEFAULT 0, media TEXT, second INTEGER, UNIQUE (item_id, seq));
                INSERT INTO passages (item_id, seq, comment, text, vector) VALUES (7, 0, 0, '以前算好的', x'0000');
                """)
        }
        let index = try SemanticIndex(folder: folder)
        #expect(try index.passage(item: 7, seq: 0) == Contents.Passage(text: "以前算好的"))
        try stored(index, [Contents.Passage(text: "新的一段", page: 3)])
        #expect(try index.passage(item: 7, seq: 0)?.page == 3)
    }
}
