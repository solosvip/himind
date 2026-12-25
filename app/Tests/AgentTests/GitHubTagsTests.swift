import Foundation
import Shared
import Testing
@testable import Agent

/// 用途标签表和待确认的建议（GitHub这条线第 15 张，Library+Tags、TagRecords）。模型是假的，项目、标签全是编的。
@Suite struct GitHubTagsTests {
    typealias API = ProjectTagsAPI
    typealias Writing = GitHubIntroWritingTests
    typealias Model = IntroModel

    /// 存几个项目，各贴这几个标签
    static func saved(_ tags: [[String]]) async throws -> (TestAgent, [Int64]) {
        let agent = try await Writing.start([Model()], choose: false)
        var items: [Int64] = []
        for (index, tags) in tags.enumerated() {
            let item = try await Writing.save(agent, index + 1)
            var intro = GitHubIntroTests.full
            intro.tags = tags
            #expect(try await agent.agent.library.saveIntro(intro, item: item))
            items.append(item)
        }
        return (agent, items)
    }

    static func table(_ agent: TestAgent) async throws -> API.Tags {
        try WindowAPI.decoder.decode(API.Tags.self, from: try await agent.get(API.list).data)
    }

    static func count(_ agent: TestAgent, _ name: String) async throws -> Int? {
        try await table(agent).usage.first { $0.name == name }?.count
    }

    static func send(_ agent: TestAgent, _ change: API.Change) async throws -> TestAgent.Reply {
        try await agent.post(API.change, try JSONValue.parse(try WindowAPI.encoder.encode(change)), origin: nil)
    }

    /// 改一样，回后台说的和撤销编号
    static func change(_ agent: TestAgent, _ change: API.Change) async throws -> Undoable<API.Changed> {
        let reply = try await send(agent, change)
        #expect(reply.status == 200, "\(reply.body)")
        return try WindowAPI.decoder.decode(Undoable<API.Changed>.self, from: reply.data)
    }

    static func undo(_ agent: TestAgent, _ step: Int64?) async throws {
        let undo = try #require(step)
        #expect(try await agent.post(TrashAPI.undo, .object(["undo": .int(undo)]), origin: nil).status == 200)
    }

    static func tags(_ agent: TestAgent, _ item: Int64) async throws -> [String] {
        try await agent.agent.library.projectIntro(item: item)?.tags ?? []
    }

    @Test("改名：表和项目上的一起换，搜新名字找得到；归档着的、没换上的草稿也换；说明留着；撤销都回来") func renames() async throws {
        let (agent, items) = try await Self.saved([["睡前用", "提示词"], ["睡前用"], ["翻译"]])
        defer { agent.stop() }
        #expect(try await GitHubArchiveTests.archive(agent, [items[1]]).status == 200)
        var draft = GitHubIntroTests.full
        draft.tags = ["睡前用"]
        try await agent.agent.library.keepDraft(draft, item: items[2])
        _ = try await Self.change(agent, .init(.edit, name: "睡前用", note: "躺下以后用的"))

        let done = try await Self.change(agent, .init(.edit, name: "睡前用", to: "睡前照明"))
        #expect(done.value.projects == 2)
        let row = try #require(done.value.tags.usage.first { $0.name == "睡前照明" })
        #expect(row.count == 1 && row.note == "躺下以后用的", "归档着的不算进个数：\(row)")
        #expect(try await Self.count(agent, "睡前用") == nil)
        #expect(try await Self.tags(agent, items[0]) == ["睡前照明", "提示词"])
        #expect(try await Self.tags(agent, items[1]) == ["睡前照明"], "防：归档的放回来，标签还是老名字")
        #expect(try await Writing.project(agent, items[2]).draft?.tags == ["睡前照明"], "防：换上草稿，删掉的老名字又冒出来")
        #expect(try await Writing.found(agent, "睡前照明") == [items[0]])

        try await Self.undo(agent, done.undo)
        #expect(try await Self.tags(agent, items[0]) == ["睡前用", "提示词"])
        #expect(try await Self.count(agent, "睡前用") == 1)
        #expect(try await Self.count(agent, "睡前照明") == nil)
    }

