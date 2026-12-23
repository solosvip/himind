import Foundation

// 找本机 AI 工具的程序在哪（本机 AI 工具第 03 张，规格「找」）。
// 从访达、开机自启起来的后台不带用户 shell 的配置，程序搜索路径只有系统那几个，所以要自己找：
//   - 快找（打开设置「模型」时）：后台自己的程序搜索路径、用户登录 shell 的程序搜索路径、常见的安装目录；
//   - 深找（点「重新找」时）再从省事到费事一步步来：在登录 shell 里问它真正的文件在哪（跳过别名和函数）、
//     npm、pnpm、bun、yarn 的全局程序目录、volta、asdf、mise 的目录和 nvm、fnm 每个 Node 版本的目录。
// 看哪些地方（places）一回只算一次，名单上几家共用；同一个程序找到几个都留着（符号链接指向同一个的算一个），
// 由 LocalToolCheck 逐个核对、挑版本最新的。每一步找了哪里、找到了什么都记下来，找不到时给用户复制。
// 登录 shell 会跑用户自己的配置，所以限时（LoginShell），一回找最多起 1 + 4 + 家数 回。
struct ToolLocator: Sendable {
    /// 用户的主目录（检查里换成临时文件夹）
    let home: URL
    /// 后台自己的程序搜索路径
    let path: String?
    /// 常见安装目录里不在主目录下的那几个（检查里换成临时文件夹，不碰这台 Mac 上真装的程序）
    let systemFolders: [String]
    /// 在用户的登录 shell 里跑一段，回它印出来的（没跑成、超时的回空）；检查里换成假的，不跑用户真的登录 shell
    let shell: @Sendable (_ script: String) async -> String

    static let systemFolders = ["/opt/homebrew/bin", "/usr/local/bin"]

    init(home: URL, path: String?, systemFolders: [String] = Self.systemFolders, shell: @escaping @Sendable (_ script: String) async -> String) {
        self.home = home
        self.path = path
        self.systemFolders = systemFolders
        self.shell = shell
    }

    /// 这一回要看的地方
    struct Places: Sendable {
        var deep = false
        /// 快找看的目录：后台的程序搜索路径、登录 shell 的程序搜索路径、常见的安装目录（去掉重复的）
        var folders: [String] = []
        /// 深找再看的包管理全局程序目录：哪一家、目录
        var packages: [(name: String, folder: URL)] = []
        var looked: [String] = []
    }

    struct Found: Sendable, Equatable {
        /// 找到的程序（已经把符号链接换成真的文件，去掉了重复的），照找到的先后
        var files: [URL] = []
        /// 每一步找了哪里、找到了什么
        var looked: [String] = []

        mutating func add(_ file: URL) {
            let real = file.resolvingSymlinksInPath()
            if !files.contains(real) { files.append(real) }
        }
    }

    func places(deep: Bool) async -> Places {
        var places = Places(deep: deep)
        // 登录 shell 先打招呼的话不算：要最后一行带斜杠的
        let login = await shell("command printf %s \"$PATH\"").split(separator: "\n").last(where: { $0.contains("/") }).map(String.init)
        if login == nil { places.looked.append("登录 shell 的程序搜索路径：没问到（超时、没跑起来或者没有回话）") }
        let common = [".local/bin", ".bun/bin", ".npm-global/bin", ".cargo/bin"].map { home.appending(path: $0).path } + systemFolders
        var seen = Set<String>()
        places.folders = ((path ?? "").split(separator: ":").map(String.init) + (login ?? "").split(separator: ":").map(String.init) + common)
            .filter { $0.hasPrefix("/") && seen.insert($0).inserted }
        places.looked.append("程序搜索路径和常见安装目录：" + places.folders.joined(separator: "、"))
        if deep { await askPackageManagers(&places) }
        return places
    }

    func find(_ program: String, in places: Places) async -> Found {
        var found = Found()
        for folder in places.folders where Self.isProgram(URL(filePath: folder).appending(path: program)) {
            found.add(URL(filePath: folder).appending(path: program))
        }
        found.looked.append("程序搜索路径和常见安装目录里：" + (found.files.isEmpty ? "没有 \(program)" : found.files.map(\.path).joined(separator: "、")))
        guard places.deep else { return found }
        await askLoginShell(program, &found)
        for (name, folder) in places.packages { look(in: folder, for: program, as: "\(name) 的全局目录", &found) }
        lookInVersionManagers(program, &found)
        return found
    }

