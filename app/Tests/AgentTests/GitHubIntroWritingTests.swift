import Foundation
import Shared
import Testing
@testable import Agent

/// AI 写 GitHub 项目的中文介绍，从头走一遍（GitHub这条线第 08 张，IntroWriter、Library+IntroQueue）：像插件那样存、像窗口那样选模型，
/// 模型是假的（IntroModel），项目、说明书全是编的。
@Suite struct GitHubIntroWritingTests {
    typealias API = ProjectIntroAPI
    typealias Model = IntroModel
    typealias G = FakeGitHub

    /// 用这几个假的模型开一个后台；choose 是一开始就选第一个
    static func start(_ models: [Model], choose: Bool = true, on library: URL? = nil, clock: TestClock? = nil,
                      pace: IntroWriter.Pace = .init()) async throws -> TestAgent {
        let known = Dictionary(uniqueKeysWithValues: models.enumerated().map { ("fake\($0)", $1) })
        let agent = try await TestAgent.start(library: library, clock: clock, localAskers: { id, _ in known[id] }, introPace: pace)
        if choose { try await use(agent, "fake0") }
        return agent
    }

    static func use(_ agent: TestAgent, _ model: String?) async throws {
        let choice = JSONValue.object(["feature": .string("projectIntro"), "model": model.map(JSONValue.string) ?? .null])
        let set = try await agent.post(AIModelAPI.use, choice, origin: nil)
        #expect(set.status == 200, "\(set.body)")
    }

    /// 存第 n 个项目，回它的编号
    @discardableResult
    static func save(_ agent: TestAgent, _ n: Int, _ extra: [String: JSONValue] = [:]) async throws -> Int64 {
        let raw = G.project(name: "lamp-\(n)", id: "\(5000 + n)", readme: G.readme("<p>第 \(n) 盏的说明书</p>"), extra: extra, without: ["cover", "avatar"])
        let reply = try await agent.post("/v1/collect", G.collect(id: "\(5000 + n)", raw: raw))
        #expect(reply.status == 200, "\(reply.body)")
        return try #require(try agent.rows("SELECT id FROM items WHERE source_id = '\(5000 + n)'").first?[0].integer)
    }

    /// 眼下能写的都写完
    static func settle(_ agent: TestAgent) async {
        await agent.agent.introWriter.wake()
        await agent.agent.introWriter.idle()
    }

    static func state(_ agent: TestAgent) async throws -> API.State {
        try WindowAPI.decoder.decode(API.State.self, from: try await agent.get(API.intros).data)
    }

    static func act(_ agent: TestAgent, _ action: String) async throws -> TestAgent.Reply {
        try await agent.post(API.intros, .object(["action": .string(action)]), origin: nil)
    }

    static func project(_ agent: TestAgent, _ item: Int64) async throws -> SavedArticle.Project {
        let reply = try WindowAPI.decoder.decode(SavedArticle.Reply.self, from: try await agent.get("\(SavedArticle.path)?id=\(item)").data)
        return try #require(reply.project)
    }

    /// 放在哪几个分类
    static func filed(_ agent: TestAgent, _ item: Int64) throws -> [String] {
        try agent.rows("SELECT c.name FROM item_categories JOIN categories c ON c.id = category_id WHERE item_id = \(item)").compactMap { $0[0].text }
    }

    static func category(_ agent: TestAgent, _ name: String) async throws -> Int64 {
        try #require(try await agent.agent.library.categories().categories.first { $0.source == "github" && $0.name == name }?.id)
    }

    static func found(_ agent: TestAgent, _ text: String) async throws -> [Int64] {
        let page = try await agent.get("/v1/items?source=github&q=" + text.addingPercentEncoding(withAllowedCharacters: .alphanumerics)!).data
        return try WindowAPI.decoder.decode(WindowAPI.Page.self, from: page).items.map(\.id)
    }