    @Test("合并：用过的项目都换过去，同一个项目上只留一个，能撤回；合成新名字、合成其中一个都行") func merges() async throws {
        let (agent, items) = try await Self.saved([["台灯", "照明", "翻译"], ["照明"], ["翻译"]])
        defer { agent.stop() }
        let one = try await Self.change(agent, .init(.merge, names: ["照明", "台灯"], to: "台灯"))
        #expect(one.value.projects == 2)
        #expect(try await Self.tags(agent, items[0]) == ["台灯", "翻译"])
        #expect(try await Self.tags(agent, items[1]) == ["台灯"])
        #expect(try await Self.count(agent, "照明") == nil)
        try await Self.undo(agent, one.undo)
        #expect(try await Self.tags(agent, items[0]) == ["台灯", "照明", "翻译"])
        #expect(try await Self.tags(agent, items[1]) == ["照明"])
        #expect(try await Self.count(agent, "照明") == 2)

        let new = try await Self.change(agent, .init(.merge, names: ["照明", "台灯"], to: "灯具"))
        #expect(try await Self.tags(agent, items[0]) == ["灯具", "翻译"])
        #expect(try await Self.count(agent, "灯具") == 2)
        // 撤销以前，用户又自己改过一个：照用户后来改的
        var mine = try #require(try await agent.agent.library.projectIntro(item: items[1]))
        mine.tags = ["翻译"]
        #expect(try await agent.agent.library.saveIntro(mine, item: items[1], mine: true))
        try await Self.undo(agent, new.undo)
        #expect(try await Self.tags(agent, items[0]) == ["台灯", "照明", "翻译"])
        #expect(try await Self.tags(agent, items[1]) == ["翻译"])
    }

    @Test("删除：项目上的一起去掉，别的标签不动，能撤回；加一个新的，AI 就能挑它") func removes() async throws {
        let (agent, items) = try await Self.saved([["台灯", "翻译"]])
        defer { agent.stop() }
        let gone = try await Self.change(agent, .init(.delete, name: "台灯"))
        #expect(try await Self.tags(agent, items[0]) == ["翻译"])
        #expect(gone.value.tags.usage.allSatisfy { $0.name != "台灯" })
        try await Self.undo(agent, gone.undo)
        #expect(try await Self.tags(agent, items[0]) == ["台灯", "翻译"])

        let made = try await Self.change(agent, .init(.add, name: " 夜里  看书 ", note: "晚上看书用的"))
        #expect(made.value.tags.usage.contains(.init(name: "夜里 看书", count: 0, note: "晚上看书用的")))
        try await Self.undo(agent, made.undo)
        #expect(try await Self.count(agent, "夜里 看书") == nil)
    }

    @Test("AI 另提的标签和分类：先列着，不出现在项目上；同意了才贴上、才建分类放进去；撤销又列着") func proposes() async throws {
        let model = Model { _, _ in
            .with(["usageTags": Model.list(["提示词"]), "suggestedTags": Model.list(["睡前照明", "提示词"]), "categoryId": .null, "newCategory": .string("家居照明")])
        }
        let agent = try await Writing.start([model])
        defer { agent.stop() }
        let items = [try await Writing.save(agent, 1), try await Writing.save(agent, 2)]
        await Writing.settle(agent)
        let waiting = try await Self.table(agent).proposals
        #expect(waiting.map(\.name) == ["睡前照明", "家居照明"] && waiting.map(\.kind) == [.tag, .category], "已经在表里的「提示词」不提：\(waiting)")
        #expect(Set(waiting[0].projects.map(\.name)) == ["lamp-1", "lamp-2"])
        #expect(try await Self.tags(agent, items[0]) == ["提示词"])
        #expect(try Writing.filed(agent, items[0]).isEmpty)

        // 有一个已经贴满四个：不贴，说清楚
        var full = try #require(try await agent.agent.library.projectIntro(item: items[1]))
        full.tags = ["提示词", "翻译", "搜索", "阅读"]
        #expect(try await agent.agent.library.saveIntro(full, item: items[1], mine: true))
        let tag = try await Self.change(agent, .init(.accept, proposal: waiting[0].id))
        #expect(tag.value.projects == 1 && tag.value.full == 1 && tag.value.tags.proposals.map(\.name) == ["家居照明"])
        #expect(try await Self.tags(agent, items[0]) == ["提示词", "睡前照明"])
        try await Self.undo(agent, tag.undo)
        #expect(try await Self.tags(agent, items[0]) == ["提示词"])
        #expect(try await Self.table(agent).proposals.map(\.name) == ["睡前照明", "家居照明"])
        #expect(try await Self.count(agent, "睡前照明") == nil)

        let category = try await Self.change(agent, .init(.accept, proposal: waiting[1].id))
        #expect(category.value.projects == 2)
        #expect(try Writing.filed(agent, items[0]) == ["家居照明"])
        try await Self.undo(agent, category.undo)
        #expect(try Writing.filed(agent, items[0]).isEmpty)
        #expect(try await agent.agent.library.categories().categories.allSatisfy { $0.name != "家居照明" })
    }

