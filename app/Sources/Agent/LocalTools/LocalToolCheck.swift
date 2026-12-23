import Foundation
import Shared

// 核对找到的一个程序能不能用（本机 AI 工具第 03 张，规格「能不能用」），从省事到费事，前一步不过就不往下：
//   1. 是官方原版：苹果签名有效、是那一家签的（CodeSignature）；不是的不运行它；
//   2. 报得出版本（--version）；
//   3. 要用到的开关帮助里都有（--help），缺了写「版本太旧」；
//   4. 登录了：Claude Code 问它官方的登录状态命令（设置来源同样为空）；agy 在沙箱里列模型，列得出来就是登录了。
// 能用的再读模型名单（第 07 张）：Claude Code 从第 3 步的帮助里读，agy 用第 4 步列出来的；读不出来的名单是空的，只能选默认。
// 跑的时候只给白名单里的环境变量，工作目录是空的临时文件夹；agy 的每一条都套沙箱（LocalToolSandbox）。
// 只读登录状态里「登没登录、用的是哪种」，邮箱、账号这些一概不读不存；登录凭据碰都不碰。
struct LocalToolCheck: Sendable {
    /// 核对签名：文件、苹果的写法（检查里换成假的，假程序没有官方签名）
    let verify: @Sendable (URL, String) -> Bool
    /// 跑一条命令：程序、参数、环境变量、工作目录、时限（检查里也是真跑，跑的是临时文件夹里的假程序）
    typealias Run = @Sendable (URL, [String], [String: String], URL, Duration) async -> ProgramRun.Output
    let run: Run
    let home: URL

    static let timeout: Duration = .seconds(20)

    func check(_ spec: LocalToolSpec, _ file: URL, in folder: URL) async -> AIModelAPI.LocalTool {
        var tool = AIModelAPI.LocalTool(id: spec.id, name: spec.name, state: .ready, note: "", version: nil, path: file.path)
        guard verify(file, CodeSignature.requirement(team: spec.team)) else {
            return with(tool, .notOfficial, "不是官方原版：签名对不上，himind 不用它")
        }
        let version = await ask(spec, file, ["--version"], in: folder)
        guard version.status == 0, let number = Self.version(in: version.out) else {
            return with(tool, .broken, "运行不了：\(Self.firstLine(version) ?? "问不出版本")")
        }
        tool.version = number
        var help: ProgramRun.Output?
        if !spec.flags.isEmpty || spec.models != .loginList {
            let said = await ask(spec, file, ["--help"], in: folder)
            if said.status != 0 || spec.flags.contains(where: { !Self.mentions(said.out, $0) }) {
                return with(tool, .tooOld, "版本太旧：在终端里运行 \(spec.update)")
            }
            help = said
        }
        let login: ProgramRun.Output
        switch spec.login {
        case .claudeAuthStatus:
            login = await ask(spec, file, ["--setting-sources", "", "auth", "status", "--json"], in: folder)
            tool = claudeLogin(tool, spec, login)
        case .agyModels:
            login = await ask(spec, file, ["models"], in: folder)
            tool = agyLogin(tool, spec, login)
        }
        guard tool.state == .ready else { return tool }
        switch spec.models {
        case .helpExamples(let also): tool.models = Self.examples(help?.out ?? "", also: also)
        case .loginList: tool.models = Self.listed(login.out)
        }
        return tool
    }

    /// 帮助里 --model 那一段（到下一个开关为止）单引号里的名字，去掉重复的；再接上 also 里帮助没举的（帮助里没有 --model 的，also 也不要：那个版本不能选模型）
    static func examples(_ help: String, also: [String] = []) -> [AIModelAPI.ModelChoice] {
        guard let start = help.range(of: "--model <") else { return [] }
        let rest = help[start.upperBound...]
        let end = rest.firstMatch(of: /\n\s*-/)?.range.lowerBound ?? rest.endIndex
        var names: [String] = []
        for match in rest[..<end].matches(of: /'([A-Za-z0-9][\w.\-]*)'/) where !names.contains(String(match.output.1)) {
            names.append(String(match.output.1))
        }
        for name in also where !names.contains(name) { names.append(name) }
        return names.map { .init(id: $0, name: $0) }
    }

    /// 列出来的表：一行一个，编号和名字用制表符隔开；编号有空格、没有制表符的行不要
    static func listed(_ out: String) -> [AIModelAPI.ModelChoice] {
        out.split(whereSeparator: \.isNewline).compactMap { line in
            let parts = line.split(separator: "\t", maxSplits: 1).map { $0.trimmingCharacters(in: .whitespaces) }
            guard parts.count == 2, !parts[0].isEmpty, !parts[0].contains(" ") else { return nil }
            return .init(id: parts[0], name: parts[1].isEmpty ? parts[0] : parts[1])
        }
    }