    @Test("选了模型以后存的：自己写上七样，换个说法也搜得到，放进它挑的分类、记成 AI 放的；只发项目公开的字和 GitHub 那一套分类") func writes() async throws {
        let model = Model()
        let agent = try await Self.start([model])
        defer { agent.stop() }
        let item = try await Self.save(agent, 1)
        await Self.settle(agent)
        let project = try await Self.project(agent, item)
        let whole = try GitHubIntroAnswerTests.read([:]).intro
        #expect(project.intro == whole && project.introState == nil, "\(project)")
        #expect(try await Self.found(agent, "关灯用的") == [item], "名字、简介里都没有这几个字")
        #expect(try agent.contents(try #require(try agent.items().first?["folder"]?.text)).contains("## 什么时候用得上"))
        #expect(try Self.filed(agent, item) == ["AI 与智能工具"])
        #expect(try agent.rows("SELECT model FROM ai_filings WHERE item_id = \(item)") == [[.text("假的模型")]], "用户能撤")
        #expect(try await Self.state(agent) == API.State())

        let asked = try #require(model.asked.first)
        #expect(model.asked.count == 1 && asked.project == "\(G.owner)/lamp-1" && asked.repository["readme"].string == "第 1 盏的说明书")
        #expect(asked.repository["topics"].array?.count == 2 && asked.repository["primaryLanguage"].string == "Swift")
        let own = try await agent.agent.library.categories().categories.filter { $0.source == "github" }
        #expect(Set(asked.categories.compactMap { $0["id"].string }) == Set(own.map { "\($0.id)" }) && !own.isEmpty)
        #expect(asked.categories.contains { $0["note"].string != nil }, "分类说明一起给")

        // 有了介绍的，再存一回不重写
        _ = try await agent.post("/v1/collect", G.collect("refresh", id: "5001", raw: G.project(name: "lamp-1", id: "5001", without: ["cover", "avatar"])))
        await Self.settle(agent)
        #expect(model.asked.count == 1)
    }

    @Test("写错了当场说清再问一回；还不对的不写进去、写明为什么，过五分钟、一小时各再来，往后等用户点重试") func unfit() async throws {
        let clock = TestClock(), bad = ["usageTags": Model.list(["编的标签"])]
        let model = Model { _, nth in nth == 1 ? .with(["oneLine": .null]) : .usual }
        let agent = try await Self.start([model], clock: clock)
        defer { agent.stop() }
        let first = try await Self.save(agent, 1)
        await Self.settle(agent)
        #expect(model.asked.map(\.complaint) == [nil, "你上一次写的不合格：「一句话」有 0 个字，要求 8 到 40 个字。改正这一处，其他要求不变，重新返回完整的对象。"])
        #expect(try await Self.project(agent, first).intro != nil)

        model.now { _, _ in .with(bad) }
        let item = try await Self.save(agent, 2)
        await Self.settle(agent)
        #expect(model.asked.count == 4)
        let waiting = try await Self.project(agent, item)
        #expect(waiting.intro == nil && waiting.introState == .init(phase: .waiting), "\(waiting)")
        #expect(try Self.filed(agent, item).isEmpty)
        #expect(try await Self.found(agent, "编的标签").isEmpty)
        for (hours, asked) in [(0.05, 4), (0.05, 6), (0.9, 6), (0.2, 8), (100, 8)] {
            clock.advance(hours: hours)
            await Self.settle(agent)
            #expect(model.asked.count == asked, "又过了 \(hours) 小时")
        }
        let failed = try await Self.project(agent, item)
        #expect(failed.introState == .init(phase: .failed, problem: "模型的回复不符合要求：用途标签「编的标签」不在标签表里"), "\(failed)")
        #expect(try await Self.state(agent) == API.State(failed: 1))

        model.now { _, _ in .usual }
        #expect(try await Self.act(agent, "retry").status == 200)
        await Self.settle(agent)
        #expect(try await Self.project(agent, item).intro != nil)
    }

    @Test("用户放过分类的不动、也不问分类；用户移出去过的那个不给它挑；拿不准的留着尚未归类") func respects() async throws {
        let model = Model()
        let agent = try await Self.start([model], choose: false)
        defer { agent.stop() }
        let library = agent.agent.library
        let mine = try await Self.save(agent, 1), refused = try await Self.save(agent, 2)
        let ai = try await Self.category(agent, "AI 与智能工具"), coding = try await Self.category(agent, "开发与编程")
        _ = try await library.file(.init(ids: [mine], category: coding, add: true))
        _ = try await library.file(.init(ids: [refused], category: ai, add: true))
        _ = try await library.file(.init(ids: [refused], category: ai, add: false))
        try await Self.use(agent, "fake0")
        #expect(try await Self.state(agent) == API.State(missing: 2), "以前存的不自己写")
        await Self.settle(agent)
        #expect(model.asked.isEmpty)

        #expect(try await Self.act(agent, "fill").status == 200)
        await Self.settle(agent)
        #expect(model.projects == ["lamp-2", "lamp-1"], "墙上靠前的先写")
        #expect(model.asked[1].categories.isEmpty)
        #expect(try Self.filed(agent, mine) == ["开发与编程"])
        #expect(!model.asked[0].categories.contains { $0["id"].string == "\(ai)" })
        #expect(try Self.filed(agent, refused).isEmpty)
        #expect(try await Self.project(agent, mine).intro != nil)
        #expect(try await Self.project(agent, refused).intro != nil)
        #expect(try await Self.state(agent) == API.State())
    }

