import Foundation
import Shared
import Testing
@testable import Agent

// 找本机 AI 工具（本机 AI 工具第 03 张，ToolLocator、LocalToolSearch、POST /v1/ai/local/find）：程序是临时文件夹里的假程序，
// 登录 shell 换成假的（不跑用户真的 shell 配置），核对签名换成假的（名字所在的文件夹以「冒名」开头的当成签名对不上）。
@Suite struct LocalToolSearchTests {
    let folder = TestTemp.root.appending(path: "himind-local-search-\(UUID().uuidString)")
    var home: URL { folder.appending(path: "home") }

    func real(_ url: URL) -> URL { url.resolvingSymlinksInPath() }

    @Test("快找看程序搜索路径、登录 shell 的路径、常见安装目录，符号链接指向同一个的算一个；深找再问登录 shell（不像路径的不要）、包管理、Node 版本")
    func locates() async throws {
        defer { try? FileManager.default.removeItem(at: folder) }
        let inPath = try FakeTool().write(to: folder.appending(path: "路径甲/claude"))
        let login = folder.appending(path: "登录路径")
        try FileManager.default.createDirectory(at: login, withIntermediateDirectories: true)
        try FileManager.default.createSymbolicLink(at: login.appending(path: "claude"), withDestinationURL: inPath)
        let agy = try FakeTool().write(to: folder.appending(path: "homebrew/bin/agy"))
        let npm = try FakeTool().write(to: folder.appending(path: "npm/bin/claude"))
        let nvm = try FakeTool().write(to: home.appending(path: ".nvm/versions/node/v22.1.0/bin/claude"))
        let asked = Asked()
        let locator = ToolLocator(home: home, path: inPath.deletingLastPathComponent().path + ":/usr/bin",
                                  systemFolders: [folder.appending(path: "homebrew/bin").path]) { script in
            await asked.add(script)
            switch script {
            case "command printf %s \"$PATH\"": return "欢迎回来\n\(login.path):/usr/bin"
            case "whence -p claude 2>/dev/null || type -P claude 2>/dev/null || command -v claude 2>/dev/null": return "claude\n\(login.path)/claude\n"
            case "whence -p agy 2>/dev/null || type -P agy 2>/dev/null || command -v agy 2>/dev/null": return "agy\n"
            case "npm prefix -g 2>/dev/null": return folder.appending(path: "npm").path + "\n"
            default: return ""
            }
        }
        let quick = await locator.places(deep: false)
        let folders = [inPath.deletingLastPathComponent().path, "/usr/bin", login.path, home.appending(path: ".local/bin").path,
                       home.appending(path: ".bun/bin").path, home.appending(path: ".npm-global/bin").path, home.appending(path: ".cargo/bin").path,
                       folder.appending(path: "homebrew/bin").path]
        #expect(quick.folders == folders, "登录 shell 先打招呼的那句不算；重复的去掉；检查里不看这台 Mac 真的 /opt/homebrew/bin")
        #expect(quick.looked == ["程序搜索路径和常见安装目录：" + folders.joined(separator: "、")], "防：只记几个目录、不记是哪几个")
        let claude = await locator.find("claude", in: quick)
        #expect(claude.files == [real(inPath)], "防：同一个程序的符号链接当成两个")
        #expect(claude.looked == ["程序搜索路径和常见安装目录里：\(real(inPath).path)"])
        #expect(await locator.find("agy", in: quick).files == [real(agy)])
        #expect(await asked.scripts == ["command printf %s \"$PATH\""], "快找只问登录 shell 一回路径")

        let deep = await locator.places(deep: true)
        #expect(deep.looked.contains("npm 的全局目录：\(folder.appending(path: "npm/bin").path)") && deep.looked.contains("pnpm 的全局目录：没装或者没有回话"))
        let found = await locator.find("claude", in: deep)
        #expect(found.files == [real(inPath), real(npm), real(nvm)])
        #expect(found.looked.contains("登录 shell 里问 claude 在哪：\(login.path)/claude"), "函数包着时 command -v 回的名字不当路径")
        #expect(found.looked.contains("npm 的全局目录 \(folder.appending(path: "npm/bin").path)：\(npm.path)"))
        #expect(found.looked.contains("Node 版本 \(nvm.deletingLastPathComponent().path)：\(nvm.path)"))
        #expect(await locator.find("agy", in: deep).looked.contains("登录 shell 里问 agy 在哪：回的不是程序的位置"))
        // 包管理一回找只问一次（几家共用），每家问一次它在哪
        let scripts = await asked.scripts
        #expect(scripts.filter { $0.hasPrefix("npm prefix") }.count == 1 && scripts.filter { $0.hasPrefix("whence") }.count == 2)

        let silent = await ToolLocator(home: home, path: nil, systemFolders: []) { _ in "" }.places(deep: false)
        #expect(silent.looked.first == "登录 shell 的程序搜索路径：没问到（超时、没跑起来或者没有回话）")
    }

