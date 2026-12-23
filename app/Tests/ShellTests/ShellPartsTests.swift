import Foundation
import Testing
@testable import Shell

// 外框的几个小零件：启动参数、网页从应用里怎么读、桥上的消息怎么读
@Suite struct ShellPartsTests {
    @Test("启动参数：平时连 17861，检查能换端口、换网页、放到后台、开检查版的口子") func options() throws {
        #expect(try ShellOptions(arguments: []) == ShellOptions(arguments: ["-NSDocumentRevisionsDebugMode", "YES"]))
        let plain = try ShellOptions(arguments: [])
        #expect(plain.agentPort == 17861 && plain.web == nil && !plain.background)
        let check = try ShellOptions(arguments: ["--web", "/tmp/网页", "--agent-port", "18123", "--background"])
        #expect(check.agentPort == 18123 && check.web?.path == "/tmp/网页" && check.background)
        #expect(throws: ShellOptions.BadArgument.self) { try ShellOptions(arguments: ["--agent-port", "0"]) }
        #expect(throws: ShellOptions.BadArgument.self) { try ShellOptions(arguments: ["--agnet-port", "1"]) }
        #expect(plain.checkControl == nil)
        #expect(try ShellOptions(arguments: ["--check-control", "18200"]).checkControl == 18200)
        #expect(throws: ShellOptions.BadArgument.self) { try ShellOptions(arguments: ["--check-control"]) }
    }

    @Test("himind://app/ 只读网页文件夹里的文件，跳不出去") func schemeStaysInRoot() {
        let scheme = AppScheme(root: URL(filePath: "/tmp/网页", directoryHint: .isDirectory))
        #expect(scheme.file(for: URL(string: "himind://app/index.html")!)?.path == "/tmp/网页/index.html")
        #expect(scheme.file(for: URL(string: "himind://app/")!)?.path == "/tmp/网页/index.html")
        #expect(scheme.file(for: URL(string: "himind://app/assets/a%20b.js")!)?.path == "/tmp/网页/assets/a b.js")
        // 防：网页里一个地址就读到资料库、钥匙串这些
        #expect(scheme.file(for: URL(string: "himind://app/../../etc/passwd")!) == nil)
        #expect(scheme.file(for: URL(string: "himind://app/%2E%2E/secret")!) == nil)
        #expect(scheme.file(for: URL(string: "himind://other/index.html")!) == nil)
        #expect(scheme.file(for: URL(string: "file:///tmp/网页/index.html")!) == nil)
        #expect(AppScheme.mimeType(of: URL(filePath: "/a/b.js")) == "text/javascript")
        #expect(AppScheme.mimeType(of: URL(filePath: "/a/b.css")) == "text/css")
        #expect(AppScheme.mimeType(of: URL(filePath: "/a/b.webp")) == "image/webp")
    }

    @Test("桥上的消息：读得懂的照样子读，写错的不理") func messages() {
        #expect(BridgeMessage.parse(["type": "ready"]) == .ready)
        #expect(BridgeMessage.parse(["type": "request", "id": 3, "method": "GET", "path": "/v1/items"])
                == .request(id: 3, method: "GET", path: "/v1/items", body: nil))
        #expect(BridgeMessage.parse(["type": "controls", "rects": [["x": 1, "y": 2, "w": 3, "h": 4.5]]])
                == .controls([CGRect(x: 1, y: 2, width: 3, height: 4.5)]))
        #expect(BridgeMessage.parse(["type": "traffic", "x": 26, "y": 42]) == .traffic(CGPoint(x: 26, y: 42)))
        // 菜单栏的样子少一样、写成字的不理（不把「返回」错点亮）
        #expect(BridgeMessage.parse(["type": "menu", "sidebar": true, "full": false, "canFull": false, "back": true]) == nil)
        #expect(BridgeMessage.parse(["type": "menu", "sidebar": "yes", "full": false, "canFull": false, "back": true, "forward": false]) == nil)
        #expect(BridgeMessage.parse(["type": "request", "id": "3", "method": "GET", "path": "/v1/items"]) == nil)
        #expect(BridgeMessage.parse(["type": "什么"]) == nil)
        #expect(BridgeMessage.parse("ready") == nil)
    }
}
