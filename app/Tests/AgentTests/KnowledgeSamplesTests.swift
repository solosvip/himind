import Foundation
import Testing
@testable import Agent
@testable import Shared

/// 知识库的样例（app/Tests/Samples/knowledge，窗口、后台的几块照同一份写）：每一份后台都读得进，写回去和样例一字不差。
/// 样例多一栏、少一栏、写错一个词，这里就红：防几块各写各的，合起来才发现对不上。
@Suite("知识库的消息和样例一致") struct KnowledgeSamplesTests {
    private static let folder = URL(filePath: #filePath).deletingLastPathComponent().deletingLastPathComponent().appending(path: "Samples/knowledge")

    private func sample(_ name: String) throws -> [String: Any] {
        let value = try JSONSerialization.jsonObject(with: Data(contentsOf: Self.folder.appending(path: name + ".json")))
        var fields = try #require(value as? [String: Any], "\(name) 不是一个对象")
        fields["_说明"] = nil
        return fields
    }

    private func text(_ value: Any) throws -> String {
        String(decoding: try JSONSerialization.data(withJSONObject: value, options: [.sortedKeys]), as: UTF8.self)
    }

    /// 读进来再写回去，和样例比
    private func same<Message: Codable>(_ type: Message.Type, _ value: Any, _ name: String) throws {
        let message = try WindowAPI.decoder.decode(type, from: JSONSerialization.data(withJSONObject: value))
        let written = try JSONSerialization.jsonObject(with: WindowAPI.encoder.encode(message))
        #expect(try text(written) == text(value), "\(name) 写回去和样例不一样")
    }

    @Test("读的十一份：读得进、写回去一样") func reads() throws {
        try same(Knowledge.Directions.self, sample("directions"), "directions")
        try same(Knowledge.Tree.self, sample("tree"), "tree")
        try same(Knowledge.Branch.self, sample("branch"), "branch")
        try same(Knowledge.Topics.self, sample("topics"), "topics")
        try same(Knowledge.Topic.self, sample("topic"), "topic")
        try same(Knowledge.ItemEntries.self, sample("item"), "item")
        try same(Knowledge.Original.self, sample("original"), "original")
        try same(Knowledge.Waiting.self, sample("waiting"), "waiting")
        try same(Knowledge.Recent.self, sample("recent"), "recent")
        for (id, one) in try #require(sample("entries")["by_direction"] as? [String: Any]) { try same(Knowledge.Entries.self, one, "entries \(id)") }
        for (id, one) in try #require(sample("entry")["by_id"] as? [String: Any]) { try same(Knowledge.Entry.self, one, "entry \(id)") }
    }

    @Test("用户改的每一样、拆好了、沉淀好了：问的答的都读得进、写回去一样，动作一样不漏") func writes() throws {
        try cases("changes", Knowledge.Change.self, Knowledge.Changed.self)
        try cases("split", Knowledge.Split.self, Knowledge.SplitReply.self)
        try cases("settle", Knowledge.Settle.self, Knowledge.SettleReply.self)
        let asked = try #require(sample("changes")["cases"] as? [[String: Any]]).compactMap { ($0["request"] as? [String: Any])?["op"] as? String }
        #expect(Set(asked) == Set(Knowledge.Change.Action.allCases.map(\.rawValue)))
        let steps = try #require(sample("settle")["cases"] as? [[String: Any]]).compactMap { ($0["request"] as? [String: Any])?["ops"] as? [[String: Any]] }
        #expect(Set(steps.joined().compactMap { $0["op"] as? String }) == Set(Knowledge.Settle.Step.Action.allCases.map(\.rawValue)))
    }

    @Test("「拆」那几样：读得进、写回去一样") func extracts() throws {
        let sample = try sample("extract")
        func each<Message: Codable>(_ type: Message.Type, _ name: String) throws {
            for (at, one) in try #require(sample[name] as? [Any]).enumerated() { try same(type, one, "extract \(name) \(at)") }
        }
        try each(Knowledge.ExtractPlan.self, "plan")
        try each(Knowledge.ExtractTry.self, "tried")
        try same(Knowledge.ExtractStarted.self, #require(sample["started"]), "extract started")
        try same(Knowledge.ExtractJobs.self, #require(sample["jobs"]), "extract jobs")
    }

    @Test("自己读收藏那几样：读得进、写回去一样，动作一样不漏") func study() throws {
        let sample = try sample("study")
        func each<Message: Codable>(_ type: Message.Type, _ name: String) throws {
            for (at, one) in try #require(sample[name] as? [Any]).enumerated() { try same(type, one, "study \(name) \(at)") }
        }
        try each(Knowledge.StudyState.self, "states")
        try each(Knowledge.StudyOlder.self, "older")
        try each(Knowledge.StudyAct.self, "acts")
        let asked = try #require(sample["acts"] as? [[String: Any]]).compactMap { $0["action"] as? String }
        #expect(Set(asked) == Set(Knowledge.StudyAct.Action.allCases.map(\.rawValue)))
    }

    @Test("「找」回的几种：读得进、写回去一样") func finds() throws {
        let sample = try sample("find")
        for name in ["found", "early", "near", "words_only"] { try same(Knowledge.Found.self, #require(sample[name]), "find \(name)") }
    }

    private func cases<Request: Codable, Reply: Codable>(_ name: String, _ request: Request.Type, _ reply: Reply.Type) throws {
        for one in try #require(sample(name)["cases"] as? [[String: Any]]) {
            let title = "\(name) \(one["name"] ?? "")"
            try same(request, #require(one["request"]), title + "（问）")
            try same(reply, #require(one["reply"]), title + "（答）")
        }
    }
}
