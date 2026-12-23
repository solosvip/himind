import Foundation
import Shared
import Testing
@testable import Agent

// 后台照抄的插件约定（PluginProtocol）要和唯一来源 浏览器插件/通用/协议.js 一字不差。
// 防：改了 协议.js（比如换了路径、状态名、上限）忘了改后台，插件存不进去或者显示不对。
@Suite struct PluginProtocolTests {
    let protocolJS: String = {
        let file = URL(filePath: #filePath).deletingLastPathComponent()
            .appending(path: "../../../浏览器插件/通用/协议.js").standardized
        return (try? String(contentsOf: file, encoding: .utf8)) ?? ""
    }()

    func value(_ pattern: String) -> String? {
        guard let match = protocolJS.firstMatch(of: try! Regex(pattern)), match.count > 1 else { return nil }
        return match[1].substring.map(String.init)
    }

    @Test("端口、版本、上限") func numbers() {
        #expect(!protocolJS.isEmpty, "读不到 浏览器插件/通用/协议.js")
        #expect(value(#"const DEFAULT_PORT = (\d+);"#) == String(LocalEndpoint.defaultPort))
        #expect(value(#"const VERSION = (\d+);"#) == String(PluginProtocol.version))
        let limit = value(#"const MAX_BODY_BYTES = ([\d *]+);"#)?
            .split(separator: "*").compactMap { Int($0.trimmingCharacters(in: .whitespaces)) }.reduce(1, *)
        #expect(limit == PluginProtocol.maxBodyBytes)
        let pageLimit = value(#"const MAX_PAGE_BYTES = ([\d *]+);"#)?
            .split(separator: "*").compactMap { Int($0.trimmingCharacters(in: .whitespaces)) }.reduce(1, *)
        #expect(pageLimit == PluginProtocol.maxPageBytes)
        #expect(value(#"const MAX_LIVE_FILES = (\d+);"#) == String(LivePack.mostFiles))
    }

    @Test("路径和状态") func pathsAndStatuses() {
        #expect(value(#"collect: "([^"]+)""#) == PluginProtocol.Path.collect)
        #expect(value(#"collected: "([^"]+)""#) == PluginProtocol.Path.collected)
        #expect(value(#"autoSave: "([^"]+)""#) == PluginProtocol.Path.autoSave)
        #expect(value(#"uncollect: "([^"]+)""#) == PluginProtocol.Path.uncollect)
        #expect(value(#"hello: "([^"]+)""#) == PluginProtocol.Path.hello)
        #expect(value(#"page: "([^"]+)""#) == PluginProtocol.Path.page)
        #expect(value(#"live: "([^"]+)""#) == PluginProtocol.Path.live)
        #expect(value(#"webDot: "([^"]+)""#) == PluginProtocol.Path.webDot)
        #expect(value(#"tooBig: "([^"]+)""#) == PagePack.Problem.tooBig.rawValue)
        #expect(value(#"notPacked: "([^"]+)""#) == PagePack.Problem.notPacked.rawValue)
        #expect(value(#"accepted: "([^"]+)""#) == PluginProtocol.Status.accepted.rawValue)
        #expect(value(#"alreadyCollected: "([^"]+)""#) == PluginProtocol.Status.alreadyCollected.rawValue)
        #expect(value(#"updated: "([^"]+)""#) == PluginProtocol.Status.updated.rawValue)
        #expect(value(#"rejected: "([^"]+)""#) == PluginProtocol.Status.rejected.rawValue)
        // 收藏的种类：推文、文章
        let kinds = PluginProtocol.Kind.allCases.map { "\"\($0.rawValue)\"" }.joined(separator: ", ")
        #expect(protocolJS.contains("const KINDS = Object.freeze([\(kinds)]);"))
        // 动作只有保存和重新抓取两种
        #expect(protocolJS.contains(#"["\#(PluginProtocol.Action.save.rawValue)", "\#(PluginProtocol.Action.refresh.rawValue)"].includes(action)"#))
    }
}