    @Test("没选模型：照样能看能搜，点开说没选；要补写的说清去哪选") func unset() async throws {
        let model = Model()
        let agent = try await Self.start([model], choose: false)
        defer { agent.stop() }
        let item = try await Self.save(agent, 1)
        await Self.settle(agent)
        #expect(try await Self.project(agent, item).introState == .init(phase: .unset))
        #expect(try await Self.found(agent, "编出来的小台灯") == [item])
        #expect(try await Self.state(agent) == API.State(missing: 1))
        let refused = try await Self.act(agent, "fill")
        #expect(refused.status == 428 && refused.body["error"].string == "未选择模型，请在设置的「AI 功能」中为「GitHub 项目介绍」选择", "\(refused.body)")
        #expect(try await agent.post(API.write, .object(["id": .int(item)]), origin: nil).status == 428)
        #expect(try await agent.post(API.write, .object(["id": .int(999)]), origin: nil).status == 404)
        #expect(try await agent.post(API.write, .object(["id": .int(item)]), origin: "chrome-extension://abc").status == 403)
        #expect(model.asked.isEmpty)
    }

    @Test("密钥不对：整队停住写清原因，后面的不问，项目照样能看能搜；换个模型自己接上。不用了就不排了") func stops() async throws {
        let broken = Model { _, _ in .fails(.init(message: "密钥不对")) }, good = Model(name: "另一个假的模型")
        let agent = try await Self.start([broken, good])
        defer { agent.stop() }
        let first = try await Self.save(agent, 1)
        await Self.settle(agent)
        let second = try await Self.save(agent, 2)
        await Self.settle(agent)
        #expect(broken.asked.count == 1, "停住了，第二个没问")
        let stopped = try await Self.state(agent)
        #expect(stopped.waiting == 2 && stopped.stopped == "密钥不对" && stopped.until != nil, "写着几点自己再试：\(stopped)")
        #expect(try await Self.project(agent, second).introState == .init(phase: .failed, problem: "密钥不对"))
        #expect(try await Self.found(agent, "编出来的小台灯") == [second, first])

        try await Self.use(agent, "fake1")
        try await PhoneInboxTests.waitUntil { good.asked.count == 2 }
        await Self.settle(agent)
        #expect(good.projects == ["lamp-2", "lamp-1"])
        #expect(try await Self.state(agent) == API.State())

        good.now { _, _ in .hangs }
        try await Self.save(agent, 3)
        try await Self.use(agent, nil)
        let off = try await Self.state(agent)
        #expect(off == API.State(missing: 1), "不用了：排着的拿掉：\(off)")
    }

    @Test("问到一半换了模型、不用了：原来那个模型没写成的不算数，不拿它的原因停住整队") func switched() async throws {
        let wrong = AIClient.Failure(message: "密钥不对")
        let old = Model { _, _ in .waitsToFail(wrong) }, new = Model(name: "另一个假的模型")
        (old.holding, new.holding) = (true, true)
        let agent = try await Self.start([old, new])
        defer { agent.stop() }
        try await Self.save(agent, 1)
        try await PhoneInboxTests.waitUntil { old.asked.count == 1 }
        try await Self.use(agent, "fake1")
        old.holding = false
        try await PhoneInboxTests.waitUntil { new.asked.count == 1 }
        try #require(new.asked.count == 1, "新选的一直没开工，后面的不用再等")
        await Self.settle(agent)
        #expect(try await Self.state(agent) == API.State(), "新选的接着写好了")

        new.now { _, _ in .waitsToFail(wrong) }
        try await Self.save(agent, 2)
        try await PhoneInboxTests.waitUntil { new.asked.count == 2 }
        try await Self.use(agent, nil)
        new.holding = false
        await Self.settle(agent)
        let off = try await Self.state(agent)
        #expect(off == API.State(missing: 1), "\(off)")
    }