    /// 问它真正的文件在哪：whence -p（zsh）、type -P（bash）跳过别名和函数，都不认的 shell 用 command -v 兜底
    /// （函数包着时 command -v 回的是名字，不像路径的不要）。三种写在一段里，只起一回登录 shell
    private func askLoginShell(_ program: String, _ found: inout Found) async {
        let said = await shell("whence -p \(program) 2>/dev/null || type -P \(program) 2>/dev/null || command -v \(program) 2>/dev/null")
        let path = said.split(separator: "\n").map { $0.trimmingCharacters(in: .whitespaces) }.first { $0.hasPrefix("/") }
        if let path, Self.isProgram(URL(filePath: path)) {
            found.add(URL(filePath: path))
            found.looked.append("登录 shell 里问 \(program) 在哪：\(path)")
        } else {
            found.looked.append("登录 shell 里问 \(program) 在哪：" + (said.isEmpty ? "没有回话" : "回的不是程序的位置"))
        }
    }

    /// 问每家的全局程序目录：npm 新版没有 bin -g，问 prefix -g（/opt/homebrew），程序在它下面的 bin 里；
    /// pnpm、bun、yarn 直接回程序目录（pnpm 的 root -g 是 node_modules，和程序目录不挨着，不能从它推）
    private func askPackageManagers(_ places: inout Places) async {
        for (name, script, inside) in [("npm", "npm prefix -g", "bin"), ("pnpm", "pnpm bin -g", ""),
                                       ("bun", "bun pm bin -g", ""), ("yarn", "yarn global bin", "")] {
            let said = await shell("\(script) 2>/dev/null")
            guard let line = said.split(separator: "\n").last.map({ $0.trimmingCharacters(in: .whitespaces) }), line.hasPrefix("/") else {
                places.looked.append("\(name) 的全局目录：没装或者没有回话")
                continue
            }
            let folder = inside.isEmpty ? URL(filePath: line) : URL(filePath: line).appending(path: inside)
            places.packages.append((name, folder))
            places.looked.append("\(name) 的全局目录：\(folder.path)")
        }
    }

    private func lookInVersionManagers(_ program: String, _ found: inout Found) {
        for shims in [".volta/bin", ".asdf/shims", ".local/share/mise/shims", "Library/pnpm"] {
            look(in: home.appending(path: shims), for: program, as: "版本管理的目录", &found)
        }
        // nvm、fnm 每个 Node 版本一个目录（fnm 多一层 installation）
        for (root, inside) in [(".nvm/versions/node", "bin"), ("Library/Application Support/fnm/node-versions", "installation/bin")] {
            let folder = home.appending(path: root)
            let versions = ((try? FileManager.default.contentsOfDirectory(atPath: folder.path)) ?? []).sorted()
            if versions.isEmpty { found.looked.append("\(folder.path)：没有") }
            for version in versions { look(in: folder.appending(path: version).appending(path: inside), for: program, as: "Node 版本", &found) }
        }
    }

    private func look(in folder: URL, for program: String, as what: String, _ found: inout Found) {
        let file = folder.appending(path: program)
        if Self.isProgram(file) {
            found.add(file)
            found.looked.append("\(what) \(folder.path)：\(file.path)")
        } else {
            found.looked.append("\(what) \(folder.path)：没有 \(program)")
        }
    }

    /// 是个能跑的文件（不是文件夹）
    static func isProgram(_ file: URL) -> Bool {
        var folder: ObjCBool = false
        return FileManager.default.fileExists(atPath: file.path, isDirectory: &folder) && !folder.boolValue
            && FileManager.default.isExecutableFile(atPath: file.path)
    }

    /// 真找：用户的主目录、后台自己的程序搜索路径、用户真的登录 shell（folder 是这一回找用的空临时文件夹）
    static func system(in folder: URL) -> ToolLocator {
        let home = FileManager.default.homeDirectoryForCurrentUser
        return ToolLocator(home: home, path: ProcessInfo.processInfo.environment["PATH"]) { script in
            await LoginShell.run(script, home: home, in: folder)
        }
    }
}
