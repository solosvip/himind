import Foundation
import Shared
import Testing
@testable import Shell

// 在访达里显示一条提示词（提示词第 06 张）：和 BridgeTests 同一组，单放一个文件。
extension BridgeTests {
    @Test("在访达中显示一条提示词：网页只给编号，提示词.md 在哪外框问后台；没有这一条、后台没开都回原因，不打开访达") func revealsPrompt() async throws {
        for bad: Any in [0, -1, "3", "/Users"] {
            #expect(BridgeMessage.parse(["type": "reveal", "id": 3, "what": "prompt", "item": bad]) == nil, "防：网页叫外框开编出来的东西")
        }
        #expect(BridgeMessage.parse(["type": "reveal", "id": 3, "what": "prompt", "path": "/Users"]) == nil, "防：网页直接给路径叫外框开")
        let agent = FakeAgent()
        var shown: [URL] = []
        let bridge = Bridge(client: AgentClient(port: agent.port, configuration: agent.configuration), reveal: { shown.append($0) }) { _ in }
        agent.setPromptPlace(3, "/资料库/提示词/2026-11-10 漂在木桌上的纸船/提示词.md")
        let ok = await bridge.show(id: 4, .prompt(3))
        #expect(ok["id"] as? Int == 4 && ok["status"] as? Int == 200)
        #expect(shown.map(\.path) == ["/资料库/提示词/2026-11-10 漂在木桌上的纸船/提示词.md"])
        #expect(await bridge.show(id: 5, .prompt(9))["status"] as? Int == 404)
        agent.setDown(true)
        #expect(await bridge.show(id: 6, .prompt(3))["status"] as? Int == 0)
        #expect(shown.count == 1)
    }
}