    @Test("模型忙：排着的等着、写几点再来，到点自己接上；连着三个写不成的整队停住") func busy() async throws {
        let long = AIClient.Failure(message: "太频繁了", temporary: .busy, wait: 600)
        let model = Model { _, _ in .fails(long) }
        let agent = try await Self.start([model])
        defer { agent.stop() }
        let first = try await Self.save(agent, 1)
        await Self.settle(agent)
        let held = try await Self.state(agent)
        #expect(held.waiting == 1 && held.held == "模型繁忙，稍后自动继续" && (held.until?.timeIntervalSinceNow ?? 0) > 500, "\(held)")
        #expect(try await Self.project(agent, first).introState == .init(phase: .waiting))
        // 用户等不及，点了这一个：马上再问
        model.now { _, nth in nth == 2 ? .fails(.init(message: "太频繁了", temporary: .busy, wait: 0.2)) : .usual }
        #expect(try await agent.post(API.write, .object(["id": .int(first)]), origin: nil).status == 200)
        try await PhoneInboxTests.waitUntil { try await Self.project(agent, first).intro != nil }
        #expect(model.asked.count == 3)

        model.now { _, _ in .says("我先看看这个项目。") }
        for n in 2...5 { try await Self.save(agent, n) }
        await Self.settle(agent)
        let stopped = try await Self.state(agent)
        #expect(stopped.stopped == "连续 3 个项目未能生成：模型的回复不符合要求：返回的不是完整的 JSON 对象" && stopped.waiting == 4, "\(stopped)")
        #expect(model.asked.count == 9, "第四个没问")
    }

    @Test("写到一半后台停了：重开接着写排着的，写好的不重问") func resumes() async throws {
        let model = Model { _, nth in nth == 2 ? .hangs : .usual }
        let agent = try await Self.start([model])
        let first = try await Self.save(agent, 1)
        await Self.settle(agent)
        let second = try await Self.save(agent, 2)
        try await PhoneInboxTests.waitUntil { model.asked.count == 2 }
        agent.stop(keepLibrary: true)

        let next = Model()
        let again = try await Self.start([next], choose: false, on: agent.library)
        defer { again.stop() }
        try await PhoneInboxTests.waitUntil { try await Self.project(again, second).intro != nil }
        #expect(next.projects == ["lamp-2"])
        #expect(try await Self.project(again, first).intro != nil)
    }

    @Test("以前存的：点了补写才写，停下以后不再写；停着也能单写一个；有介绍的能重新写，先存成草稿，写坏了没有草稿") func fills() async throws {
        let model = Model()
        let agent = try await Self.start([model], choose: false)
        defer { agent.stop() }
        let items = [try await Self.save(agent, 1), try await Self.save(agent, 2), try await Self.save(agent, 3)]
        try await agent.agent.library.saveIntro(HiGitHubImportTests.intro(3), item: items[2])
        try await Self.use(agent, "fake0")
        #expect(try await Self.state(agent) == API.State(missing: 2), "搬来的已经有介绍")
        #expect(try await Self.project(agent, items[0]).introState == .init(phase: .idle))
        try await Self.save(agent, 4, ["description": .string("另一盏")])
        try await PhoneInboxTests.waitUntil { try await Self.state(agent) == API.State(missing: 2) }
        model.now { _, _ in .waits }
        model.holding = true
        let filling = try await Self.act(agent, "fill")
        #expect(filling.body["waiting"].int == 2 && filling.body["filling"].int == 2, "\(filling.body)")
        try await PhoneInboxTests.waitUntil { model.asked.count == 2 }
        #expect(try await Self.act(agent, "stop").body["waiting"].int == 0)
        model.holding = false
        await Self.settle(agent)
        #expect(model.projects == ["lamp-4", "lamp-2"], "手上那一个写完，后面的不写")
        #expect(try await Self.state(agent) == API.State(missing: 1))

        #expect(try await agent.post(API.write, .object(["id": .int(items[0])]), origin: nil).status == 200)
        await Self.settle(agent)
        #expect(model.projects == ["lamp-4", "lamp-2", "lamp-1"] && model.holding == false)
        #expect(try await Self.state(agent) == API.State())

        model.now { _, _ in .with(["aliases": .null]) }
        _ = try await agent.post(API.write, .object(["id": .int(items[2])]), origin: nil)
        await Self.settle(agent)
        let spoiled = try await Self.project(agent, items[2])
        #expect(spoiled.intro == HiGitHubImportTests.intro(3) && spoiled.draft == nil)
        model.now { _, _ in .usual }
        _ = try await agent.post(API.write, .object(["id": .int(items[2])]), origin: nil)
        await Self.settle(agent)
        let rewritten = try await Self.project(agent, items[2])
        #expect(rewritten.draft?.line == "一句命令开关桌上那盏编出来的台灯" && rewritten.introState == nil, "\(rewritten)")
        #expect(rewritten.intro == HiGitHubImportTests.intro(3), "防：没看过就换掉了原来那份")
    }

