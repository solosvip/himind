import Foundation
import Shared
import Testing
@testable import Agent

/// 从 HiGitHub 导入（GitHub这条线第 06 张）：导出文件是编的（FakeHiGitHub），说明书去本机的假 GitHub 取（FakeGitHubSite），不连真的。
@Suite struct HiGitHubImportTests {
    typealias API = HiGitHubAPI
    typealias H = FakeHiGitHub

    static func state(_ agent: TestAgent) async throws -> API.State {
        try WindowAPI.decoder.decode(API.State.self, from: try await agent.get(API.state).data)
    }

    static func look(_ agent: TestAgent, _ file: URL) async throws -> API.Look {
        try WindowAPI.decoder.decode(API.Look.self, from: try await agent.post(API.look, .object(["path": .string(file.path)]), origin: nil).data)
    }

    /// 开始导，等它导完
    @discardableResult
    static func move(_ agent: TestAgent, _ file: URL, archived: Bool = false) async throws -> API.State {
        let reply = try await agent.post(API.start, .object(["path": .string(file.path), "archived": .bool(archived)]), origin: nil)
        #expect(reply.status == 200, "\(reply.body)")
        await agent.agent.higithub.finished()
        return try await state(agent)
    }

    /// 导进去、先不去取说明书的
    static func paused(site: FakeGitHubSite? = nil) async throws -> TestAgent {
        let agent = try await TestAgent.start(gitHub: site?.endpoints ?? .nobody)
        try await agent.agent.library.pauseReadmes(true)
        return agent
    }

    static func wall(_ agent: TestAgent) async throws -> [WindowAPI.Item] {
        try WindowAPI.decoder.decode(WindowAPI.Page.self, from: try await agent.get("/v1/items?source=github&limit=200").data).items
    }

    static func intro(_ n: Int) -> ProjectIntro {
        ProjectIntro(line: "第 \(n) 盏编出来的台灯，命令行里开关", about: "装好以后打一句命令，第 \(n) 盏灯就亮了。", abilities: ["一句命令开灯", "几盏灯编成一组"],
                     scenes: ["半夜写代码，不想起身", "离开桌子时一起关掉"], usage: .init(forms: ["命令行"], selfHost: false, needsKey: true),
                     aliases: ["台灯遥控器"], tags: ["智能家居", "命令行工具"], tech: ["Swift"])
    }

