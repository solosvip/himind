import Foundation
import Shared
import Testing
@testable import Shell

// 翻译要问模型，长文分几回问，外框得等得比平常久（网页这条线第 06 张）。防：长文点了翻译过半分钟窗口报「无法连接后台」。
@Suite struct TranslatePatienceTests {
    @Test("等翻译回话比平常久；别的请求照平常的时限")
    func waitsForTranslation() async throws {
        let agent = FakeAgent()
        for path in [TranslateAPI.path, PromptAPI.translate] { agent.setSlow(path, .seconds(2)) }
        agent.setSlow(WindowAPI.items, .seconds(2))
        let configuration = agent.configuration
        configuration.timeoutIntervalForRequest = 1
        let client = AgentClient(port: agent.port, configuration: configuration)
        async let item = client.send("POST", TranslateAPI.path, body: Data("{}".utf8)), prompt = client.send("POST", PromptAPI.translate, body: Data("{}".utf8))
        let replies = try await [item, prompt]
        #expect(replies.map(\.status) == [200, 200])
        await #expect(throws: AgentClient.Unreachable.self) { try await client.send("GET", WindowAPI.items) }
    }
}
