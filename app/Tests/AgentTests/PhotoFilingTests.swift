import Foundation
import Shared
import Testing
import UniformTypeIdentifiers
@testable import Agent

// 图片照画面自动归类（图片页第 02 张）：拖一张图进来，一直验到它在哪个分类里、是不是 AI 放的、「可能是」哪个。
// 假向量服务照颜色算图，分类的名字、说明里写「红」「绿」「蓝」的落在同一维：红图和「红色」最像，和别的一点不像。
@Suite struct PhotoFilingTests {
    struct Desk {
        let ready: SemanticSearchTests.Ready
        var agent: TestAgent { ready.agent }

        static func open() async throws -> Desk {
            Desk(ready: try await SemanticSearchTests.Ready.start(concepts: MediaSemanticTests.concepts))
        }

        func close() { ready.stop() }

        @discardableResult func post(_ path: String, _ body: String, _ method: String = "POST") async throws -> TestAgent.Reply {
            try await agent.send(method, path, body: Data(body.utf8), origin: nil)
        }

        func create(_ name: String, note: String? = nil) async throws -> Int64 {
            let id = try #require(try await post(CategoryAPI.categories, #"{"name":"\#(name)","source":"image"}"#).body["id"].int)
            if let note { #expect(try await post(CategoryAPI.note, #"{"id":\#(id),"note":"\#(note)"}"#).status == 200) }
            return id
        }

        /// 拖进一张这个颜色的图；宽不一样就不是同一张
        func add(_ color: String, _ width: Int = 64) async throws -> Int64 {
            let paint = try #require(FakeImageServer.colors[color])
            let data = try #require(FakeImageServer.solid(paint, width, 48, .png))
            let item = try await LocalFilesTests.added(agent, "\(color)\(width).png", data).id
            try await judged()
            return item
        }

        /// 画面算完、该判的都判完
        func judged() async throws {
            try await SemanticSearchTests().settled(agent)
            await agent.agent.photoFiler.wake()
            await agent.agent.photoFiler.idle()
        }

        func filed(_ item: Int64) throws -> [Int64] {
            try agent.rows("SELECT category_id FROM item_categories WHERE item_id = \(item) ORDER BY category_id").compactMap { $0[0].integer }
        }

        func row(_ item: Int64) async throws -> WindowAPI.Item {
            let reply = try await agent.get("\(WindowAPI.lookup)?ids=\(item)")
            return try #require(try WindowAPI.decoder.decode(WindowAPI.Items.self, from: reply.data).items.first)
        }
    }

    @Test("有把握的放进去、标着 AI 放的；哪一类都不像的留在尚未归类；先建好的六个带着说明")
    func files() async throws {
        let desk = try await Desk.open()
        defer { desk.close() }
        let blue = try await desk.add("blue")
        let notes = try desk.agent.rows("SELECT name, note FROM categories WHERE source = 'image' ORDER BY position")
            .map { ($0[0].text ?? "", $0[1].text ?? "") }
        #expect(notes.map(\.0) == CoreDatabase.imageCategories.map(\.name) && notes.allSatisfy { !$0.1.isEmpty }, "\(notes)")
        let red = try await desk.create("红色"), green = try await desk.create("绿色")
        let first = try await desk.add("red")
        #expect(try desk.filed(first) == [red])
        #expect(try await desk.row(first).aiCategories == [red], "防：分不清是 AI 放的还是自己放的")
        #expect(try desk.filed(try await desk.add("green")) == [green])
        #expect(try desk.filed(blue).isEmpty, "防：没有像的也硬塞一个")
        #expect(try await desk.row(blue).maybeCategories == [])
    }

    @Test("以前存的、还尚未归类的，新建了合适的分类、改了说明就放进去；已经放好的不动；重开后台不重判")
    func judgesAgain() async throws {
        let desk = try await Desk.open()
        defer { desk.close() }
        let red = try await desk.create("红色"), mood = try await desk.create("心情")
        let first = try await desk.add("red"), blue = try await desk.add("blue"), green = try await desk.add("green")
        #expect(try desk.filed(first) == [red])
        let sky = try await desk.create("蓝天")
        try await desk.judged()
        #expect(try desk.filed(blue) == [sky], "防：新建了分类，早就在的图片还得一张张自己拖")
        #expect(try await desk.post(CategoryAPI.note, #"{"id":\#(mood),"note":"草地：绿油油的、绿树"}"#).status == 200)
        try await desk.judged()
        #expect(try desk.filed(green) == [mood])
        #expect(try desk.filed(first) == [red] && desk.filed(blue) == [sky])
        let judged = "SELECT COUNT(*) FROM filing_judgements WHERE model = '\(Library.photoJudge)' AND item_id = \(green)"
        #expect(try desk.agent.rows(judged).first?[0].integer == 1, "防：分类改一回多记一份，几千张图越记越多")
    }

