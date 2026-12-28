import Foundation
import Shared
import Testing
@testable import Agent

/// 用户改「提示词」那一页（提示词第 06 张）：题目、分类、标星、废纸篓、分类表，改了都能撤；重新整理时不盖；提示词.md 跟着改，文件夹名字不动。
/// 名单、标星怎么听到变化在 PromptPageTests，重新整理留哪几条在 PromptKeepTests。内容全是编的。
@Suite struct PromptEditTests {
    typealias G = PromptGatherTests
    typealias P = PromptPageTests
    typealias T = FakeTweets
    typealias Model = PromptModel
    typealias Pick = PromptModel.Pick

    static let lamp = PromptKeepTests.lamp

    /// 一条收藏里圈出三条：两条插画、一条写作
    static func three(_ model: Model = threeOf()) async throws -> (agent: TestAgent, item: Int64, made: [PromptAPI.Prompt]) {
        let agent = try await G.start(model)
        let item = try await G.save(agent, [T.tweet("100", text: "\(G.boat)\n\(G.window)\n\(lamp)")])
        try await G.gather(agent, item)
        let made = try await G.list(agent)
        try #require(made.map(\.text) == [G.boat, G.window, lamp])
        return (agent, item, made)
    }

    static func threeOf(_ first: String = "漂着的纸船") -> Model {
        Model(Pick(G.boat, category: "插画", title: first), Pick(G.window, category: "插画", title: "窗台上的纸船"),
              Pick(lamp, kind: "text", category: "写作", title: "写一段雪夜"))
    }