    @Test("建议也能改用已有的标签、分类；忽略了的，AI 再提也不列") func folds() async throws {
        let model = Model { _, _ in .with(["suggestedTags": Model.list(["睡前照明"]), "categoryId": .null, "newCategory": .string("家居照明")]) }
        let agent = try await Writing.start([model])
        defer { agent.stop() }
        let item = try await Writing.save(agent, 1)
        await Writing.settle(agent)
        let waiting = try await Self.table(agent).proposals
        #expect(waiting.count == 2)
        _ = try await Self.change(agent, .init(.fold, to: "电脑效率工具", proposal: waiting[0].id))
        #expect(try await Self.tags(agent, item).contains("电脑效率工具"))
        #expect(try await Self.count(agent, "睡前照明") == nil)
        let home = try await Writing.category(agent, "其他")
        _ = try await Self.change(agent, .init(.fold, proposal: waiting[1].id, category: home))
        #expect(try Writing.filed(agent, item) == ["其他"])

        _ = try await Writing.save(agent, 2)
        await Writing.settle(agent)
        for one in try await Self.table(agent).proposals { _ = try await Self.change(agent, .init(.ignore, proposal: one.id)) }
        _ = try await Writing.save(agent, 3)
        await Writing.settle(agent)
        #expect(try await Self.table(agent).proposals.isEmpty)
    }

    @Test("重名、太长、已经没有了的说清楚；同一个标签不分大小写、不管空格；带 Origin 的不收") func refuses() async throws {
        let (agent, items) = try await Self.saved([["ai助手"]])
        defer { agent.stop() }
        #expect(try await Self.tags(agent, items[0]) == ["AI 助手"], "写法照标签表的")
        let long = String(repeating: "长", count: API.maxName + 1)
        let bad: [(API.Change, Int, String)] = [
            (.init(.add, name: "ＡＩ助手"), 409, "已有标签「AI 助手」"), (.init(.add, name: "  "), 400, "标签名称不能为空"),
            (.init(.add, name: long), 400, "标签最多 20 个字"), (.init(.edit, name: "翻译", to: "搜索"), 409, "已有标签「搜索」"),
            (.init(.delete, name: "没有这个"), 404, "此标签不存在，可能已被删除"), (.init(.merge, names: ["翻译"], to: "翻译"), 400, "请至少选择两个标签"),
            (.init(.merge, names: ["翻译", "搜索"], to: "阅读"), 409, "已有标签「阅读」"), (.init(.accept, proposal: 9), 404, "此建议不存在，可能已处理"),
        ]
        for (change, status, said) in bad {
            let reply = try await Self.send(agent, change)
            #expect(reply.status == status && reply.body["error"].string == said, "\(reply.body)")
        }
        #expect(try await agent.post(API.change, .object(["action": .string("maybe")]), origin: nil).status == 400)
        #expect(try await agent.post(API.change, .object(["action": .string("add"), "name": .string("外面来的")])).status == 403)
        #expect(try await Self.change(agent, .init(.edit, name: "翻译", to: "翻译")).undo == nil, "什么都没变，不记撤销")
    }
}
