import Foundation
import Shared
import Testing
@testable import Agent

// 在知识库里找（工单 知识库 06）：只按字那一路（没开语义搜索），和索引跟着知识库走。内容全是编的。
@Suite struct KnowledgeFindTests {
    typealias F = KnowledgeFindFixtures

    static func find(_ agent: TestAgent, _ q: String, wait: Bool = false, words: Bool = false) async throws -> Knowledge.Found {
        let encoded = q.addingPercentEncoding(withAllowedCharacters: .alphanumerics)!
        let reply = try await agent.get("\(KnowledgeAPI.find)?q=\(encoded)\(wait ? "&wait=1" : "")\(words ? "&words=1" : "")")
        guard reply.status == 200 else { throw RawHTTP.Failure(description: "找回了 \(reply.status)：\(reply.body)") }
        return try WindowAPI.decoder.decode(Knowledge.Found.self, from: reply.data)
    }

    @Test("切词：中文两个字一段、单个汉字另一路、英文数字整个词，全角大小写不分；虚字不单独当线索；只打一个字也有得找；标点不算")
    func words() {
        #expect(FindWords.query("ＧＰＴ-5 怎么用", singles: true) == "pairs : (\"gpt\"* OR \"5\" OR \"怎么\" OR \"么用\")", "怎、么、用都是虚字")
        #expect(FindWords.query("放盐", singles: true) == "pairs : (\"放盐\") OR chars : (\"放\" OR \"盐\")")
        #expect(FindWords.query("放盐", singles: false) == "pairs : (\"放盐\")", "按意思那一路出得来时不用单字")
        #expect(FindWords.query("的", singles: false) == "pairs : (\"的\") OR chars : (\"的\")", "只打一个虚字也照找")
        #expect(FindWords.query("，。 ！", singles: true) == nil)
        let stored = FindWords.indexed("手冲, V60")
        #expect(stored.pairs == "手冲 v60")
        #expect(stored.chars == "手 冲", "单个汉字另存一份")
    }

    @Test("两路的名次合起来：意思那一路占两份；名称里整句有的排最前")
    func merges() {
        let plain = KnowledgeFinder.merged(.init(ids: ["a", "b", "c"]), ["c", "d"], limit: 3)
        #expect(plain == ["c", "d", "a"], "两路都有的最前，只按意思排第二的压过只按字排第一的：\(plain)")
        let named = KnowledgeFinder.merged(.init(named: ["b"], ids: ["a", "b", "c"]), ["c", "d"], limit: 3)
        #expect(named == ["b", "c", "d"], "\(named)")
    }

    @Test("编的一百句问话，只按字，前五个主题里有对的不少于九成")
    func accuracy() async throws {
        let agent = try await TestAgent.start()
        defer { agent.stop() }
        let ids = try await F.build(agent.agent.library, F.subjects)
        var hit = 0, total = 0, missed: [String] = []
        for (subject, id) in zip(F.subjects, ids) {
            for ask in subject.asks {
                total += 1
                let found = try await Self.find(agent, ask)
                #expect(found.wordsOnly == true && found.thinking == nil, "没开语义搜索：说明这回只按字")
                if found.topics.prefix(5).contains(where: { $0.id == id }) { hit += 1 } else { missed.append(ask) }
            }
        }
        #expect(total == 100)
        #expect(hit >= 90, "只按字前五里找到 \(hit)/100，漏了：\(missed)")
    }

    @Test("改了一句说法，照新的字搜得到、旧的字搜不到它；并掉的主题并进哪个就出哪个；移掉的主题和它的说法不再出来")
    func follows() async throws {
        let agent = try await TestAgent.start()
        defer { agent.stop() }
        let library = agent.agent.library
        let ids = try await F.build(library, Array(F.subjects.prefix(3)))
        var found = try await Self.find(agent, "磨细")
        let claim = try #require(found.claims.first { $0.text.contains("磨细") }, "\(found.claims)")
        #expect(claim.topic.id == ids[0] && found.topics.first?.id == ids[0])
        #expect(found.entries.first?.topics.contains { $0.id == ids[0] } == true, "条目带着它长进的主题")

        _ = try await KnowledgeTreeTests.change(library, .init(op: .edit, id: claim.id, field: "text", text: "发酸换一张滤纸试试"))
        found = try await Self.find(agent, "滤纸")
        #expect(found.claims.first?.id == claim.id && found.topics.first?.id == ids[0], "\(found.claims)")
        #expect(try await Self.find(agent, "磨细").claims.allSatisfy { $0.id != claim.id }, "旧的字还搜得到这句")

        _ = try await KnowledgeTreeTests.change(library, .init(op: .merge, ids: [ids[1]], into: ids[0]))
        found = try await Self.find(agent, "出锅前才放盐")
        #expect(found.claims.first?.topic.id == ids[0] && !found.topics.contains { $0.id == ids[1] }, "\(found)")

        _ = try await KnowledgeTreeTests.change(library, .init(op: .remove, id: ids[2]))
        found = try await Self.find(agent, "酵母用温水化开")
        #expect(!found.topics.contains { $0.id == ids[2] } && !found.claims.contains { $0.topic.id == ids[2] }, "\(found)")
    }

    @Test("索引那个库丢了、下回开后台整个重做，找到的一样")
    func rebuilds() async throws {
        let agent = try await TestAgent.start()
        let ids = try await F.build(agent.agent.library, Array(F.subjects.prefix(4)))
        let before = try await Self.find(agent, "叶子菜怎么存")
        #expect(before.topics.first?.id == ids[3], "\(before.topics)")
        agent.stop(keepLibrary: true)
        try FileManager.default.removeItem(at: agent.library.appending(path: "数据库/\(KnowledgeIndex.folderName)"))
        let again = try await TestAgent.start(library: agent.library)
        defer { again.stop() }
        let after = try await Self.find(again, "叶子菜怎么存")
        #expect(after.topics.first?.id == ids[3])
        // 删过行的全文表打分有细微出入，先后不比
        #expect(Set(after.topics.map(\.id)) == Set(before.topics.map(\.id)) && Set(after.claims.map(\.id)) == Set(before.claims.map(\.id))
                && Set(after.entries.map(\.id)) == Set(before.entries.map(\.id)))
    }

    @Test("停后台时建索引不等它建完：每批之间看一眼取消")
    func stopsBetweenBatches() async {
        actor Steps {
            var done = 0
            func one() -> Bool {
                done += 1
                return done < 100
            }
        }
        let steps = Steps()
        let task = Task {
            try await KnowledgeFinder.follow {
                withUnsafeCurrentTask { $0?.cancel() }
                return await steps.one()
            }
        }
        await #expect(throws: CancellationError.self) { try await task.value }
        #expect(await steps.done == 1)
    }
}
