import Foundation
@testable import Agent

// 问 Claude Code 一句的检查用的假 claude（本机 AI 工具第 04 张）：临时文件夹里的 sh 脚本，
// 记下这一回的参数（一行一个）、环境变量、在哪个文件夹跑、那个文件夹的权限、标准输入、系统提示文件的内容，
// 每回开头、结尾在「名字.turns」里各记一行（看是不是一个跑完才跑下一个），中间照 reply 回话。
// 回的几行照 2026-12-03 用真的 2.1.336 录下来的样子编（stream-json，一行一个 JSON）。
struct FakeClaude {
    let file: URL

    init(in folder: URL, reply: String) throws {
        let log = folder.appending(path: "claude").path
        try self.init(in: folder, script: "cat > '\(log).stdin'\necho start >> '\(log).turns'\n" + reply)
    }

    /// 开着说的（助手第 02 张）：读到第 n 句回 turns 里的第 n 组，读不到了就退出。每起一回在「名字.turns」里记一行 start
    init(in folder: URL, talking turns: [[String]]) throws {
        try self.init(in: folder, script: Self.talking(turns, log: folder.appending(path: "claude").path))
    }

    static func talking(_ turns: [[String]], log: String) -> String {
        "echo start >> '\(log).turns'\n" + turns.map { lines in
            "IFS= read -r line || exit 0\nprintf '%s\\n' \"$line\" >> '\(log).stdin'\ncat <<'JSON'\n\(lines.joined(separator: "\n"))\nJSON\n"
        }.joined() + "cat > /dev/null"
    }

    init(in folder: URL, script rest: String) throws {
        file = folder.appending(path: "claude")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let log = file.path
        let script = """
        #!/bin/sh
        for a in "$@"; do printf '%s\\n' "$a"; done > '\(log).args'
        env > '\(log).env'
        pwd -P > '\(log).pwd'
        { stat -c %a . 2>/dev/null || stat -f %Lp .; } > '\(log).mode'
        prev=; for a in "$@"; do [ "$prev" = --append-system-prompt-file ] && cat "$a" > '\(log).system'; prev=$a; done
        \(rest)
        """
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

    /// 回这几行（原样印出来）、记一行 end，再照 exit 退出
    static func lines(_ lines: [String], exit: Int = 0) -> String {
        "cat <<'JSON'\n" + lines.joined(separator: "\n") + "\nJSON\necho end >> \"$0.turns\"\nexit \(exit)"
    }

    static let initLine = #"{"type":"system","subtype":"init","tools":[],"mcp_servers":[],"slash_commands":[],"#
        + #""model":"claude-sonnet-5-5","apiKeySource":"none"}"#

    static func delta(_ text: String) -> String {
        #"{"type":"stream_event","event":{"type":"content_block_delta","index":0,"delta":{"type":"text_delta","text":"\#(text)"}}}"#
    }

    /// 回答：一字一字出，最后 result
    static func answer(_ text: String) -> String {
        lines(answerLines(text))
    }

    /// 回答那几行本身（不经假程序，直接喂给听的那一边）
    static func answerLines(_ text: String) -> [String] {
        [initLine] + text.map { delta(String($0)) } + [
            #"{"type":"assistant","message":{"role":"assistant","content":[{"type":"text","text":"\#(text)"}]}}"#,
            #"{"type":"result","subtype":"success","is_error":false,"result":"\#(text)","num_turns":1}"#,
        ]
    }

    /// 出错：assistant 那一行带 error（可以没有），result 是 is_error
    static func failure(_ said: String, error: String? = nil, extra: [String] = [], exit: Int = 1) -> String {
        let code = error.map { #","error":"\#($0)","is_api_error_message":true"# } ?? ""
        return lines([initLine] + extra + [
            #"{"type":"assistant","message":{"model":"<synthetic>","role":"assistant","content":[{"type":"text","text":"\#(said)"}]}\#(code)}"#,
            #"{"type":"result","subtype":"success","is_error":true,"result":"\#(said)","terminal_reason":"api_error"}"#,
        ], exit: exit)
    }
}