    /// loggedIn 是 true 才算登录了；authMethod 是 claude.ai 的用的是订阅，别的（控制台、密钥）按用量付费
    private func claudeLogin(_ tool: AIModelAPI.LocalTool, _ spec: LocalToolSpec, _ said: ProgramRun.Output) -> AIModelAPI.LocalTool {
        let status = try? JSONSerialization.jsonObject(with: Data(said.out.utf8)) as? [String: Any]
        // 回了 JSON 却没有 loggedIn（以后改了写法）：不照抄它说的，那里面有邮箱、团队名
        if status != nil, status?["loggedIn"] as? Bool == nil { return with(tool, .broken, "查不了登录状态：回的话里没有登没登录") }
        guard let loggedIn = status?["loggedIn"] as? Bool else { return with(tool, .broken, "查不了登录状态：\(Self.firstLine(said) ?? "没有回话")") }
        guard loggedIn else { return with(tool, .notLoggedIn, "还没登录：在终端里运行 \(spec.signIn)") }
        return with(tool, .ready, status?["authMethod"] as? String == "claude.ai" ? "用你的 Claude 订阅" : "用的是密钥，按用量付费")
    }

    /// 列得出模型就是登录了；让先登录的（"Please sign in"）是没登录；别的是查不了
    private func agyLogin(_ tool: AIModelAPI.LocalTool, _ spec: LocalToolSpec, _ said: ProgramRun.Output) -> AIModelAPI.LocalTool {
        if said.status == 0 { return with(tool, .ready, "用你登录的 Google 账号") }
        if (said.out + said.err).localizedCaseInsensitiveContains("sign in") { return with(tool, .notLoggedIn, "还没登录：在终端里运行 \(spec.signIn) 登录") }
        return with(tool, .broken, "查不了登录状态：\(Self.firstLine(said) ?? "没有回话")")
    }

    private func ask(_ spec: LocalToolSpec, _ file: URL, _ arguments: [String], in folder: URL) async -> ProgramRun.Output {
        let environment = Self.environment(home: home, temporary: folder)
        guard spec.sandboxed else { return await run(file, arguments, environment, folder, Self.timeout) }
        return await run(LocalToolSandbox.launcher, LocalToolSandbox.arguments(file, arguments, home: home, work: folder), environment, folder, Self.timeout)
    }

    private func with(_ tool: AIModelAPI.LocalTool, _ state: AIModelAPI.LocalToolState, _ note: String) -> AIModelAPI.LocalTool {
        var tool = tool
        tool.state = state
        tool.note = note
        return tool
    }

    /// 「2.1.336 (Claude Code)」「1.5.23」里的版本号：第一个数字加点的
    /// 跑本机 AI 工具时只给这几样（规格「环境变量只给白名单」）：主目录、用户名（Claude Code 靠它去钥匙串找登录，少了当成没登录）、
    /// 语言、系统目录的程序搜索路径、临时目录。密钥、代理、Node 调试、动态库注入这些都在外面。核对时、问它时都照这一份
    static func environment(home: URL, temporary: URL) -> [String: String] {
        ["HOME": home.path, "USER": NSUserName(), "LANG": "en_US.UTF-8", "PATH": "/usr/bin:/bin:/usr/sbin:/sbin", "TMPDIR": temporary.path]
    }

    static func version(in text: String) -> String? {
        text.firstMatch(of: /\d+(\.\d+)+/).map { String($0.output.0) }
    }

    /// 帮助里写着这个开关（后面不是字母、数字、连字符，--tools 不算 --toolsX）
    static func mentions(_ help: String, _ flag: String) -> Bool {
        var rest = help[...]
        while let range = rest.range(of: flag) {
            let next = rest[range.upperBound...].first
            if next.map({ !($0.isLetter || $0.isNumber || $0 == "-") }) ?? true { return true }
            rest = rest[range.upperBound...]
        }
        return false
    }

    /// 说的第一句（先看错误输出），太长截掉，里面的邮箱换掉（这句会记进资料库、给用户复制）；超时、没跑起来的说一声
    static func firstLine(_ said: ProgramRun.Output) -> String? {
        if said.status == nil { return "没有回话（超时或者没跑起来）" }
        let line = (said.err + "\n" + said.out).split(separator: "\n").map { $0.trimmingCharacters(in: .whitespaces) }.first { !$0.isEmpty }
        return line.map { String($0.replacing(/[^\s@"'<>()]+@[^\s@"'<>()]+\.[A-Za-z]{2,}/, with: "（邮箱）").prefix(200)) }
    }
}

extension LocalToolCheck {
    /// 真核对：真的签名、真的跑
    static func system(home: URL) -> LocalToolCheck {
        LocalToolCheck(verify: CodeSignature.satisfies, run: ProgramRun.run, home: home)
    }
}