    @Test("到点该重试的正好进了废纸篓、说明书又在下：都先不写也不空转；放回来、下好了自己接上") func sidelined() async throws {
        let clock = TestClock(), model = Model { _, _ in .with(["usageTags": Model.list(["编的标签"])]) }
        let agent = try await Self.start([model], clock: clock)
        defer { agent.stop() }
        let item = try await Self.save(agent, 1), library = agent.agent.library
        func trash(_ on: Bool) async throws {
            let reply = try await agent.post(TrashAPI.trash, .object(["ids": .array([.int(item)]), "trashed": .bool(on)]), origin: nil)
            #expect(reply.status == 200, "\(reply.body)")
        }
        await Self.settle(agent)
        #expect(model.asked.count == 2)
        try await trash(true)
        clock.advance(hours: 1)
        await Self.settle(agent)
        #expect(model.asked.count == 2, "在废纸篓里")
        var wait = try await library.introWait()
        #expect(wait == nil)

        try agent.sql("INSERT INTO github_readmes (item_id) VALUES (\(item))")
        try await trash(false)
        await agent.agent.introWriter.idle()
        #expect(model.asked.count == 2, "说明书又在下")
        wait = try await library.introWait()
        #expect(wait == nil, "算上它会一直空转")

        try agent.sql("DELETE FROM github_readmes")
        model.now { _, _ in .usual }
        try await trash(true)
        try await trash(false)
        try await PhoneInboxTests.waitUntil { try await Self.project(agent, item).intro != nil }
    }

    @Test("说明书还在下的先不写，下到了再写；选了写介绍的模型，自动归类不再问 GitHub 的项目") func waits() async throws {
        let model = Model(), fake = try FakeDecisionServer.start(), site = try FakeGitHubSite.start()
        site.put(FakeHiGitHub.owner, "lamp-1", id: 5001, readme: "<article class=\"markdown-body\"><p>第 1 盏的说明书</p></article>")
        let agent = try await TestAgent.start(gitHub: site.endpoints, localAskers: { id, _ in id == "fake0" ? model : nil })
        defer { agent.stop(); fake.stop(); site.stop() }
        let decide = #"{"name":"假的 Jev","url":"\#(fake.typesafe)","model":"jev-1","key":"\#(FakeDecisionServer.key)","format":"typesafe"}"#
        let added = try await agent.send("POST", AIModelAPI.models, body: Data(decide.utf8), origin: nil)
        let id = try #require(added.body["models"].array?.last?["id"].string)
        #expect(try await agent.post(AIModelAPI.use, .object(["feature": .string("quickDecide"), "model": .string(id)]), origin: nil).status == 200)
        #expect(try await agent.post(ReasonAPI.filling, .object(["on": .bool(false)]), origin: nil).status == 200)
        try await Self.use(agent, "fake0")

        try await agent.agent.library.pauseReadmes(true)
        let bare = FakeHiGitHub.project(1, said: ["oneLine": .null, "detailedSummary": .null])
        try await HiGitHubImportTests.move(agent, try FakeHiGitHub.file(FakeHiGitHub.export([bare])))
        let item = try #require(try agent.rows("SELECT id FROM items").first?[0].integer)
        #expect(try await agent.post(API.write, .object(["id": .int(item)]), origin: nil).status == 200)
        await Self.settle(agent)
        #expect(try await Self.state(agent).waiting == 1)
        #expect(model.asked.isEmpty, "说明书还没到")
        _ = try await agent.post(HiGitHubAPI.readmes, .object(["action": .string("resume")]), origin: nil)
        try await PhoneInboxTests.waitUntil { try await Self.project(agent, item).intro != nil }
        #expect(model.asked.first?.repository["readme"].string == "第 1 盏的说明书")

        try await Self.save(agent, 2)
        await agent.agent.filer.wake()
        await agent.agent.filer.idle()
        #expect(fake.asked.isEmpty, "分类归写介绍的那一回：\(fake.asked)")
    }
}
