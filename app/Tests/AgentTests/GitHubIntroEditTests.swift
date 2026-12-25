import Foundation
import Shared
import Testing
@testable import Agent

/// 自己改 GitHub 项目的介绍和标签、AI 重写的先看再换（GitHub这条线第 13 张，Library+IntroEdit）。模型是假的，项目全是编的。
@Suite struct GitHubIntroEditTests {
    typealias API = ProjectIntroAPI
    typealias Writing = GitHubIntroWritingTests

    static let intro = GitHubIntroTests.full

    /// 存一个项目，给它这一份介绍（nil 是没有介绍）
    private func saved(_ intro: ProjectIntro? = Self.intro, choose: Bool = true) async throws -> (TestAgent, IntroModel, Int64) {
        let model = IntroModel()
        let agent = try await Writing.start([model], choose: false)
        let item = try await Writing.save(agent, 1)
        if let intro { #expect(try await agent.agent.library.saveIntro(intro, item: item)) }
        if choose { try await Writing.use(agent, "fake0") }
        return (agent, model, item)
    }

    /// 照这份介绍改几样，像窗口那样发
    private func edit(_ agent: TestAgent, _ item: Int64, _ intro: ProjectIntro = Self.intro, release: [ProjectIntro.Part]? = nil,
                      _ change: (inout API.Edit) -> Void) async throws -> TestAgent.Reply {
        var body = API.Edit(id: item, line: intro.line, about: intro.about, abilities: intro.abilities, scenes: intro.scenes, tags: intro.tags,
                            tech: intro.tech, release: release)
        change(&body)
        return try await agent.post(API.edit, try JSONValue.parse(try WindowAPI.encoder.encode(body)), origin: nil)
    }

    private func rewrite(_ agent: TestAgent, _ item: Int64) async throws {
        #expect(try await agent.post(API.write, .object(["id": .int(item)]), origin: nil).status == 200)
        await Writing.settle(agent)
    }

    private func decide(_ agent: TestAgent, _ item: Int64, _ action: String) async throws -> TestAgent.Reply {
        try await agent.post(API.draft, .object(["id": .int(item), "action": .string(action)]), origin: nil)
    }

    private func text(_ agent: TestAgent) throws -> String {
        try agent.contents(try #require(try agent.items().first?["folder"]?.text))
    }

    @Test("自己改一句话和标签：详情、内容.md、搜索都跟着变，只有真改了的几样记着；空的、重复的标签不要") func edits() async throws {
        let (agent, _, item) = try await saved()
        defer { agent.stop() }
        let reply = try await edit(agent, item) { body in
            body.line = "  床头那盏灯的开关 "
            body.tags = ["智能家居", " ", "睡前用", "睡前用"]
        }
        #expect(reply.status == 200, "\(reply.body)")
        let intro = try #require(try await Writing.project(agent, item).intro)
        #expect(intro.line == "床头那盏灯的开关" && intro.tags == ["智能家居", "睡前用"] && intro.edited == [.line, .tags], "\(intro)")
        #expect(intro.about == Self.intro.about && intro.usage == Self.intro.usage && intro.aliases == Self.intro.aliases, "没改的一样不少")
        #expect(try text(agent).contains("床头那盏灯的开关"))
        #expect(try await Writing.found(agent, "睡前用") == [item])
        #expect(try await edit(agent, item, intro) { _ in }.status == 200)
        #expect(try await Writing.project(agent, item).intro == intro, "防：打开又保存，什么都没改却多记了几样")
    }

    @Test("重写的先存着：原来那份不动，说换才换；自己改过的几样换上以后还在（防：AI 把用户改的盖掉）") func accepts() async throws {
        let (agent, _, item) = try await saved()
        defer { agent.stop() }
        #expect(try await edit(agent, item) { $0.line = "床头那盏灯的开关" }.status == 200)
        let before = try await Writing.project(agent, item).intro, page = try text(agent)
        try await rewrite(agent, item)
        let waiting = try await Writing.project(agent, item)
        let draft = try #require(waiting.draft)
        #expect(waiting.intro == before && waiting.introState == nil)
        #expect(try text(agent) == page, "防：还没说换，内容.md 先变了")
        #expect(draft.line == "床头那盏灯的开关" && draft.about != Self.intro.about, "\(draft)")

        #expect(try await decide(agent, item, "accept").status == 200)
        let after = try await Writing.project(agent, item)
        #expect(after.intro == draft && after.draft == nil && after.intro?.edited == [.line], "\(after)")
        #expect(try await decide(agent, item, "accept").status == 200, "再点一次不出错")
        #expect(try await Writing.project(agent, item).intro == draft)
    }

    @Test("不要重写的：一个字不变，草稿没了；不再留住的那几样，下回重写就能换") func discards() async throws {
        let (agent, _, item) = try await saved()
        defer { agent.stop() }
        #expect(try await edit(agent, item) { $0.line = "床头那盏灯的开关" }.status == 200)
        let mine = try #require(try await Writing.project(agent, item).intro), page = try text(agent)
        try await rewrite(agent, item)
        #expect(try await decide(agent, item, "discard").status == 200)
        let after = try await Writing.project(agent, item)
        #expect(after.intro == mine && after.draft == nil)
        #expect(try text(agent) == page)

        #expect(try await edit(agent, item, mine, release: [.line]) { _ in }.status == 200)
        #expect(try await Writing.project(agent, item).intro?.edited == nil)
        try await rewrite(agent, item)
        #expect(try await Writing.project(agent, item).draft?.line == "一句命令开关桌上那盏编出来的台灯")
    }

    @Test("还没有介绍的自己先写了一句：AI 后来把别的几样补上，不用再问，那一句还是自己的") func fills() async throws {
        let (agent, _, item) = try await saved(nil)
        defer { agent.stop() }
        let blank = ProjectIntro(line: "", about: "")
        #expect(try await edit(agent, item, blank) { $0.line = "床头那盏灯的开关" }.status == 200)
        #expect(try await Writing.project(agent, item).intro?.edited == [.line])
        try await rewrite(agent, item)
        let project = try await Writing.project(agent, item)
        #expect(project.draft == nil && project.intro?.line == "床头那盏灯的开关" && project.intro?.abilities.isEmpty == false, "\(project)")
    }

    @Test("写得不对的说清楚，一个字不动；没有这个项目的 404；带 Origin 的不收") func refuses() async throws {
        let (agent, _, item) = try await saved(choose: false)
        defer { agent.stop() }
        let long = String(repeating: "灯", count: 81)
        let bad: [(said: String, line: String, tags: [String])] = [
            ("请填写一句话介绍", " ", []), ("最多 80 个字，现在有 81 个", long, []), ("用途标签最多 4 条，现在有 5 条", "台灯", ["一", "二", "三", "四", "五"]),
        ]
        for (said, line, tags) in bad {
            let reply = try await edit(agent, item) { body in (body.line, body.tags) = (line, tags) }
            let error: String = reply.body["error"].string ?? ""
            #expect(reply.status == 400 && error.contains(said), "\(error)")
        }
        #expect(try await Writing.project(agent, item).intro == Self.intro)
        #expect(try await edit(agent, 999) { _ in }.status == 404)
        #expect(try await decide(agent, 999, "accept").status == 404)
        #expect(try await decide(agent, item, "maybe").status == 400)
        #expect(try await agent.post(API.draft, .object(["id": .int(item), "action": .string("accept")]), origin: TestAgent.pluginOrigin).status == 403)
    }

    @Test("能挑的标签：标签表里的都在，用得多的在前，自己起的也在；技术标签只列用着的") func tags() async throws {
        let (agent, _, item) = try await saved(choose: false)
        defer { agent.stop() }
        #expect(try await edit(agent, item) { $0.tags = ["睡前用", "提示词"] }.status == 200)
        let tags = try WindowAPI.decoder.decode(ProjectTagsAPI.Tags.self, from: try await agent.get(ProjectTagsAPI.list).data)
        #expect(tags.usage.prefix(3).map(\.name) == ["提示词", "睡前用", "AI 助手"])
        #expect(tags.usage.prefix(3).map(\.count) == [1, 1, 0])
        let names = Set(tags.usage.map(\.name)), known = Set(UsageTags.all.map(\.name)).union(Self.intro.tags).union(["睡前用"])
        #expect(names == known && tags.usage.count == known.count, "从项目上拿下来的标签还留在表里：\(names.symmetricDifference(known))")
        #expect(Set(tags.tech.map(\.name)) == Set(Self.intro.tech) && tags.tech.allSatisfy { $0.count == 1 }, "\(tags.tech)")
    }
}