    @Test("三百个：看一眼说清楚、什么都不动；导进去个数、介绍、标签、分类、时间、先后都对，按字搜得到；再导一次一个不多")
    func moves() async throws {
        let agent = try await Self.paused()
        defer { agent.stop() }
        let file = try H.file(H.export((1...300).map { H.project($0, category: $0.isMultiple(of: 2) ? "ai-tools" : "other", archived: $0 > 297) }))
        #expect(try await Self.look(agent, file) == API.Look(
            path: file.path, exportedAt: H.date("2026-11-09T08:00:00Z"), active: .init(total: 297, had: 0, intros: 297, covers: 0),
            archived: .init(total: 3, had: 0, intros: 3, covers: 0), matched: 2, fresh: [], unreadable: 0))
        #expect(try agent.items().isEmpty, "看一眼什么都不动")

        #expect(try await Self.move(agent, file) == API.State(phase: .done, total: 297, done: 297, added: 297, left: 297, paused: true))
        let wall = try await Self.wall(agent)
        #expect(wall.map(\.lead) == (98...297).reversed().map { "lamp-\($0)" }, "先后和 HiGitHub 一样：点星晚的在前")
        #expect(wall.first?.savedAt == H.date(H.starred(297)) && wall.first?.summary == Self.intro(297).line && wall.first?.stats?.likes == 1297)
        let first = try #require(wall.first)
        #expect(try await agent.agent.library.projectIntro(item: first.id) == Self.intro(297))
        let folder = try #require(try agent.items().last?["folder"]?.text)
        let text = try agent.contents(folder)
        #expect(text.contains("标签: \"智能家居、命令行工具、Swift\"") && text.contains("## 什么时候用得上") && !text.contains("## 说明书"), "\(text)")
        let filed = try agent.rows("""
            SELECT c.name, COUNT(*) FROM item_categories JOIN categories c ON c.id = category_id GROUP BY c.name ORDER BY c.name
            """).map { [$0[0].text ?? "", "\($0[1].integer ?? 0)"] }
        #expect(filed == [["AI 与智能工具", "148"], ["其他", "149"]])
        #expect(try agent.rows("SELECT COUNT(*) FROM ai_filings").first?.first == .integer(0), "算用户放的，AI 不再改")
        let found = try await agent.get("/v1/items?source=github&q=" + "第 200 盏".addingPercentEncoding(withAllowedCharacters: .alphanumerics)!)
        #expect(found.body["items"].array?.map { $0["lead"].string } == ["lamp-200"])

        #expect(try await Self.look(agent, file).active == .init(total: 297, had: 297, intros: 297, covers: 0))
        #expect(try await Self.move(agent, file) == API.State(phase: .done, total: 297, done: 297, had: 297, left: 297, paused: true))
        #expect(try agent.items().count == 297, "再导一次一个不多")
        // 勾上归档的：只多那三个
        #expect(try await Self.move(agent, file, archived: true).added == 3)
    }

    final class Stopper: @unchecked Sendable { var importer: HiGitHubImporter? }

    @Test("导到一半后台停了，重开自己接着导：不漏不重复") func resumes() async throws {
        let agent = try await Self.paused()
        let file = try H.file(H.export((1...9).map { H.project($0) }))
        let service = agent.agent, stopper = Stopper()
        let first = HiGitHubImporter(library: service.library, downloads: service.downloads, collector: service.gitHubCollector) { record in
            if record.done == 4 { await stopper.importer?.cancel() }
        }
        stopper.importer = first
        _ = try await first.start(path: file.path, archived: false)
        await first.finished()
        #expect(try await first.state() == API.State(phase: .running, total: 9, done: 4, added: 4, left: 4, paused: true))
        agent.stop(keepLibrary: true)

        let again = try await TestAgent.start(library: agent.library)
        defer { again.stop() }
        await again.agent.higithub.finished()
        #expect(try await Self.state(again) == API.State(phase: .done, total: 9, done: 9, added: 9, left: 9, paused: true))
        #expect(try again.items().compactMap { $0["source_id"]?.text } == (1...9).map { "\(5000 + $0)" })
    }

    @Test("文件不见了：停住说清楚；再选一次同一份，从停住的地方接着") func lost() async throws {
        let agent = try await Self.paused()
        let export = H.export((1...4).map { H.project($0) }), file = try H.file(export)
        let service = agent.agent, stopper = Stopper()
        let first = HiGitHubImporter(library: service.library, downloads: service.downloads, collector: service.gitHubCollector) { record in
            if record.done == 3 { await stopper.importer?.cancel() }
        }
        stopper.importer = first
        _ = try await first.start(path: file.path, archived: false)
        await first.finished()
        agent.stop(keepLibrary: true)
        try FileManager.default.removeItem(at: file)

        let again = try await TestAgent.start(library: agent.library)
        defer { again.stop() }
        let halted = try await Self.state(again)
        #expect(halted.phase == .failed && halted.message == "找不到所选文件" && halted.done == 3, "\(halted)")
        #expect(try await Self.move(again, try H.file(export)) == API.State(phase: .done, total: 4, done: 4, added: 4, left: 4, paused: true))
    }

    @Test("himind 里已经有的：只补介绍、分类、点星时间，保存时间不动；用户改过分类、写过为什么收的还是用户那份；在废纸篓里的不动")
    func keeps() async throws {
        let agent = try await Self.paused()
        defer { agent.stop() }
        for n in 1...4 {
            let raw = FakeGitHub.project(name: "lamp-\(n)", id: "\(5000 + n)", without: ["cover", "avatar"])
            _ = try await agent.post("/v1/collect", FakeGitHub.collect(id: "\(5000 + n)", raw: raw))
        }
        let library = agent.agent.library
        // 1 什么都没动过；2 自己放了分类、写了为什么收；3 从「AI 与智能工具」里移出去过；4 扔进了废纸篓
        let tools = try #require(try await library.categories().categories.first { $0.source == "github" && $0.name == "开发与编程" }?.id)
        let ai = try #require(try await library.categories().categories.first { $0.name == "AI 与智能工具" }?.id)
        _ = try await library.file(.init(ids: [2], category: tools, add: true))
        _ = try await library.file(.init(ids: [3], category: ai, add: true))
        _ = try await library.file(.init(ids: [3], category: ai, add: false))
        let own = ProjectIntro(line: "用户自己留着的那句", about: "")
        try await library.saveIntro(own, item: 2)
        _ = try await agent.post(TrashAPI.trash, .object(["ids": .array([.int(4)]), "trashed": .bool(true)]), origin: nil)
        let before = try agent.items()

        let state = try await Self.move(agent, try H.file(H.export((1...5).map { H.project($0) })))
        #expect(state == API.State(phase: .done, total: 5, done: 5, added: 1, had: 4, left: 1, paused: true))
        #expect(try await library.projectIntro(item: 1) == Self.intro(1))
        #expect(try await library.projectIntro(item: 2) == own)
        let filed = try agent.rows("SELECT item_id, category_id FROM item_categories ORDER BY item_id").map { [$0[0].integer, $0[1].integer] }
        #expect(filed == [[1, ai], [2, tools], [5, ai]], "移出去过的不放回：\(filed)")
        #expect(try agent.items().prefix(4).map { $0["saved_at"] } == before.map { $0["saved_at"] })
        #expect(try agent.rows("SELECT trashed_at IS NOT NULL FROM items WHERE id = 4") == [[.integer(1)]])
        #expect(try agent.contents(try #require(before[0]["folder"]?.text)).contains("## 说明书"), "本来有的说明书还在")
        let stars = try agent.rows("SELECT name, state, starred_at FROM github_stars ORDER BY repo_id").map { $0.map { $0.text ?? "" } }
        #expect(stars == [1, 2, 3, 5].map { ["made-up-author/lamp-\($0)", "had", H.starred($0)] })
    }

    @Test("分类：同名的放进去，自己加的照样建、说明带过来，三层的并成两层；himind 里改过的说明不盖，用不上的不建")
    func categories() async throws {
        let agent = try await Self.paused()
        defer { agent.stop() }
        let list = [
            H.category("ai-tools", "AI 与智能工具", note: "会自己干活的都放这里"), H.category("lamps", "台灯", note: "开关灯的"),
            H.category("desk", "桌上的", parent: "lamps"), H.category("deep", "床头的", parent: "desk", note: "睡前用"),
            H.category("closed", "关掉的", enabled: false), H.category("closed-used", "关掉但有东西的", enabled: false), H.category("other", "其他"),
        ]
        let projects = [H.project(1, category: "deep"), H.project(2, category: "closed-used"), H.project(3, category: "没有这个")]
        let file = try H.file(H.export(projects, categories: list))
        let seen = try await Self.look(agent, file)
        #expect(seen.matched == 2 && seen.fresh == ["台灯", "桌上的", "床头的", "关掉但有东西的"])
        try await Self.move(agent, file)
        let library = agent.agent.library
        let now = try await library.categories().categories.filter { $0.source == "github" }
        #expect(now.count == 16, "先建好的十二个，加上新建的四个")
        func one(_ name: String) throws -> CategoryAPI.Category { try #require(now.first { $0.name == name }) }
        let lamps = try one("台灯")
        #expect(lamps.note == "开关灯的" && lamps.parent == nil)
        let (bed, desk) = (try one("床头的"), try one("桌上的"))
        #expect(bed.parent == lamps.id && desk.parent == lamps.id && bed.note == "睡前用")
        #expect(try one("AI 与智能工具").note == "会自己干活的都放这里", "先建好时那句换成用户写的")
        let filed = try agent.rows("""
            SELECT i.source_id, c.name FROM item_categories JOIN categories c ON c.id = category_id JOIN items i ON i.id = item_id ORDER BY 1
            """)
        #expect(filed.map { $0.map { $0.text ?? "" } } == [["5001", "床头的"], ["5002", "关掉但有东西的"]], "对不上分类的留着没归类")

        _ = try await library.setCategoryNote(try one("AI 与智能工具").id, to: "用户后来改的")
        try await Self.move(agent, file)
        let after = try await library.categories().categories.filter { $0.source == "github" }
        let kept = after.first { $0.name == "AI 与智能工具" }?.note
        #expect(after.count == 16 && kept == "用户后来改的")
    }

    @Test("标签表：没有的添上，说明带过来；himind 里自己写过说明的不盖；项目上的照表里的写法") func tags() async throws {
        let agent = try await Self.paused()
        defer { agent.stop() }
        let library = agent.agent.library
        _ = try await library.changeTags(.init(.add, name: "出差用", note: "自己写的"))
        _ = try await library.changeTags(.init(.add, name: "智能家居"))
        let (before, preset) = (try await library.usageTags(), try #require(UsageTags.all.first))
        let table = [("出差用", "那边写的"), ("智能 家居", "灯和插座"), ("睡前用", "关灯用的"), (preset.name, "那边改过的"), ("", "没有名字的")]
        try await Self.move(agent, try H.file(H.export([H.project(1)], tags: table.map { (name: $0.0, note: $0.1) })))
        let after = try await library.usageTags()
        let notes = Dictionary(uniqueKeysWithValues: after.map { ($0.name, $0.note) })
        #expect(notes["出差用"] == "自己写的" && notes["智能家居"] == "灯和插座" && notes["睡前用"] == "关灯用的" && notes[preset.name] == preset.note)
        let fresh = Set(after.map(\.name)).subtracting(before.map(\.name))
        #expect(fresh.isSubset(of: ["睡前用", "命令行工具"]) && fresh.contains("睡前用"), "\(fresh)")
        let item = try #require(try await Self.wall(agent).first?.id)
        #expect(try await library.projectIntro(item: item)?.tags == ["智能家居", "命令行工具"])
    }

    @Test("选错文件：说清哪里不对，什么都不动；一个项目缺编号只跳过它") func wrong() async throws {
        let agent = try await Self.paused()
        defer { agent.stop() }
        let cases: [(URL, String)] = [
            (URL(filePath: "/没有/这个.json"), "找不到所选文件"),
            (try H.file(Data("[1, 2]".utf8)), HiGitHubExport.Wrong.other.message), (try H.file(Data("不是 JSON".utf8)), HiGitHubExport.Wrong.other.message),
            (try H.file(.object(["formatVersion": .int(1), "items": .array([])])), HiGitHubExport.Wrong.other.message),
            (try H.file(Data("{\"formatVersion\": 1, \"colle".utf8)), "文件不完整，无法读取。请在 HiGitHub 中重新下载一份"),
            (try H.file(H.export([H.project(1)], version: 2)), "这份导出来自更新版本的 HiGitHub，请先更新 himind"),
            (try H.file(H.export([])), "这份导出中没有项目"),
        ]
        for (file, why) in cases {
            for (path, body) in [(API.look, ["path": JSONValue.string(file.path)]), (API.start, ["path": .string(file.path), "archived": .bool(false)])] {
                let reply = try await agent.post(path, .object(body), origin: nil)
                #expect(reply.status == 400 && reply.body["error"].string == why, "\(reply.body)")
            }
        }
        #expect(try await Self.state(agent).phase == .idle)
        #expect(try agent.items().isEmpty)
        #expect(try await agent.post(API.look, .object(["path": .string("x.json")]), origin: nil).status == 400)
        #expect(try await agent.post(API.look, .object(["path": .string("/x.json")])).status == 403, "插件、网页碰不到")

        let bad = JSONValue.object(["id": .int(9), "repository": .object(["name": .string("没有编号")])])
        let state = try await Self.move(agent, try H.file(H.export([H.project(1), bad])))
        #expect(state.added == 1 && state.total == 1 && state.unreadable == 1)
    }

    @Test("封面：带着图的用那张，不上网；重新抓取以后还是它；图坏了的照没图的办") func covers() async throws {
        let agent = try await Self.paused()
        defer { agent.stop() }
        let picture = try #require(FakeImageServer.solid((200, 40, 40), 640, 320, .png))
        try await Self.move(agent, try H.file(H.export((1...3).map { H.project($0, manual: $0 == 3) }, covers: [1: picture, 2: Data("不是图".utf8)])))
        await agent.downloaded()
        func files() throws -> [[String]] {
            try agent.rows("SELECT item_id, url, state, poster FROM files ORDER BY item_id, name").map { row in
                row.map { $0.text ?? "\($0.integer ?? -1)" }
            }
        }
        #expect(try files() == [["1", "himind-cover:HiGitHub", "done", "1"]])
        let shown = try await Self.wall(agent).map { $0.media.first?.thumb?.hasPrefix("himind://files/thumb/") == true }
        #expect(shown == [false, false, true], "只有第一个有封面，另外两个照没图的画")
        #expect(try await Self.wall(agent).first?.savedAt == H.date(H.stamp(1_000_003)), "没点过星的照收进 HiGitHub 的时间排")
        #expect(try agent.rows("SELECT COUNT(*) FROM github_stars") == [[.integer(2)]])
        let raw = FakeGitHub.project(name: "lamp-1", id: "5001", without: ["avatar"])
        _ = try await agent.post("/v1/collect", FakeGitHub.collect("refresh", id: "5001", raw: raw))
        let covers = try files().filter { $0[3] == "1" }
        #expect(covers == [["1", "himind-cover:HiGitHub", "done", "1"]], "项目自己也有封面，还是用搬来的")
        #expect(try await agent.agent.library.projectIntro(item: 1) == Self.intro(1))
    }
}

extension FakeHiGitHub {
    static func date(_ text: String) -> Date? { HiGitHubExport.date(.string(text)) }
}
