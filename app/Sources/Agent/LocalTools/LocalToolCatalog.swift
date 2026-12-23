import Foundation

// 认得的本机 AI 工具（本机 AI 工具第 03 张，规格 .scratch/本机AI工具/spec.md「认得的名单」）：名单写在代码里，名单外的装了也不显示。
// 每家写明名字、程序叫什么、走哪条路、怎么查登录、官方签名是谁、条款哪天查的和出处。以后加一家，先查它的条款、把出处写进那一项。
// 只列第 01 张实测能关干净的：Claude Code、Antigravity。Codex 关不干净（用户的全局说明每次都带进去），等用户定了做法再加（第 05 张）。
struct LocalToolSpec: Sendable, Equatable {
    enum Route: Sendable, Equatable {
        /// `-p` 那条：一问一答，回字
        case print
        /// ACP（agent client protocol）那条
        case acp
    }

    enum Login: Sendable, Equatable {
        /// `claude auth status --json`（官方的登录状态命令）
        case claudeAuthStatus
        /// agy 没有查登录的命令：在沙箱里列出模型（不花额度），列得出来就是登录了（第 01 张实测）
        case agyModels
    }

    /// 模型名单从哪里读（第 07 张，都不花额度）
    enum ModelList: Sendable, Equatable {
        /// 帮助里 --model 那一段举的例子（2.1.336 是 fable、opus、sonnet；它也认全名，名单只是这几个常用的），
        /// 后面接上官方文档列了、帮助里没举的常用别名 also（帮助里已经有的不重复）
        case helpExamples(also: [String])
        /// 查登录时列出来的那张表（agy models：一行一个，编号和名字用制表符隔开）；只配 login 是 agyModels 的，别的查登录回的不是模型表
        case loginList
    }

    /// 固定的编号，功能分配里填它
    let id: String
    let name: String
    /// 程序叫什么（到哪里找见 ToolLocator）
    let program: String
    let route: Route
    let login: Login
    let models: ModelList
    /// 官方签名的开发者编号（苹果签名里的 Team ID）：核对不上的写「不是官方原版」
    let team: String
    /// 每条命令都套系统沙箱（LocalToolSandbox）：agy 在沙箱外一跑就自己升级（第 01 张实测）
    let sandboxed: Bool
    /// 要用到的开关，帮助里都得有，缺了写「版本太旧」（第 04 张照第 01 张实测的那一组用）。
    /// Claude Code 问的时候用的是 --append-system-prompt-file：2.1.336 的帮助只在 bare 那段写成「--append-system-prompt[-file]」，
    /// 照它查会把能用的当成太旧，所以这里查 --append-system-prompt；真不认得 -file 的老版本，问的时候报「unknown option」，说「版本过旧」
    let flags: [String]
    /// 没登录时在终端里运行什么
    let signIn: String
    /// 版本太旧时在终端里运行什么（没有的写空）
    let update: String
    /// 条款哪天核对的、出处
    let termsChecked: String
    let termsSource: String
}

enum LocalToolCatalog {
    static let claude = LocalToolSpec(
        id: "claude", name: "Claude Code", program: "claude", route: .print, login: .claudeAuthStatus,
        // haiku：官方文档「Model aliases」列了（快、适合简单的活，翻译这类正好用），2.1.336 的帮助里没举（2026-12-04 查
        // https://code.claude.com/docs/en/model-config）；用户要能给翻译选 haiku
        models: .helpExamples(also: ["haiku"]),
        team: "Q6L2SF6YDW",  // Developer ID Application: Anthropic PBC
        sandboxed: false,
        flags: ["--setting-sources", "--print", "--output-format", "--verbose", "--include-partial-messages", "--include-hook-events",
                "--no-session-persistence", "--effort", "--append-system-prompt", "--safe-mode", "--exclude-dynamic-system-prompt-sections",
                "--disable-slash-commands", "--allowedTools", "--tools", "--strict-mcp-config", "--mcp-config", "--model"],
        signIn: "claude auth login", update: "claude update",
        termsChecked: "2026-12-03", termsSource: "https://code.claude.com/docs/en/legal-and-compliance")

    static let antigravity = LocalToolSpec(
        id: "agy", name: "Antigravity", program: "agy", route: .acp, login: .agyModels, models: .loginList,
        team: "EQHXZ8M8AV",  // Developer ID Application: Google LLC
        sandboxed: true, flags: [], signIn: "agy", update: "",
        termsChecked: "2026-12-03", termsSource: "https://antigravity.google/terms")

    static let all = [claude, antigravity]
}