    @Test("用户移出去的不放回，改了分类也不；自己放进别处的不动")
    func respects() async throws {
        let desk = try await Desk.open()
        defer { desk.close() }
        let red = try await desk.create("红色"), mine = try await desk.create("我的")
        let first = try await desk.add("red"), second = try await desk.add("red", 80)
        #expect(try await desk.post(CategoryAPI.file, #"{"ids":[\#(first),\#(second)],"category":\#(red),"add":false}"#).status == 200)
        #expect(try await desk.post(CategoryAPI.file, #"{"ids":[\#(second)],"category":\#(mine),"add":true}"#).status == 200)
        _ = try await desk.create("别的")
        try await desk.judged()
        #expect(try desk.filed(first).isEmpty, "防：刚移出去，过两秒又回来了")
        #expect(try desk.filed(second) == [mine])
        #expect(try await desk.row(first).maybeCategories == [], "移出去过的也不再写可能是")
    }

    @Test("关了开关不归，已经放好的留着；打开以后把漏下的补上")
    func turnsOff() async throws {
        let desk = try await Desk.open()
        defer { desk.close() }
        let red = try await desk.create("红色")
        _ = try await desk.create("绿色")
        let first = try await desk.add("red")
        #expect(try await desk.agent.get(SettingsAPI.settings).body["photo_filing"] == .bool(true), "默认开着")
        #expect(try await desk.post(SettingsAPI.settings, #"{"photo_filing":false}"#, "PUT").body["photo_filing"] == .bool(false))
        let second = try await desk.add("red", 80)
        #expect(try desk.filed(first) == [red] && desk.filed(second).isEmpty)
        #expect(try await desk.post(SettingsAPI.settings, #"{"photo_filing":true}"#, "PUT").status == 200)
        try await desk.judged()
        #expect(try desk.filed(second) == [red])
        #expect(try await desk.post(SettingsAPI.settings, #"{"photo_filing":"no"}"#, "PUT").status == 400)
    }

    @Test("v0.4.758 建的六个没有说明：打开时补上一回；自己写过的、改过名的不动，补过以后删掉的不再补")
    func describes() async throws {
        let agent = try await TestAgent.start()
        let data = try #require(FakeImageServer.image(80, 48, .jpeg))
        _ = try await LocalFilesTests.added(agent, "一.jpg", data)
        let database = try SQLite(path: agent.library.appending(path: "数据库/\(CoreDatabase.fileName)").path)
        try database.execute("UPDATE categories SET note = NULL")
        try database.execute("UPDATE categories SET note = '我写的' WHERE name = '照片'")
        try database.execute("UPDATE categories SET name = '网页截图' WHERE name = '界面'")
        try database.execute("DELETE FROM settings WHERE key = 'image_categories_described'")
        agent.stop(keepLibrary: true)
        let notes = { (agent: TestAgent) in
            Dictionary(uniqueKeysWithValues: try agent.rows("SELECT name, note FROM categories WHERE source = 'image'").map { ($0[0].text ?? "", $0[1].text) })
        }
        let next = try await TestAgent.start(library: agent.library)
        let filled = try notes(next)
        #expect(filled["照片"] == "我写的" && filled["网页截图"] == .some(nil) && filled["海报"]??.isEmpty == false, "\(filled)")
        let poster = try #require(try next.rows("SELECT id FROM categories WHERE name = '海报'").first?[0].integer)
        #expect(try await next.send("POST", CategoryAPI.note, body: Data(#"{"id":\#(poster),"note":null}"#.utf8), origin: nil).status == 200)
        next.stop(keepLibrary: true)
        let last = try await TestAgent.start(library: agent.library)
        defer { last.stop() }
        #expect(try notes(last)["海报"] == .some(nil), "防：用户删掉的说明，重开又冒出来")
    }
}
