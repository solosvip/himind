import Foundation

// 在用户的登录 shell 里跑一段，问程序搜索路径、问程序在哪（ToolLocator 用，本机 AI 工具第 03 张）。
// 带 -i：很多人的程序搜索路径写在 .zshrc 里，只有交互式 shell 才读。会跑用户自己的配置，所以限时（配置里有卡住的命令也不挂死）；
// TERM=dumb 让它别画终端，工作目录是空的临时文件夹（当前目录里的配置文件不掺进来）。只给装好的 himind 用，检查里换成假的。
enum LoginShell {
    static let timeout: Duration = .seconds(8)

    /// 用户的登录 shell（系统用户信息里写的那个，读不到用 zsh）
    static var program: URL {
        guard let entry = getpwuid(getuid()), let shell = entry.pointee.pw_shell, shell.pointee != 0 else { return URL(filePath: "/bin/zsh") }
        return URL(filePath: String(cString: shell))
    }

    static func run(_ script: String, home: URL, in folder: URL) async -> String {
        let environment = ["HOME": home.path, "USER": NSUserName(), "LOGNAME": NSUserName(), "SHELL": program.path, "TERM": "dumb",
                           "LANG": "en_US.UTF-8", "PATH": "/usr/bin:/bin:/usr/sbin:/sbin", "TMPDIR": folder.path]
        let said = await ProgramRun.run(program, ["-ilc", script], environment: environment, in: folder, timeout: timeout)
        return said.status == 0 ? said.out : ""
    }
}