    @Test("接口：读名单不找；叫找先回上次的、searching 是 true，找完是新的；同一家挑能用的、版本新的；上次用的下回也核对；关掉再开先有上次的；只给窗口")
    func search() async throws {
        defer { try? FileManager.default.removeItem(at: folder) }
        let older = try FakeTool(version: "2.1.300 (Claude Code)").write(to: folder.appending(path: "甲/claude"))
        let newer = try FakeTool().write(to: folder.appending(path: "乙/claude"))
        try FakeTool(version: "9.9.9").write(to: folder.appending(path: "冒名/claude"))
        let agy = try FakeTool(version: "1.5.23", models: "Please sign in to view available models.", modelsExit: 1)
            .write(to: folder.appending(path: "npm/bin/agy"))
        let paths = Locked(["甲", "乙", "冒名"].map { folder.appending(path: $0).path }.joined(separator: ":"))
        let npmPrefix = folder.appending(path: "npm").path
        let tools: LocalToolSearch.Tools = { [home] work in
            (ToolLocator(home: home, path: paths.value, systemFolders: []) { $0 == "npm prefix -g 2>/dev/null" ? npmPrefix : "" },
             LocalToolCheck(verify: { file, _ in file.deletingLastPathComponent().lastPathComponent != "冒名" }, run: FakeTool.unsandboxed, home: home))
        }
        let agent = try await TestAgent.start(localTools: tools)

        let first = try await agent.get(AIModelAPI.models)
        #expect(first.body["local"] == .array([]) && first.body["searching"] == .bool(false) && first.body["looked"] == .array([]))
        let started = try await find(agent, deep: false)
        #expect(started.status == 200 && started.body["searching"] == .bool(true))
        let quick = try await settled(agent)
        #expect(quick.local.map(\.path) == [real(newer).path], "快找：claude 挑能用的里版本最新的，冒名的 9.9.9 不要；agy 只在 npm 目录里，快找找不到")
        #expect(quick.local.first?.version == "2.1.336" && quick.local.first?.note == "用你的 Claude 订阅")
        #expect(quick.looked.prefix(2).last?.hasPrefix("程序搜索路径和常见安装目录：") == true, "这里的假登录 shell 不回话，头一行说没问到")
        #expect(quick.looked.contains("Claude Code · 核对 \(real(folder.appending(path: "冒名/claude")).path)：不是官方原版：签名对不上，himind 不用它"))
        #expect(FakeTool.ran(older) == ["--version", "--help", "--setting-sources  auth status --json"], "旧的也核对过")

        _ = try await find(agent, deep: true)
        let deep = try await settled(agent)
        #expect(deep.local.map(\.id) == ["claude", "agy"])
        #expect(deep.local.last == .init(id: "agy", name: "Antigravity", state: .notLoggedIn, note: "还没登录：在终端里运行 agy 登录",
                                         version: "1.5.23", path: real(agy).path))

        // 乙不在程序搜索路径里了：上次用的那个照样放进来核对
        paths.value = folder.appending(path: "甲").path
        _ = try await find(agent, deep: false)
        let remembered = try await settled(agent)
        #expect(remembered.local.map(\.path) == [real(newer).path, real(agy).path], "agy 只在 npm 目录里，快找也照样核对上次那个")
        #expect(remembered.looked.contains("Claude Code · 上次用的：\(real(newer).path)"))

        // 关掉再开：读名单先有上次的；登录状态里的邮箱、团队名没记进资料库
        agent.stop(keepLibrary: true)
        let again = try await TestAgent.start(library: agent.library, localTools: tools)
        defer { again.stop() }
        let reopened = try await again.get(AIModelAPI.models)
        #expect(reopened.body["local"].array?.compactMap { $0["id"].string } == ["claude", "agy"] && reopened.body["searching"] == .bool(false))
        let setting = try await again.agent.library.storedLocalTools()
        #expect(!"\(setting)".contains("someone@example.com") && !"\(setting)".contains("某某的团队"))

        // 只给窗口；deep 要写真假
        #expect(try await again.post(AIModelAPI.findLocal, .object(["deep": .bool(true)])).status == 403)
        #expect(try await again.post(AIModelAPI.findLocal, .object(["deep": .string("yes")]), origin: nil).status == 400)
        #expect(try await again.get(AIModelAPI.findLocal, origin: nil).status == 405)
    }

    @Test("快找还没完时点「重新找」：快找完了接着深找，一直是「正在找」；记的上次结果读不懂时当成没找过，名单照样读得出")
    func deepAfterQuick() async throws {
        defer { try? FileManager.default.removeItem(at: folder) }
        let agy = try FakeTool(version: "1.5.23").write(to: folder.appending(path: "npm/bin/agy"))
        let npmPrefix = folder.appending(path: "npm").path
        let tools: LocalToolSearch.Tools = { [home] work in
            (ToolLocator(home: home, path: nil, systemFolders: []) { script in
                // 快找问路径时慢一点，好在它还没完时点「重新找」
                if script.hasPrefix("command printf") { try? await Task.sleep(for: .milliseconds(400)) }
                return script == "npm prefix -g 2>/dev/null" ? npmPrefix : ""
            }, LocalToolCheck(verify: { _, _ in true }, run: FakeTool.unsandboxed, home: home))
        }
        let agent = try await TestAgent.start(localTools: tools)
        defer { agent.stop() }
        _ = try await find(agent, deep: false)
        let clicked = try await find(agent, deep: true)
        #expect(clicked.body["searching"] == .bool(true))
        let done = try await settled(agent)
        #expect(done.local.map(\.path) == [real(agy).path], "防：点了「重新找」被正在跑的快找吞掉，只在 npm 目录里的找不到")

        try await agent.agent.library.writeSetting("local_ai_tools", "{\"tools\": \"以后改了写法\"}")
        let restarted = try await TestAgent.start(library: agent.library, localTools: tools)
        defer { restarted.stop() }
        let list = try await restarted.get(AIModelAPI.models)
        #expect(list.status == 200 && list.body["local"] == .array([]), "防：记的读不懂，整张 AI 模型名单读不出来")
    }

    @Test("没给找的（检查、检查版）：本机那一栏是空的，叫找也不起") func noSearch() async throws {
        let agent = try await TestAgent.start()
        defer { agent.stop() }
        let found = try await find(agent, deep: true)
        #expect(found.status == 200 && found.body["local"] == .array([]) && found.body["searching"] == .bool(false))
    }

    @Test("分给 Claude Code 以后卸掉：分配还在，名单里那一行写「找不到了」；装回来再找照常；只分给了本机工具也算 AI 设好了（本机 AI 工具第 04 张）")
    func missingAfterUninstall() async throws {
        defer { try? FileManager.default.removeItem(at: folder) }
        let claude = try FakeTool().write(to: folder.appending(path: "甲/claude"))
        let tools: LocalToolSearch.Tools = { [home, folder] work in
            (ToolLocator(home: home, path: folder.appending(path: "甲").path, systemFolders: []) { _ in "" },
             LocalToolCheck(verify: { _, _ in true }, run: FakeTool.unsandboxed, home: home))
        }
        let agent = try await TestAgent.start(localTools: tools)
        defer { agent.stop() }
        _ = try await find(agent, deep: false)
        #expect(try await settled(agent).local.map(\.state) == [.ready])
        // 资料库里留着一个现在不认得的编号（比如以后不再支持的工具）：不算设好了
        _ = try await agent.agent.library.updateAIModels { $0.uses["translate"] = "以后不认得的" }
        #expect(try await !StartRoutesTests.done(agent).contains(.ai), "防：分给了不认得的编号也算 AI 设好了")
        let used = try await agent.post(AIModelAPI.use, .object(["feature": .string("translate"), "model": .string("claude")]), origin: nil)
        #expect(used.status == 200 && used.body["uses"] == .object(["translate": .string("claude"), "readPictures": .string("mac")]))
        #expect(used.body["local"].array?.count == 1, "防：找到了的又补一行找不到了")
        #expect(try await StartRoutesTests.done(agent).contains(.ai), "防：只分给了本机工具，「开始使用」里 AI 那一项没勾")

        try FileManager.default.removeItem(at: claude)
        _ = try await find(agent, deep: false)
        let gone = try await settled(agent)
        #expect(gone.uses == ["translate": "claude", "readPictures": "mac"], "防：卸掉以后分配没了")
        #expect(gone.local == [.init(id: "claude", name: "Claude Code", state: .missing, note: AIModelBook.missingNote, version: nil, path: "")],
                "防：分给了它、名单里却没有它，网页整张名单读不懂")
        #expect(try await agent.get(AIModelAPI.models).body["local"].array?.first?["state"] == .string("missing"))

        try FakeTool().write(to: claude)
        _ = try await find(agent, deep: false)
        #expect(try await settled(agent).local.map(\.state) == [.ready], "装回来找到了照常")
    }

    private func find(_ agent: TestAgent, deep: Bool) async throws -> TestAgent.Reply {
        try await agent.post(AIModelAPI.findLocal, .object(["deep": .bool(deep)]), origin: nil)
    }

    /// 隔一会儿读一次名单，等 searching 变回 false
    private func settled(_ agent: TestAgent) async throws -> AIModelAPI.Models {
        for _ in Patience() {
            let reply = try await agent.get(AIModelAPI.models)
            let models = try WindowAPI.decoder.decode(AIModelAPI.Models.self, from: reply.data)
            if !models.searching { return models }
            try await Task.sleep(for: .milliseconds(50))
        }
        throw Rejection.badRequest("\(Patience.ranOut)找完")
    }
}

/// 登录 shell 被问了哪几段
private actor Asked {
    private(set) var scripts: [String] = []

    func add(_ script: String) {
        scripts.append(script)
    }
}

/// 检查中途改的值（找的人每一回照它）
private final class Locked<Value: Sendable>: @unchecked Sendable {
    private let lock = NSLock()
    private var stored: Value

    init(_ value: Value) { stored = value }

    var value: Value {
        get { lock.withLock { stored } }
        set { lock.withLock { stored = newValue } }
    }
}

private extension Library {
    /// 直接往设置里写一项（检查用：写一份读不懂的）
    func writeSetting(_ key: String, _ value: String) throws {
        try database.setSetting(key, value)
    }
}
