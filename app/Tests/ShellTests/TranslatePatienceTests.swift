import Foundation
import Shared
import Testing
@testable import Shell

// 翻译要问模型，长文分几回问，外框得等得比平常久（网页这条线第 06 张）。防：长文点了翻译过半分钟窗口报「无法连接后台」。
@Suite struct TranslatePatienceTests {
    @Test("等翻译回话比平常久；别的请求照平常的时限")
    func waitsForTranslation() async throws {
        let agent = FakeAgent()
        agent.setSlow(TranslateAPI.path, .seconds(2))
        agent.setSlow(WindowAPI.items, .seconds(2))
        let configuration = agent.configuration
        configuration.timeoutIntervalForRequest = 1
        let client = AgentClient(port: agent.port, configuration: configuration)
        let reply = try await client.send("POST", TranslateAPI.path, body: Data("{}".utf8))
        #expect(reply.status == 200)
        await #expect(throws: AgentClient.Unreachable.self) { try await client.send("GET", WindowAPI.items) }
    }
}
