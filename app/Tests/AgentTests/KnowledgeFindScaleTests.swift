import Foundation
import Testing
@testable import Agent

// 三万条时按字找不让人等（工单 知识库 06，和 KnowledgeScaleTests 同一个假库：三万份条目、八百个主题、四千八百句说法）。
// 索引整个做一遍只在头一回，量的是做好以后打字出结果、改一句以后再搜。按意思那一路比向量是现成的那套（SemanticMatrix）。
@Suite(.serialized) struct KnowledgeFindScaleTests {
    @Test("三万条时：打一个字、打一句话到出结果，改一句以后再搜，都不让人等") func limits() async throws {
        let library = try KnowledgeLibraryTests.library()
        _ = try await library.knowledgeDirections()
        try await library.withKnowledge { try KnowledgeScaleTests.seed($0.database) }
        let begun = ContinuousClock.now
        while try await library.knowledgeFindStep() {}
        print("KNOWLEDGE_SCALE 找：索引整个做一遍 \(Double((ContinuousClock.now - begun) / .milliseconds(1))) ms")
        let ruler = try MachineRuler()

        /// 连量五回取中间那回；work 拿到第几回
        func within(_ limit: Double, _ name: String, _ work: (Int) async throws -> Void) async throws {
            var took: [Double] = []
            for round in 1...5 {
                let start = ContinuousClock.now
                try await work(round)
                took.append(Double((ContinuousClock.now - start) / .milliseconds(1)))
            }
            let median = took.sorted()[2]
            print("KNOWLEDGE_SCALE \(name) \(median) ms")
            if case .slow(let allowed) = MachineRuler.judge(median, limit: limit, ruler: try ruler.measure()) {
                Issue.record("\(name) 要 \(median) ms，照这台机器的快慢折算后上限 \(allowed) ms")
            }
        }
        /// 和接口里只能按字时同样的几步（单个汉字也算上，是慢的那一种）
        func find(_ q: String) async throws -> Int {
            var ids: [[String]] = []
            try await library.knowledgeFindStep()
            for kind in KnowledgeIndex.Kind.allCases {
                let found = try await library.knowledgeMatches(q, kind: kind, limit: KnowledgeFinder.candidates, singles: true)
                let things = try await library.knowledgeThings(found.numbers)
                ids.append(found.numbers.prefix(KnowledgeFinder.limit(kind)).compactMap { things[$0]?.key.id })
            }
            return try await library.knowledgeHits(topics: ids[0], claims: ids[1], entries: ids[2]).entries.count
        }

        #expect(try await find("一") > 0)
        try await within(300, "找：打一个字") { _ in _ = try await find("一") }
        try await within(300, "找：打一句话") { _ in _ = try await find("他说的一句摘要是什么") }
        try await within(300, "找：打主题的名字") { _ in _ = try await find("主题42") }
        // 新存进来一篇长文，拿全文找旧页，连装成给 AI 看的（工单 知识库 34；按意思那一路用存的时候算好的向量，不在这里量）
        let long = (0..<300).map { "第 \($0) 段讲主题\($0) 的一件编的事，他说的一句摘要是什么。" }.joined(separator: "\n")
        try await within(1000, "找：拿一篇长文找旧页") { _ in
            let pages = try await library.knowledgeTelling(long, kind: .topic, limit: 60)
            let claims = try await library.knowledgeTelling(long, kind: .claim, limit: 180)
            let named = try await library.knowledgeNamed(title: "主题42", long)
            _ = try await library.knowledgeHomes(claims)
            let past = try await library.knowledgePast(pages: KnowledgeFinder.fused([(named, 1), (pages, 1)]), best: claims)
            #expect(!past.isEmpty)
        }
        try await within(500, "找：改一句以后再搜") { round in
            _ = try await KnowledgeTreeTests.change(library, .init(op: .edit, id: KnowledgeScaleTests.topic, field: "name", text: "改名\(round)"))
            _ = try await find("改名\(round)")
        }
    }
}
