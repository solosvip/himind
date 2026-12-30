import Foundation
@testable import Agent

// 问 Antigravity 一句的检查用的假 agy（本机 AI 工具第 06 张）：临时文件夹里的 sh 脚本，走 ACP。
// 记下这一回的参数（一行一个）、环境变量、在哪个文件夹跑；每读到 himind 发来的一行就记进「名字.stdin」，
// 再照 steps 回话（第 n 项是读到第 n 行以后做的），读不到了（himind 关上了）就退出；steps 走完等 himind 关上。
// 回的几行照 2026-12-03 用真的 agy 1.5.23 在沙箱里录下来的样子编（第 06 张「开工前实测」）。
struct FakeAgy {
    let file: URL

    init(in folder: URL, steps: [String]) throws {
        file = folder.appending(path: "agy")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let log = file.path
        let script = """
        #!/bin/sh
        LOG='\(log)'
        for a in "$@"; do printf '%s\\n' "$a"; done > "$LOG.args"
        env > "$LOG.env"
        pwd -P > "$LOG.pwd"
        """ + steps.map { "\nIFS= read -r line || exit 0\nprintf '%s\\n' \"$line\" >> \"$LOG.stdin\"\n\($0)" }.joined() + "\ncat > /dev/null\n"
        try Data(script.utf8).write(to: file)
        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: file.path)
    }

    func read(_ what: String) -> String { (try? String(contentsOf: URL(filePath: file.path + "." + what), encoding: .utf8)) ?? "" }

    var arguments: [String] { read("args").split(separator: "\n", omittingEmptySubsequences: false).dropLast().map(String.init) }

    var environment: [String: String] {
        Dictionary(read("env").split(separator: "\n").compactMap { line in
            line.firstIndex(of: "=").map { (String(line[..<$0]), String(line[line.index(after: $0)...])) }
        }, uniquingKeysWith: { _, last in last })
    }

    /// himind 发来的每一行（JSON）
    var sent: [[String: Any]] {
        read("stdin").split(separator: "\n").compactMap { try? JSONSerialization.jsonObject(with: Data($0.utf8)) as? [String: Any] }
    }

    /// 原样印出这几行
    static func say(_ lines: [String]) -> String { "cat <<'JSON'\n" + lines.joined(separator: "\n") + "\nJSON" }

    /// 握手的回话一行；systemPrompt 是它说不说接得了 himind 的系统提示，embedded 是收不收得了附带的文本
    static func handshake(systemPrompt: Bool = true, embedded: Bool = true) -> String {
        let meta = systemPrompt ? #","_meta":{"antigravity":{"tier":true,"systemPrompt":{"append":true}}}"# : ""
        return #"{"jsonrpc":"2.0","result":{"protocolVersion":1,"agentCapabilities":{"loadSession":true,"#
            + #""promptCapabilities":{"image":true,"audio":false,"embeddedContext":\#(embedded)}\#(meta)},"#
            + #""agentInfo":{"name":"Antigravity ACP Server","version":"1.5.23"},"authMethods":[{"id":"oauth-personal","name":"Google"}]},"id":1}"#
    }

    static func initialized(systemPrompt: Bool = true, embedded: Bool = true) -> String {
        say([handshake(systemPrompt: systemPrompt, embedded: embedded)])
    }

    static let session = "746bf033-9eb2-4418-ace0-4748cfcf0fb6"

    /// 开好了会话，接着推一条它的斜杠命令
    static let opened = say([
        #"{"jsonrpc":"2.0","result":{"sessionId":"\#(session)","modes":{"currentModeId":"default"}},"id":2}"#,
        update(#"{"sessionUpdate":"available_commands_update","availableCommands":[{"name":"goal","description":"Set a goal"}]}"#),
    ])

    static func update(_ body: String) -> String {
        #"{"jsonrpc":"2.0","method":"session/update","params":{"sessionId":"\#(session)","update":\#(body)}}"#
    }

    static func chunk(_ text: String) -> String {
        update(#"{"sessionUpdate":"agent_message_chunk","content":{"type":"text","text":"\#(text)"}}"#)
    }

    static let thought = update(#"{"sessionUpdate":"agent_thought_chunk","content":{"type":"text","text":"Translating the sentence."}}"#)

    static let toolCall = update(#"{"sessionUpdate":"tool_call","toolCallId":"call_1","name":"write_file","#
                                 + #""status":"in_progress","kind":"edit","title":"File"}"#)

    /// 这一轮的回话
    static func done(_ reason: String = "end_turn", id: Int = 3) -> String {
        #"{"jsonrpc":"2.0","result":{"stopReason":"\#(reason)","usage":{"inputTokens":8586,"outputTokens":135,"totalTokens":8721}},"id":\#(id)}"#
    }

    static func error(_ id: Int, _ code: Int, _ message: String) -> String {
        #"{"jsonrpc":"2.0","error":{"code":\#(code),"message":"\#(message)"},"id":\#(id)}"#
    }

    /// 它反过来问 himind 一句（要权限、读文件……），把 himind 回的那一行记进「名字.名字」。
    /// id 原样写进 JSON（"\"p1\"" 是字串，"3" 是数字）；要权限时给的两项照实测的写
    static func request(_ id: String, _ method: String, as name: String) -> String {
        let options = #"[{"optionId":"allow","name":"Allow","kind":"allow_once"},{"optionId":"deny","name":"Deny","kind":"reject_once"}]"#
        return say([#"{"jsonrpc":"2.0","id":\#(id),"method":"\#(method)","params":{"sessionId":"\#(session)","options":\#(options)}}"#])
            + "\nIFS= read -r reply\nprintf '%s\\n' \"$reply\" > \"$LOG.\(name)\""
    }
}
