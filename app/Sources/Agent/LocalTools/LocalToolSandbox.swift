import Foundation

// 跑 agy 的每一条命令（问版本、列模型、ACP 问一句）都套 macOS 的系统沙箱（本机 AI 工具第 01、03、06 张）：
//   - 写：全挡，只放 /dev/null。agy 在沙箱外一跑就自己升级（第 01 张实测），也会往自己的目录写会话记录；
//   - 跑程序：只许它自己和 /usr/bin/security（钥匙串助手，agy 用它取自己的登录）；
//   - 读文件、列文件夹：一律挡，只许它要的（待定第 108 张，2026-12-03 用 agy 1.5.23 一项项去掉试过，问版本、列模型、ACP 问一句都要过）：
//     - 根目录本身：它起来时要看一眼，不许就直接崩；
//     - /System、/usr：系统的程序库；
//     - /dev/null：取登录时要读，不许就报没登录；
//     - 它自己、security、这一回的空工作目录（也是它的 TMPDIR）；
//     - 钥匙串：它的登录在里面；
//     - 它的 6 个状态文件（stateFiles）。
//     用户的钩子、外接工具、技能、规则、偏好设置，himind 别的临时文件（视频帧、原图、转文字的录音），主目录外装的东西
//     （/Applications、/opt/homebrew 里的）都读不到；名字固定的文件换成链接、指到别处，沙箱照链接指向的位置认，也读不到。
//     偏好设置原来放开着，实测用不着。
//   - 文件信息（有没有、多大、什么时候改的）照旧都许，只挡 /Volumes：读不到内容、列不出文件夹；
//     只许上面那几处的话，它连本机的名字（localhost）都找不到、起不来（实测）。
enum LocalToolSandbox {
    static let launcher = URL(filePath: "/usr/bin/sandbox-exec")

    /// agy 的那 6 个状态文件（相对主目录）
    static let stateFiles = [
        ".gemini/antigravity-cli/installation_id",
        ".gemini/antigravity-ide/installation_id",
        ".gemini/antigravity-cli/jetski_state.pbtxt",
        ".gemini/antigravity-cli/cache/onboarding.json",
        ".gemini/antigravity-cli/cache/default_project_id.txt",
        ".gemini/config/projects/default-cli-project.json",
    ]

    /// 照这份规则跑 program：sandbox-exec -p <规则> <program> <arguments…>；work 是这一回的空工作目录（也是它的 TMPDIR）
    static func arguments(_ program: URL, _ arguments: [String], home: URL, work: URL) -> [String] {
        ["-p", profile(program: program, home: home, work: work), program.path] + arguments
    }

    static func profile(program: URL, home: URL, work: URL) -> String {
        let literal = { (path: String) in "(literal \(quoted(path)))" }
        let subpath = { (path: String) in "(subpath \(quoted(path)))" }
        let me = real(program), home = real(home), work = real(work), security = "/usr/bin/security"
        return ([
            "(version 1)",
            "(allow default)",
            "(deny file-write*)",
            "(allow file-write* \(literal("/dev/null")))",
            "(deny process-exec)",
            "(allow process-exec \(literal(me)) \(literal(security)))",
            "(deny file-read*)",
            "(allow file-read-metadata)",
            "(deny file-read-metadata \(subpath("/Volumes")))",
            "(allow file-read* \(literal("/")) \(subpath("/System")) \(subpath("/usr")) \(literal("/dev/null")))",
            "(allow file-read* \(literal(me)) \(literal(security)) \(subpath(work)))",
            "(allow file-read* \(subpath(home + "/Library/Keychains")))",
        ] + stateFiles.map { "(allow file-read* \(literal(home + "/" + $0)))" }).joined(separator: "\n")
    }

    /// 沙箱照真实的位置认（/var 其实是 /private/var）：规则里写符号链接指向的那个
    private static func real(_ url: URL) -> String {
        guard let resolved = realpath(url.path, nil) else { return url.path }
        defer { free(resolved) }
        return String(cString: resolved)
    }

    /// 沙箱规则里的字串：反斜杠和双引号要转义
    private static func quoted(_ text: String) -> String {
        "\"" + text.replacingOccurrences(of: "\\", with: "\\\\").replacingOccurrences(of: "\"", with: "\\\"") + "\""
    }
}
