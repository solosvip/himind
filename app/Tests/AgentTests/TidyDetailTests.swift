import Foundation
import Shared
import Testing
@testable import Agent

// 详情里「从备份恢复」要的那份（备份整理第 10 张，TidyRecords+Detail.swift）：经本地接口要详情，看带着只在备份里的那几个、定没定恢复、没成的原因；
// 定了、没成时推送「这条变了」，开着的详情跟着换。真的从备份取回来另有 TidyTests。
@Suite struct TidyDetailTests {
    @Test("删了已下载的：详情带着这一条的图（同一张的两个名字、视频封面都在）和视频；定了恢复改写正在恢复并推送，没成带原因也推送；又少了别的算没定；开始从备份删除的不带")
    func detail() async throws {
        let images = try FakeImageServer.start()
        defer { images.stop() }
        let agent = try await TestAgent.start()
        defer { agent.stop() }
        _ = try await agent.post("/v1/collect", FakeTweets.collect(root: "100", [SingleDownloadTests.tweet(images, "100")]))
        _ = try await agent.send("POST", MediaAPI.download, body: Data(#"{"ids": [1]}"#.utf8), origin: nil)
        await agent.downloaded()
        func backup() async throws -> ItemDetail.Backup? {
            try WindowAPI.decoder.decode(ItemDetail.Detail.self, from: try await agent.get("/v1/items/detail?id=1").data).backup
        }
        func told(_ act: () async throws -> Void) async throws -> [Int64]? {
            let before = await agent.agent.library.changes.next(after: 0, instance: nil, hold: .zero)
            try await act()
            return await agent.agent.library.changes.next(after: before.seq, instance: before.instance, hold: .zero).changed
        }
        #expect(try await backup() == nil, "都在本机")

        try agent.sql("""
            INSERT INTO backup_destinations (id, kind, name, location, added_at) VALUES ('t7', 'folder', 'T7', '/Volumes/没插上的T7', '2026-11-01T00:00:00Z')
            """)
        _ = try await agent.send("POST", MediaAPI.remove, body: Data(#"{"ids": [1]}"#.utf8), origin: nil)
        let folder = try #require(try agent.items().first?["folder"]?.text)
        let pictures = try agent.rows("SELECT name FROM files WHERE item_id = 1 AND kind != 'video'").compactMap { $0[0].text }
        let video = try agent.rows("SELECT name FROM files WHERE item_id = 1 AND kind = 'video'").compactMap { $0[0].text }
        #expect(pictures.count == 4 && video.count == 1, "三张图（一张出现两次）、视频封面、视频：\(pictures) \(video)")
        let found = try #require(try await backup())
        #expect(found.folder == folder && found.kinds == [.only] && Set(found.images) == Set(pictures) && found.images.count == 4 && found.videos == video)
        #expect(found.places == [] && !found.restoring && found.problem == nil, "删了还没备份过一回：哪个位置都可能有")
        try agent.sql("INSERT INTO backup_places (difference, destination, time) SELECT id, 't7', '2026-12-01T00:00:00Z' FROM backup_differences")
        #expect(try await backup()?.places == ["t7"])

        let decision = JSONValue.object(["kind": .string("only"), "folder": .string(folder), "choice": .string("restore")])
        let body = try JSONValue.object(["decisions": .array([decision])]).encoded()
        var status = 0
        let decided = try await told { status = try await agent.send("POST", TidyAPI.decide, body: body, origin: nil).status }
        #expect(status == 200 && decided == [1], "开着的详情改写正在恢复")
        let restoring = try #require(try await backup())
        #expect(restoring.restoring && restoring.problem == nil)

        let first = try #require(try agent.rows("SELECT id FROM backup_differences ORDER BY id LIMIT 1").first?[0].integer)
        #expect(try await told { try await agent.agent.library.tidyFail([first: "备份中没有此文件"]) } == [1], "没成：开着的详情改写原因")
        #expect(try await backup()?.problem == "备份中没有此文件")

        try agent.sql("INSERT INTO backup_differences (folder, file, kind, at) VALUES ('\(folder)', '内容.md', 'missing', '2026-12-02T00:00:00Z')")
        let more = try #require(try await backup())
        #expect(more.kinds == [.only, .broken] && !more.restoring && more.problem == nil && more.places == [], "又少了别的：这一条算没定，再点一回两类一起定")

        try agent.sql("UPDATE backup_places SET erasing = 1")
        #expect(try await backup() == nil, "已开始从备份删除的取不回来了；只剩 内容.md 这种不是图片视频的，详情里没有能点的地方")
    }
}
