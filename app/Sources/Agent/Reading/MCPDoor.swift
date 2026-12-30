import Foundation

// 给其他 AI 看收藏和知识库的那扇门（知识库第 07 张）：照 MCP 的写法收发，挂在共享端口（17862）的 /mcp 上，
// Claude Code、Codex 填一个网址和一把密钥就能接上，himind 窗口关着也在（docs/adr/0013）。
// 一问一答都是一份 JSON（JSON-RPC）：不推东西、不记会话，GET 回 405（照规矩，不开推送的就这么回）。
// 认钥匙、看开没开在 SharingServer；这里只管协议，有哪几个工具、各回什么在 ReaderTools。
struct MCPDoor: Sendable {
    static let path = "/mcp"
    /// 认得的几版协议，新的在前。对方要的不在里面时回最新的这一版，由它决定接不接
    static let versions = ["2025-11-25", "2025-06-18", "2025-03-26"]

    let tools: ReaderTools
    /// 往里存的几个；用户没允许存时不列出来
    let saver: SaverTools

    /// 回话，和这一回算不算用了一次（连上、问有哪些工具不算）
    func answer(_ request: Request) async -> (response: Response, used: Bool) {
        guard request.method == "POST" else {
            var refused = OpenAIReply.error("这个地址只收 POST", status: 405)
            refused.headers.append(("Allow", "POST"))
            return (refused, false)
        }
        guard let asked = try? JSONValue.parse(request.body), let method = asked["method"].string else {
            return (Self.failed(.null, code: -32600, "正文要写一份 JSON-RPC 的请求"), false)
        }
        // 没有编号的是通知（「我连好了」「刚才那件不要了」），收下就行
        let id = asked["id"]
        guard id != .null else { return (Response(status: 202), false) }
        switch method {
        case "initialize": return (Self.done(id, await hello(asked["params"]["protocolVersion"].string)), false)
        case "ping": return (Self.done(id, .object([:])), false)
        case "tools/list": return (Self.done(id, .object(["tools": .array(await cards().map(\.described))])), false)
        case "tools/call":
            let name = asked["params"]["name"].string ?? "", arguments = asked["params"]["arguments"], said: ToolReply
            if let tool = ReaderTools.Tool(rawValue: name) { said = await tools.run(tool, arguments) } else if let tool = SaverTools.Tool(rawValue: name) {
                said = await saver.run(tool, arguments)
            } else {
                return (Self.failed(id, code: -32602, "没有这个工具"), false)
            }
            let content = JSONValue.object(["type": .string("text"), "text": .string(said.text)])
            return (Self.done(id, .object(["content": .array([content]), "isError": .bool(said.failed)])), true)
        default: return (Self.failed(id, code: -32601, "himind 没有 \(method)"), false)
        }
    }

    private func cards() async -> [ToolCard] {
        ReaderTools.Tool.allCases.map(\.card) + (await saver.allowed ? SaverTools.Tool.allCases.map(\.card) : [])
    }

    private func hello(_ wanted: String?) async -> JSONValue {
        let version = wanted.flatMap { Self.versions.contains($0) ? $0 : nil } ?? Self.versions[0]
        return .object([
            "protocolVersion": .string(version),
            "capabilities": .object(["tools": .object([:])]),
            "serverInfo": .object(["name": .string("himind"), "version": .string(Self.appVersion)]),
            "instructions": .string(await opening()),
        ])
    }

    /// 接上时交给它的说明：怎么用、能存时怎么存、库里有什么
    private func opening() async -> String {
        let guide = ReaderTools.guide + (await saver.allowed ? "\n" + SaverTools.guide : "")
        do {
            let pages = try await tools.library.withKnowledge { try $0.roster() }
            return ReaderRoster.text(pages, room: ReaderRoster.most - guide.utf16.count - 2).map { guide + "\n\n" + $0 } ?? guide
        } catch {
            AgentLog.write("开场名单没排成，只给说明：\(error)")
            return guide
        }
    }

    private static var appVersion: String { Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "0" }

    private static func done(_ id: JSONValue, _ result: JSONValue) -> Response {
        .json(.object(["jsonrpc": .string("2.0"), "id": id, "result": result]))
    }

    private static func failed(_ id: JSONValue, code: Int64, _ message: String) -> Response {
        .json(.object(["jsonrpc": .string("2.0"), "id": id, "error": .object(["code": .int(code), "message": .string(message)])]))
    }
}
