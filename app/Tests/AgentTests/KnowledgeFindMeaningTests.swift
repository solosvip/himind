import Foundation
import Shared
import Testing
@testable import Agent

// 在知识库里按意思找（工单 知识库 06）：向量服务用假的（工具/全链路检查/假向量服务.py），谁和谁像照「概念.json」定。
// 查的是接线和两路怎么合；真模型找得准不准是定做法时量过的，不在这里查。
@Suite struct KnowledgeFindMeaningTests {
    typealias F = KnowledgeFindFixtures

    /// 第 0 维咖啡、第 1 维单车、第 2 维浇花
    static let concepts = ["咖啡": 0, "黑色饮料": 0, "单车": 1, "链条": 1, "两个轮子": 1, "绿植": 2, "盆土": 2]
    static var subjects: [F.Subject] { F.subjects.filter { ["手冲咖啡发酸", "自行车链条上油", "绿植叶子发黄"].contains($0.name) } }

    /// 按铃是另起一件活叫醒它的，这里直接叫一声再等，免得跑在铃声前头
    static func filled(_ finder: KnowledgeFinder) async {
        await finder.wake()
        await finder.idle()
    }

    @Test("换个说法一个字对不上也找得到；说法像，它长在的主题跟着排上；拿一段话找归处，回最像的几个主题")
    func meaning() async throws {
        let ready = try await SemanticSearchTests.Ready.start(concepts: Self.concepts)
        defer { ready.stop() }
        let library = ready.agent.agent.library, finder = ready.agent.agent.knowledgeFinder
        let ids = try await F.build(library, Self.subjects)
        await Self.filled(finder)
        #expect(try await library.knowledgeWaiting(1).isEmpty, "知识库长出来的字，后台接着把向量算好了")

        let found = try await KnowledgeFindTests.find(ready.agent, "两个轮子那个", wait: true)
        #expect(found.topics.first?.id == ids[1] && found.wordsOnly == nil, "\(found)")
        #expect(found.claims.first?.topic.id == ids[1], "\(found.claims)")

        #expect(try await finder.similarTopics("一种黑色饮料喝着发苦", for: .placing).first == ids[0])
        #expect(try await finder.similarTopics("盆土", for: .naming).first == ids[2])

        // 改了一句：照新的意思搜得到
        let claim = try #require(try await KnowledgeFindTests.find(ready.agent, "磨细", wait: true).claims.first { $0.text.contains("磨细") })
        _ = try await KnowledgeTreeTests.change(library, .init(op: .edit, id: claim.id, field: "text", text: "出门前先看两个轮子"))
        await Self.filled(finder)
        let moved = try await KnowledgeFindTests.find(ready.agent, "单车", wait: true)
        #expect(moved.claims.prefix(4).contains { $0.id == claim.id }, "改过的那句没照新的字算向量：\(moved.claims)")
    }

    @Test("向量模型还没起来：只按字找的（⌘K 边打边问）不叫它起来；没说等的先回按字的带 thinking，再问一回带 wait 就是两路的")
    func asksAgain() async throws {
        let ready = try await SemanticSearchTests.Ready.start(concepts: Self.concepts, embeddingIdle: .milliseconds(200))
        defer { ready.stop() }
        let ids = try await F.build(ready.agent.agent.library, Self.subjects)
        await Self.filled(ready.agent.agent.knowledgeFinder)
        for _ in Patience() {
            if !(await ready.agent.agent.semantic.loaded) { break }
            try await Task.sleep(for: .milliseconds(50))
        }
        let plain = try await KnowledgeFindTests.find(ready.agent, "链条", words: true)
        #expect(plain.thinking == nil && plain.wordsOnly == true && plain.topics.first?.id == ids[1], "\(plain)")
        #expect(await ready.agent.agent.semantic.loaded == false)
        let early = try await KnowledgeFindTests.find(ready.agent, "链条")
        #expect(early.thinking == true && early.wordsOnly == nil && early.topics.first?.id == ids[1], "\(early)")
        let full = try await KnowledgeFindTests.find(ready.agent, "链条", wait: true)
        #expect(full.thinking == nil && full.wordsOnly == nil && full.topics.first?.id == ids[1], "\(full)")
    }
}
