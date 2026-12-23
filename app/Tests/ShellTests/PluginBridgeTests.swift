import Foundation
import Shared
import Testing
@testable import Shell

// 装浏览器插件的引导要外框做的两样（插件跟着himind走第 01 张）：在访达里选中插件的固定文件夹、让 Chrome 打开扩展程序页。
// 和 WindowMessageSamplesTests 同一份样例，单放一个文件（那个文件快 500 行了）。
extension WindowMessageSamplesTests {
    @Test("在访达里选中插件文件夹：网页那一条外框读得懂；外框先放好插件、再选中它，回的和样例一样（后台没开也行）") func revealPlugin() async throws {
        #expect(BridgeMessage.parse(try sample("webToShell", "revealPlugin")) == .reveal(id: 907, what: .plugin))
        let folder = URL(filePath: "/Users/someone/Library/Application Support/himind/浏览器插件", directoryHint: .isDirectory)
        var revealed: [URL] = [], replies: [[String: Any]] = []
        let bridge = Bridge(client: AgentClient(port: 1, configuration: .ephemeral), reveal: { revealed.append($0) }, plugin: { folder }) { replies.append($0) }
        bridge.receive(.reveal(id: 907, what: .plugin))
        for _ in Patience() { guard replies.isEmpty else { break }; try await Task.sleep(for: .milliseconds(10)) }
        #expect(revealed == [folder])
        #expect(try json(try #require(replies.first)) == json(sample("shellToWeb", "pluginFolder")))
    }

    @Test("插件文件夹没准备好（这个 himind 里没带插件）：不弹访达，回 500 和原因") func pluginMissing() async throws {
        var revealed: [URL] = [], replies: [[String: Any]] = []
        let bridge = Bridge(client: AgentClient(port: 1, configuration: .ephemeral), reveal: { revealed.append($0) },
                            plugin: { throw PluginHome.Missing(description: "这个 himind 里没带浏览器插件") }) { replies.append($0) }
        bridge.receive(.reveal(id: 3, what: .plugin))
        for _ in Patience() { guard replies.isEmpty else { break }; try await Task.sleep(for: .milliseconds(10)) }
        #expect(revealed.isEmpty)
        let reply = try #require(replies.first)
        #expect(reply["status"] as? Int == 500)
        #expect(((reply["body"] as? [String: Any])?["error"] as? String)?.contains("这个 himind 里没带浏览器插件") == true)
    }

    @Test("让 Chrome 打开扩展程序页：样例那一条外框读得懂、交给 Chrome；别的 chrome:// 页、拼错的一律不开") func openExtensions() async throws {
        let page = try #require(URL(string: "chrome://extensions"))
        #expect(BridgeMessage.parse(try sample("webToShell", "openExtensions")) == .chrome(id: 908, url: page))
        #expect(BridgeMessage.parse(["type": "chrome", "id": 1, "url": "chrome://settings"]) == .refused(id: 1, reason: "只能用 Chrome 打开网上的链接"))
        #expect(BridgeMessage.parse(["type": "chrome", "id": 2, "url": "chrome://extensions/?id=abc"]) == .refused(id: 2, reason: "只能用 Chrome 打开网上的链接"))
        var opened: [URL] = [], replies: [[String: Any]] = []
        let bridge = Bridge(client: AgentClient(port: 1, configuration: .ephemeral), chrome: { opened.append($0); return nil }) { replies.append($0) }
        bridge.receive(.chrome(id: 908, url: page))
        for _ in Patience() { guard replies.isEmpty else { break }; try await Task.sleep(for: .milliseconds(10)) }
        #expect(opened == [page])
        #expect(replies.first?["status"] as? Int == 200)
    }
}
