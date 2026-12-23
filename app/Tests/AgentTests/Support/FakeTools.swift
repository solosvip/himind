import Foundation
@testable import Agent

// 本机 AI 工具检查用的假程序（本机 AI 工具第 03 张）：临时文件夹里的 sh 脚本，问版本、看帮助、查登录、列模型各回一段，
// 每回被跑在旁边的「名字.ran」里记一行参数、「名字.env」里记它拿到的环境变量。没有官方签名：核对签名在检查里换成假的。
struct FakeTool {
    var version = "2.1.336 (Claude Code)"
    var versionExit = 0
    var help = FakeTool.claudeHelp
    var status = #"{"loggedIn":true,"authMethod":"claude.ai","email":"someone@example.com","orgName":"某某的团队"}"#
    var statusExit = 0
    var models = "gemini-4-neon\tGemini 4 Neon"
    var modelsExit = 0

    /// 帮助里写着 Claude Code 要用的全部开关
    static let claudeHelp = "Options:\n" + LocalToolCatalog.claude.flags.map { "  \($0) <value>  说明" }.joined(separator: "\n")

    @discardableResult
    func write(to file: URL) throws -> URL {
        try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        let script = """
        #!/bin/sh
        printf '%s\\n' "$*" >> '\(file.path).ran'
        env > '\(file.path).env'
        case "$1" in
          --version) printf '%s\\n' '\(version)'; exit \(versionExit) ;;
          --help) printf '%s\\n' '\(help)'; exit 0 ;;
          --setting-sources) printf '%s\\n' '\(status)'; exit \(statusExit) ;;
          models) if [ \(modelsExit) = 0 ]; then printf '%s\\n' '\(models)'; else printf '%s\\n' '\(models)' >&2; fi; exit \(modelsExit) ;;
        esac
        exit 64
        """
        try Data(script.utf8).write(to: file)
        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: file.path)
        return file
    }

    /// 它被跑过的每一回的参数（没跑过是空的）
    static func ran(_ file: URL) -> [String] {
        ((try? String(contentsOf: URL(filePath: file.path + ".ran"), encoding: .utf8)) ?? "").split(separator: "\n", omittingEmptySubsequences: false)
            .dropLast().map(String.init)
    }

    /// 最后一回它拿到的环境变量
    static func environment(_ file: URL) -> [String: String] {
        let text = (try? String(contentsOf: URL(filePath: file.path + ".env"), encoding: .utf8)) ?? ""
        return Dictionary(text.split(separator: "\n").compactMap { line in
            line.firstIndex(of: "=").map { (String(line[..<$0]), String(line[line.index(after: $0)...])) }
        }, uniquingKeysWith: { _, last in last })
    }

    /// 检查里不套真沙箱跑：假程序是 sh 脚本，沙箱只许跑程序自己、不许跑 sh（沙箱规则另有检查真跑）
    static let unsandboxed: LocalToolCheck.Run = { program, arguments, environment, folder, timeout in
        if program == LocalToolSandbox.launcher, arguments.count >= 3, arguments[0] == "-p" {
            return await ProgramRun.run(URL(filePath: arguments[2]), Array(arguments.dropFirst(3)), environment: environment, in: folder, timeout: timeout)
        }
        return await ProgramRun.run(program, arguments, environment: environment, in: folder, timeout: timeout)
    }
}
