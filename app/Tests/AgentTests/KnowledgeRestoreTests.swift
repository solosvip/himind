import Foundation
import Testing
@testable import Agent

// 彻底删掉一条收藏，又从备份里拿回来：条目接回去、点得回原文。内容是编的。
@Suite struct KnowledgeRestoreTests: TidyTesting {
    /// lost：库里那份拆解也没了（换过核心库），只能靠收藏文件夹里那一份认回来
    @Test("从备份恢复：彻底删掉又拿回来，条目接回原文", arguments: [false, true]) func restored(lost: Bool) async throws {
        let disk = try BackupTests.temporary("T7")
        let mac = try await D.mac()
        _ = try await mac.add(disk)
        let key = try await KnowledgeLibraryTests.keep(mac.library, "701", KnowledgeLibraryTests.text)
        let id = try #require(try await mac.library.storeSplit(try await KnowledgeLibraryTests.split(mac.library, key)).entries.first)
        let item = try #require(try await mac.library.knowledgeEntry(id).first.item.id)
        let folder = try #require(try mac.database.rows("SELECT folder FROM items WHERE id = ?", [.integer(item)]).first?[0].text)
        try await mac.backUp()
        _ = try await mac.library.trash(.init(ids: [item], trashed: true))
        _ = try await mac.library.purge(.init(ids: [item]))
        if lost {
            try await mac.library.withKnowledge { try $0.database.script("DELETE FROM kb_entries; DELETE FROM kb_items") }
        }
        try await mac.backUp()
        try await decide(mac, [(.only, folder, .restore)])

        let after = try await mac.library.knowledgeEntry(id)
        #expect(after.first.item.state == .here && after.first.item.id != nil)
        #expect(after.rest.quotes.map(\.text) == [KnowledgeLibraryTests.kept])
    }
}
