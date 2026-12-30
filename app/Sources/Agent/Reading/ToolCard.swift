import Foundation
import Shared

// 给其他 AI 用的工具，每个写给对方看的那张说明（知识库第 07 张）：叫什么、干什么、要填哪几格、会不会改东西。MCPDoor 列工具时照它写。
struct ToolCard: Sendable {
    let name: String
    let title: String
    let about: String
    let fields: [String: JSONValue]
    var required: [String] = []
    /// 只看不改
    var reads = false

    static func text(_ about: String) -> JSONValue { .object(["type": .string("string"), "description": .string(about)]) }
    static func number(_ about: String) -> JSONValue { .object(["type": .string("integer"), "description": .string(about)]) }
    static func yes(_ about: String) -> JSONValue { .object(["type": .string("boolean"), "description": .string(about)]) }
    static func list(_ about: String, most: Int? = nil) -> JSONValue {
        var fields: [String: JSONValue] = ["type": .string("array"), "items": .object(["type": .string("string")]), "description": .string(about)]
        if let most { fields["maxItems"] = .int(Int64(most)) }
        return .object(fields)
    }

    var described: JSONValue {
        let schema = JSONValue.object(["type": .string("object"), "properties": .object(fields), "required": .array(required.map(JSONValue.string))])
        var hints: [String: JSONValue] = ["title": .string(title), "readOnlyHint": .bool(reads), "openWorldHint": .bool(!reads)]
        // 存的几样只添不删，同一样再存一回也只有一份
        if !reads { (hints["destructiveHint"], hints["idempotentHint"]) = (.bool(false), .bool(true)) }
        return .object(["name": .string(name), "title": .string(title), "description": .string(about), "inputSchema": schema, "annotations": .object(hints)])
    }
}

/// 用了一回工具，回给对方的字；failed 是没办成
struct ToolReply: Sendable {
    var text: String
    var failed = false
}
