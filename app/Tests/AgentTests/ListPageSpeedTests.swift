import Foundation
import Testing
@testable import Agent

// 固定 3000 条，一条 4 张图的列表回话；用真实本地接口，计时包含查询、写 JSON 和传送。
@Suite struct ListPageSpeedTests {
    @Test("3000 条四图回话只取核心库，印出真实本地接口的耗时") func threeThousand() async throws {
        let agent = try await TestAgent.start()
        defer { agent.stop() }
        let images = try FakeImageServer.start()
        defer { images.stop() }
        let photos = (1...4).map { ListFixtures.photo(images.url("/photo/100x100.jpg?n=\($0)"), width: 100, height: 100) }
        let tweet = ListFixtures.tweet("100", name: "速度样例作者", media: photos)
        _ = try await agent.post("/v1/collect", FakeTweets.collect(root: "100", [tweet]))
        await agent.downloaded()
        try agent.sql("""
            WITH RECURSIVE n(i) AS (SELECT 2 UNION ALL SELECT i + 1 FROM n WHERE i < 3000)
            INSERT INTO items (id, source, source_id, url, author_id, author_handle, published_at, saved_at, updated_at, folder, lead)
            SELECT i, source, CAST(i + 1000 AS TEXT), url, author_id, author_handle, published_at, saved_at, updated_at, '收藏/速度样例/' || i, lead
            FROM n CROSS JOIN items WHERE items.id = 1
            """)
        try agent.sql("""
            INSERT INTO item_previews (item_id, author_name, replies, reposts, likes, views)
            SELECT id, p.author_name, p.replies, p.reposts, p.likes, p.views FROM items CROSS JOIN item_previews p WHERE p.item_id = 1 AND id > 1
            """)
        try agent.sql("""
            INSERT INTO preview_media (item_id, position, name, kind, width, height)
            SELECT id, p.position, p.name, p.kind, p.width, p.height FROM items CROSS JOIN preview_media p WHERE p.item_id = 1 AND id > 1
            """)
        try agent.sql("""
            INSERT INTO files (item_id, name, url, kind, listed, thumbnail, state, updated_at, thumbnail_version)
            SELECT items.id, f.name, f.url, f.kind, f.listed, f.thumbnail, f.state, f.updated_at, f.thumbnail_version
            FROM items CROSS JOIN files f WHERE f.item_id = 1 AND items.id > 1
            """)
        // 其余 2999 条根本没有收藏文件夹，第一条的原文也移走；整段资料仍应完整。
        let folder = try #require(agent.rows("SELECT folder FROM items WHERE id = 1").first?[0].text)
        try FileManager.default.removeItem(at: agent.library.appending(path: folder).appending(path: Library.rawDataFile))
        let url = URL(string: "http://127.0.0.1:\(agent.agent.port)/v1/items?limit=3000")!
        var elapsed: [Double] = []
        var first = Data()
        for _ in 0..<4 {
            let began = ContinuousClock.now
            let (data, response) = try await TestHTTP.session.data(from: url)
            let duration = began.duration(to: .now).components
            elapsed.append(Double(duration.seconds) * 1000 + Double(duration.attoseconds) / 1e15)
            #expect((response as? HTTPURLResponse)?.statusCode == 200)
            // 内容逐条核对头一回的；后面几回和它一个字节不差就行（拆开核对一回要两秒多，比量速度本身还久）
            guard first.isEmpty else {
                #expect(data == first)
                continue
            }
            first = data
            let items = try #require(JSONValue.parse(data)["items"].array)
            #expect(items.count == 3000)
            #expect(items.allSatisfy { item in
                guard item["author_name"].string == "速度样例作者", let media = item["media"].array, media.count == 4 else { return false }
                return media.allSatisfy { $0["thumb"].string != nil && $0["width"].int == 100 }
            })
        }
        let steady = elapsed.dropFirst().sorted()
        print("列表 3000 条：稳态中位数 \(steady[1]) ms，回话 \(first.count) bytes，全部 \(elapsed)")
        #expect(steady[1] < 2000, "这里只守不失控；具体速度及同基线比较另记，严格门槛留第五段规模检查")
    }
}
