import Foundation
import Shared
import Testing
@testable import Agent

// 复制路径给 AI（第 1 段第 17 张工单，Shared 的 ContentPaths）：从本地接口喂收件请求，再像外框那样来要 内容.md 在哪。
@Suite struct ContentPathsTests {
    typealias T = FakeTweets

    private func paths(_ agent: TestAgent, _ ids: String) async throws -> [ContentPaths.Entry] {
        try WindowAPI.decoder.decode(ContentPaths.Paths.self, from: try await agent.get("\(ContentPaths.path)?ids=\(ids)").data).paths
    }

    @Test("给的是 内容.md 的完整路径，文件真的在；按问的先后，重复的只给一次，没有的不给；详情里写的是同一个")
    func givesFullPaths() async throws {
        let agent = try await TestAgent.start()
        defer { agent.stop() }
        _ = try await agent.post("/v1/collect", T.collect(root: "100", [T.tweet("100", handle: "alice", text: "第一条收藏")]))
        _ = try await agent.post("/v1/collect", T.collect(root: "200", [T.tweet("200", handle: "bob", text: "第二条收藏")]))

        let found = try await paths(agent, "2,1,2,99")
        // 防：照编号大小排、重复的给两遍、没有的那条给一个不存在的路径
        #expect(found.map(\.id) == [2, 1])
        let root = agent.library.path(percentEncoded: false)
        for entry in found {
            // 防：给的是相对资料库的路径（AI 找不到），或者是文件夹不是 内容.md
            #expect(entry.path.hasPrefix(root) && entry.path.hasSuffix("/" + Library.contentsFile), "\(entry.path)")
            #expect(FileManager.default.fileExists(atPath: entry.path), "\(entry.path)")
        }
        let md = try String(contentsOfFile: try #require(found.last).path, encoding: .utf8)
        #expect(md.contains("第一条收藏"))
        let detail = try WindowAPI.decoder.decode(ItemDetail.Detail.self, from: try await agent.get("\(ItemDetail.path)?id=1").data)
        #expect(detail.file == found.last?.path)
    }

    @Test("内容.md 不在了（被人挪走、删掉）：这一条不给，别的照给") func skipsMissingFiles() async throws {
        let agent = try await TestAgent.start()
        defer { agent.stop() }
        _ = try await agent.post("/v1/collect", T.collect(root: "100", [T.tweet("100", text: "留着的")]))
        _ = try await agent.post("/v1/collect", T.collect(root: "200", [T.tweet("200", text: "文件没了的")]))
        let gone = try #require(try await paths(agent, "2").first)
        try FileManager.default.removeItem(atPath: gone.path)
        // 防：交给 AI 一个打不开的路径
        #expect(try await paths(agent, "1,2").map(\.id) == [1])
    }

    @Test("写错了回 400；带 Origin 的（浏览器插件）不给") func rejectsBadQueries() async throws {
        let agent = try await TestAgent.start()
        defer { agent.stop() }
        _ = try await agent.post("/v1/collect", T.collect(root: "100", [T.tweet("100", text: "一条")]))
        for bad in ["", "?ids=", "?ids=a", "?ids=1,,2", "?ids=0", "?ids=" + (1...(WindowAPI.maxLimit + 1)).map(String.init).joined(separator: ",")] {
            #expect(try await agent.get(ContentPaths.path + bad).status == 400, "\(bad.prefix(20))")
        }
        // 防：插件（或者网页里混进来的脚本借插件）读到资料库在哪、存了哪些
        #expect(try await agent.get(ContentPaths.path + "?ids=1", origin: TestAgent.pluginOrigin).status == 403)
    }
}