    static func undo(_ agent: TestAgent, _ reply: TestAgent.Reply) async throws -> TestAgent.Reply {
        try await G.post(agent, TrashAPI.undo, #"{"undo": \#(reply.body["undo"].int ?? 0)}"#)
    }

    static func one(_ agent: TestAgent, _ id: Int64) async throws -> PromptAPI.Prompt? { try await G.list(agent).first { $0.id == id } }

    /// 这一类的分类，照窗口里的先后
    static func shelves(_ agent: TestAgent, _ kind: PromptAPI.Kind) async throws -> [PromptAPI.Category] {
        try await P.reply(agent).categories.filter { $0.kind == kind }
    }

    static func shelf(_ agent: TestAgent, _ kind: PromptAPI.Kind, _ name: String) async throws -> Int64 {
        try #require(try await shelves(agent, kind).first { $0.name == name }).id
    }

    // MARK: -

    @Test("改题目：文件跟着改、文件夹不动，重新整理不盖；撤了就回到原来那个，也不再算改过；空的、太长的、写错的说清楚") func titles() async throws {
        let model = Self.threeOf(), (agent, item, made) = try await Self.three(model)
        defer { agent.stop() }
        let id = made[0].id
        func title(_ text: String) async throws -> TestAgent.Reply { try await G.post(agent, PromptAPI.edit, #"{"id": \#(id), "title": "\#(text)"}"#) }
        var edited: TestAgent.Reply?
        let said = try await P.said(agent) { edited = try await title("  雨停以后的\\n 纸船 ") }
        #expect(said.prompts == [id] && said.changed == [])
        let done = try #require(edited)
        #expect(done.status == 200 && P.changed(done) == [id] && done.body["undo"].int != nil, "\(done.body)")
        let now = try #require(try await Self.one(agent, id))
        #expect(now.title == "雨停以后的 纸船" && now.folder == made[0].folder && now.kind == .image && now.category == made[0].category)
        #expect(try G.page(agent, now).contains("题目: \"雨停以后的 纸船\"") && G.page(agent, now).contains("# 雨停以后的 纸船"))
        let same = try await title("雨停以后的 纸船")
        #expect(P.changed(same) == [] && same.body["undo"].int == nil, "没变的不记一步撤销")

        model.now(Pick(G.boat, category: "海报", title: "模型新起的名字"), Pick(G.window), Pick(Self.lamp))
        try await G.gather(agent, item)
        let kept = try #require(try await Self.one(agent, id))
        #expect(kept.title == "雨停以后的 纸船", "防：重新整理一遍，用户起的名字没了")
        #expect(kept.category != made[0].category, "只改过题目的，分类照新的换")

        #expect(try await Self.undo(agent, done).status == 200)
        #expect(try await Self.one(agent, id)?.title == "漂着的纸船")
        #expect(try G.page(agent, now).contains("# 漂着的纸船"))
        try await G.gather(agent, item)
        #expect(try await Self.one(agent, id)?.title == "模型新起的名字", "防：撤回去了还当成改过，以后一直不更新")

        for (body, status, why) in [
            (#"{"id": \#(id), "title": " "}"#, 400, "题目不能为空"),
            (#"{"id": \#(id), "title": "\#(String(repeating: "长", count: 61))"}"#, 400, "题目最多 60 个字"),
            (#"{"id": 99, "title": "纸船"}"#, 404, "找不到这条提示词，可能已被删除"),
            (#"{"id": \#(id)}"#, 400, "title、category 要写一样"),
            (#"{"id": \#(id), "title": "纸船", "category": 1}"#, 400, "title、category 要写一样"),
            (#"{"title": "纸船"}"#, 400, "id 要写编号"),
        ] {
            let reply = try await G.post(agent, PromptAPI.edit, body)
            #expect(reply.status == status && reply.body["error"].string == why, "\(body) \(reply.body)")
        }
        #expect(try await agent.post(PromptAPI.edit, .object(["id": .int(id), "title": .string("纸船")])).status == 403, "带 Origin 的不收")
    }

    @Test("换分类：换到别的类就跟着去那一类，重新整理不搬回来；撤了回到原来那一类、那个分类；那时候原来的分类已经删了，归「其他」") func moves() async throws {
        let model = Self.threeOf(), (agent, item, made) = try await Self.three(model)
        defer { agent.stop() }
        let id = made[0].id, drama = try await Self.shelf(agent, .video, "剧情"), drawn = made[0].category
        let moved = try await G.post(agent, PromptAPI.edit, #"{"id": \#(id), "category": \#(drama)}"#)
        #expect(P.changed(moved) == [id])
        let now = try #require(try await Self.one(agent, id))
        #expect(now.kind == .video && now.category == drama && now.filed == true && made[0].filed == nil)
        #expect(try G.page(agent, now).contains("分类: \"视频 / 剧情\""))
        try await G.gather(agent, item)
        #expect(try await Self.one(agent, id)?.category == drama, "防：重新整理一遍，又搬回图片那一类")

        #expect(try await G.post(agent, PromptAPI.removeCategory, #"{"id": \#(drawn)}"#).status == 200)
        #expect(try await Self.undo(agent, moved).status == 200)
        let back = try #require(try await Self.one(agent, id)), rest = try await Self.shelf(agent, .image, "其他")
        #expect(back.kind == .image && back.category == rest && back.filed == nil, "防：撤回来了，还当是自己放的，不回「最近」")
        #expect(try G.page(agent, back).contains("分类: \"图片 / 其他\""))
        let gone = try await G.post(agent, PromptAPI.edit, #"{"id": \#(id), "category": \#(drawn)}"#)
        #expect(gone.status == 404 && gone.body["error"].string == "此分类不存在，可能已被删除", "\(gone.body)")
    }

    @Test("废纸篓：移进去的还在名单里、写着什么时候；重新整理不拿回来也不丢；在收藏上点整理才拿回来；撤销放回；彻底删除只删废纸篓里的，文件夹一起删")
    func trash() async throws {
        let model = Self.threeOf(), (agent, item, made) = try await Self.three(model)
        defer { agent.stop() }
        let ids = made.map(\.id)
        func trash(_ ids: [Int64], _ on: Bool = true) async throws -> TestAgent.Reply {
            try await G.post(agent, PromptAPI.trash, #"{"ids": \#(ids), "trashed": \#(on)}"#)
        }
        func trashed() async throws -> [Int64] { try await G.list(agent).filter { $0.trashed != nil }.map(\.id).sorted() }
        let said = try await P.said(agent) {
            let binned = try await trash(Array(ids[0...1]))
            #expect(P.changed(binned) == Array(ids[0...1]))
        }
        #expect(said.prompts?.sorted() == Array(ids[0...1]))
        #expect(try await trashed() == Array(ids[0...1]) && !G.files(agent, made[0]).isEmpty)
        #expect(P.changed(try await trash([ids[0]])) == [], "已经在里面的不算变")

        // 第一条照旧圈出来，第二条这回没圈
        model.now(Pick(G.boat, title: "漂着的纸船"), Pick(Self.lamp, kind: "text", category: "写作", title: "写一段雪夜"))
        #expect(try await G.gather(agent, item).made == 1, "在废纸篓里的不算这回整理出来的")
        #expect(try await trashed() == Array(ids[0...1]), "防：删掉的一整理又回来了，或者自己没了")
        #expect(try await G.post(agent, PromptAPI.gather, #"{"id": \#(item), "back": true}"#).status == 200)
        #expect(try await trashed() == [], "收藏上点整理：里面的都拿回来")
        #expect(try await G.settled(agent, item).made == 2)

        let left = try await G.list(agent)
        #expect(left.map(\.id) == [ids[0], ids[2]])
        let again = try await trash([ids[0], ids[2]])
        #expect(try await Self.undo(agent, again).status == 200)
        #expect(try await trashed() == [])
        #expect(try await Self.undo(agent, again).status == 410)

        #expect(try await G.post(agent, PromptAPI.star, #"{"id": \#(ids[0]), "starred": true}"#).status == 200)
        try await G.purge(agent, item)
        let whole = try #require(try await Self.one(agent, ids[0]))
        #expect(whole.item == nil && whole.starred)
        let last = try await trash([ids[0]])
        #expect(try await Self.undo(agent, last).status == 200)
        #expect(try await Self.one(agent, ids[0]) == whole, "防：原收藏早删了的，撤回来少了星、换了分类")
        #expect(try G.page(agent, whole).contains("# 漂着的纸船"))

        _ = try await trash([ids[0]])
        let purged = try await G.post(agent, PromptAPI.purge, #"{"ids": \#(ids)}"#)
        #expect(purged.body["purged"].array?.compactMap(\.int) == [ids[0]], "没移进去的不删")
        #expect(try await G.list(agent).map(\.id) == [ids[2]])
        #expect(G.files(agent, made[0]).isEmpty && !G.files(agent, made[2]).isEmpty)
        _ = try await trash([ids[2]])
        let emptied = try await P.said(agent) { _ = try await G.post(agent, PromptAPI.purge, #"{"all": true}"#) }
        #expect(emptied.prompts == [ids[2]])
        #expect(try await G.list(agent).isEmpty)
        #expect(try await G.post(agent, PromptAPI.purge, #"{"all": true}"#).body["purged"].array?.isEmpty == true)
        for body in ["{}", #"{"all": false}"#, #"{"ids": [1], "all": true}"#, #"{"ids": []}"#, #"{"id": 1}"#] {
            #expect(try await G.post(agent, PromptAPI.purge, body).status == 400, "防：写错了一个字段名，把整个废纸篓清空（\(body)）")
        }
    }

    @Test("新建分类排在「其他」前面，也给模型看；重名、空的、太长的说清楚；改名跟着写进文件；「其他」改不了名、删不掉") func shelves() async throws {
        let model = Self.threeOf(), (agent, item, made) = try await Self.three(model)
        defer { agent.stop() }
        func add(_ name: String) async throws -> TestAgent.Reply { try await G.post(agent, PromptAPI.addCategory, #"{"kind": "image", "name": "\#(name)"}"#) }
        let added = try await add(" 水彩 ")
        let id = try #require(added.body["id"].int)
        #expect(added.body["name"].string == "水彩" && added.body["kind"].string == "image" && added.body["undo"].int != nil)
        let names = try await Self.shelves(agent, .image).map(\.name)
        #expect(names.suffix(3) == ["人像", "水彩", "其他"], "\(names)")
        let marks = try await Self.shelves(agent, .image).suffix(3).map { [$0.own == true, $0.rest == true] }
        #expect(marks == [[false, false], [true, false], [false, true]], "自己建的和自带的分得清")
        #expect(try await add("水彩").body["error"].string == "已有名为「水彩」的分类")
        #expect(try await add("水彩").status == 409)
        #expect(try await add(" ").status == 400)
        #expect(try await add(String(repeating: "长", count: CategoryAPI.maxName + 1)).status == 400)
        #expect(try await G.post(agent, PromptAPI.addCategory, #"{"kind": "sound", "name": "雨声"}"#).status == 400)
        #expect(try await G.post(agent, PromptAPI.addCategory, #"{"kind": "video", "name": "水彩"}"#).status == 200, "两类里可以同名")

        model.now(Pick(G.boat, category: "水彩", title: "漂着的纸船"), Pick(G.window), Pick(Self.lamp))
        try await G.gather(agent, item)
        #expect(model.asked.last?.question.contains("水彩") == true)
        #expect(try await Self.one(agent, made[0].id)?.category == id)

        func rename(_ id: Int64, _ name: String) async throws -> TestAgent.Reply {
            try await G.post(agent, PromptAPI.renameCategory, #"{"id": \#(id), "name": "\#(name)"}"#)
        }
        var renamed: TestAgent.Reply?
        let said = try await P.said(agent) { renamed = try await rename(id, "淡彩") }
        #expect(renamed?.body["name"].string == "淡彩" && said.prompts == [], "分类每回都跟着名单给，提示词自己没变")
        #expect(try G.page(agent, made[0]).contains("分类: \"图片 / 淡彩\""))
        #expect(try await rename(id, "淡彩").status == 200)
        #expect(try await rename(id, "插画").status == 409)
        let rest = try await Self.shelf(agent, .image, "其他")
        #expect(try await rename(rest, "杂项").body["error"].string == "「其他」不能重命名或删除")
        #expect(try await G.post(agent, PromptAPI.removeCategory, #"{"id": \#(rest)}"#).status == 409)
        #expect(try await rename(999, "没有的").status == 404)
    }

    @Test("删掉分类：里面的归「其他」；撤了原样放回，这期间又换到别处的不动；名字已经给了别的分类的放不回去；撤掉新建的，里面的也归「其他」")
    func removes() async throws {
        let (agent, _, made) = try await Self.three()
        defer { agent.stop() }
        let drawn = made[0].category, before = try await Self.shelves(agent, .image), rest = try await Self.shelf(agent, .image, "其他")
        func home(_ index: Int) async throws -> Int64? { try await Self.one(agent, made[index].id)?.category }
        func remove() async throws -> TestAgent.Reply { try await G.post(agent, PromptAPI.removeCategory, #"{"id": \#(drawn)}"#) }
        var removed = try await remove()
        #expect(P.changed(removed) == [made[0].id, made[1].id])
        #expect(try await [home(0), home(1)] == [rest, rest])
        #expect(try await !Self.shelves(agent, .image).contains { $0.id == drawn })
        #expect(try G.page(agent, made[0]).contains("分类: \"图片 / 其他\""))
        let poster = try await Self.shelf(agent, .image, "海报")
        #expect(try await G.post(agent, PromptAPI.edit, #"{"id": \#(made[1].id), "category": \#(poster)}"#).status == 200)
        #expect(try await Self.undo(agent, removed).status == 200)
        #expect(try await Self.shelves(agent, .image) == before, "防：放回来排到了别处、少了")
        #expect(try await [home(0), home(1)] == [drawn, poster])
        #expect(try G.page(agent, made[0]).contains("分类: \"图片 / 插画\""))

        removed = try await remove()
        let added = try await G.post(agent, PromptAPI.addCategory, #"{"kind": "image", "name": "插画"}"#), new = try #require(added.body["id"].int)
        #expect(try await Self.undo(agent, removed).status == 409)
        #expect(try await G.post(agent, PromptAPI.edit, #"{"id": \#(made[0].id), "category": \#(new)}"#).status == 200)
        #expect(try await Self.undo(agent, added).status == 200)
        #expect(try await home(0) == rest)
        #expect(try await Self.undo(agent, removed).status == 200, "名字空出来了，又放得回去")
        #expect(try await Self.shelves(agent, .image) == before)
    }

    @Test("标星能撤；在访达中显示给的是它的 提示词.md，被删掉了就重写一份；没有的 404") func placed() async throws {
        let (agent, _, made) = try await Self.three()
        defer { agent.stop() }
        let id = made[0].id
        let starred = try await G.post(agent, PromptAPI.star, #"{"id": \#(id), "starred": true}"#)
        #expect(try await Self.one(agent, id)?.starred == true)
        #expect(try await Self.undo(agent, starred).status == 200)
        #expect(try await Self.one(agent, id)?.starred == false)

        let folder = agent.library.appending(path: "提示词/\(made[0].folder)")
        try FileManager.default.removeItem(at: folder)
        let place = try await agent.get("\(PromptAPI.place)?id=\(id)")
        let path = try #require(place.body["path"].string)
        #expect(place.status == 200 && path.hasSuffix("提示词/\(made[0].folder)/提示词.md") && FileManager.default.fileExists(atPath: path))
        #expect(try await agent.get("\(PromptAPI.place)?id=99").status == 404)
        #expect(try await agent.get(PromptAPI.place).status == 400)
        #expect(try await G.post(agent, PromptAPI.place, #"{"id": \#(id)}"#).status == 405)
    }

    @Test("两条收藏并成一条：字一样的，留没进废纸篓的那条，就算另一条标过星") func merges() async throws {
        let agent = try await G.start(Model(Pick(G.boat)))
        defer { agent.stop() }
        let one = T.tweet("100", text: G.boat), two = T.tweet("101", text: G.boat, conversation: "100", replyTo: "100")
        let kept = try await G.save(agent, [one]), other = try await G.save(agent, [two])
        try await G.gather(agent, kept)
        try await G.gather(agent, other)
        let first = try #require(try await G.list(agent).first { $0.item == kept }), second = try #require(try await G.list(agent).first { $0.item == other })
        #expect(try await G.post(agent, PromptAPI.star, #"{"id": \#(first.id), "starred": true}"#).status == 200)
        #expect(try await G.post(agent, PromptAPI.trash, #"{"ids": [\#(first.id)], "trashed": true}"#).status == 200)
        try await G.save(agent, [one, two], "refresh")
        let left = try await G.list(agent)
        #expect(left.map(\.id) == [second.id] && left.first?.trashed == nil, "防：看得见的那条没了，只剩废纸篓里的\(left)")
    }
}
