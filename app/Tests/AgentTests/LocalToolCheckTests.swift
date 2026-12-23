import Foundation
import os
import Shared
import Testing
@testable import Agent

// 核对找到的本机 AI 工具能不能用（本机 AI 工具第 03 张，LocalToolCheck）：假程序是临时文件夹里的 sh 脚本（FakeTool），
// 核对签名换成假的（所在文件夹叫「冒名」的当成签名对不上）。沙箱、签名另有两条用系统自带的程序真跑。
@Suite struct LocalToolCheckTests {
    let folder = TestTemp.root.appending(path: "himind-local-tools-\(UUID().uuidString)")
    var home: URL { folder.appending(path: "home") }

    func check(_ run: @escaping LocalToolCheck.Run = { await ProgramRun.run($0, $1, environment: $2, in: $3, timeout: $4) }) -> LocalToolCheck {
        LocalToolCheck(verify: { file, requirement in
            file.deletingLastPathComponent().lastPathComponent != "冒名"
                && LocalToolCatalog.all.contains { requirement == CodeSignature.requirement(team: $0.team) }
        }, run: run, home: home)
    }

    func claude(_ fake: FakeTool, named name: String) async throws -> (AIModelAPI.LocalTool, URL) {
        let file = try fake.write(to: folder.appending(path: name).appending(path: "claude"))
        let work = folder.appending(path: "work-\(name)")
        try FileManager.default.createDirectory(at: work, withIntermediateDirectories: true)
        return (await check().check(LocalToolCatalog.claude, file, in: work), file)
    }

    @Test("Claude Code：订阅、密钥、没登录、版本太旧、运行不了、查不了登录、不是原版，各说一句原因和怎么办；只给白名单里的环境变量") func claudeStates() async throws {
        defer { try? FileManager.default.removeItem(at: folder) }
        let (ready, file) = try await claude(FakeTool(), named: "订阅")
        // 假的帮助里 --model 那一段没举例子：名单里只有官方文档列的 haiku
        #expect(ready == AIModelAPI.LocalTool(id: "claude", name: "Claude Code", state: .ready, note: "用你的 Claude 订阅", version: "2.1.336", path: file.path,
                                              models: [.init(id: "haiku", name: "haiku")]))
        // 先问版本、再看帮助、最后查登录（设置来源为空）；登录状态里的邮箱、团队名不往外带
        #expect(FakeTool.ran(file) == ["--version", "--help", "--setting-sources  auth status --json"])
        #expect(!"\(ready)".contains("someone@example.com") && !"\(ready)".contains("某某的团队"))
        // 防：把后台的环境（代理、别的程序的密钥）整个交给它
        let environment = FakeTool.environment(file)
        #expect(Set(environment.keys).subtracting(["PWD", "SHLVL", "_"]) == ["HOME", "USER", "LANG", "PATH", "TMPDIR"])
        #expect(environment["HOME"] == home.path && environment["PATH"] == "/usr/bin:/bin:/usr/sbin:/sbin")

        let key = try await claude(FakeTool(status: #"{"loggedIn":true,"authMethod":"console"}"#), named: "密钥").0
        #expect(key.state == .ready && key.note == "用的是密钥，按用量付费")
        let out = try await claude(FakeTool(status: #"{"loggedIn":false}"#, statusExit: 1), named: "没登录").0
        #expect(out.state == .notLoggedIn && out.note == "还没登录：在终端里运行 claude auth login")
        let (old, oldFile) = try await claude(FakeTool(help: FakeTool.claudeHelp.replacingOccurrences(of: "--safe-mode", with: "--safe")), named: "旧")
        #expect(old.state == .tooOld && old.note == "版本太旧：在终端里运行 claude update" && old.version == "2.1.336")
        #expect(FakeTool.ran(oldFile) == ["--version", "--help"], "版本太旧就不再查登录")
        let broken = try await claude(FakeTool(version: "", versionExit: 1), named: "坏").0
        #expect(broken.state == .broken && broken.note == "运行不了：问不出版本" && broken.version == nil)
        let unknown = try await claude(FakeTool(status: "Error: unknown command", statusExit: 1), named: "查不了").0
        #expect(unknown.state == .broken && unknown.note == "查不了登录状态：Error: unknown command")
        // 防：以后改了写法，把带邮箱、团队名的那一行照抄进说明、记进资料库
        let renamed = try await claude(FakeTool(status: #"{"signedIn":true,"email":"someone@example.com","orgName":"某某的团队"}"#), named: "改了写法").0
        #expect(renamed.state == .broken && renamed.note == "查不了登录状态：回的话里没有登没登录")
        let mailed = try await claude(FakeTool(status: "Logged in as someone@example.com (Claude Max)", statusExit: 1), named: "带邮箱").0
        #expect(mailed.note == "查不了登录状态：Logged in as （邮箱） (Claude Max)")
        let (fake, fakeFile) = try await claude(FakeTool(version: "9.9.9"), named: "冒名")
        #expect(fake.state == .notOfficial && fake.note == "不是官方原版：签名对不上，himind 不用它" && fake.version == nil)
        #expect(FakeTool.ran(fakeFile).isEmpty, "不是原版的一回都不跑")
    }

    @Test("agy：每一条都套沙箱（规则照它自己和主目录写）；列得出模型是登录了，让先登录的是没登录，别的是查不了") func agyStates() async throws {
        defer { try? FileManager.default.removeItem(at: folder) }
        let file = try FakeTool(version: "1.5.23").write(to: folder.appending(path: "agy"))
        let calls = Calls()
        func agy(models: ProgramRun.Output) async -> AIModelAPI.LocalTool {
            await check { program, arguments, _, _, _ in
                await calls.add(program, arguments)
                return arguments.last == "--version" ? .init(status: 0, out: "1.5.23\n", err: "") : models
            }.check(LocalToolCatalog.antigravity, file, in: folder)
        }
        let ready = await agy(models: .init(status: 0, out: "gemini-4-neon\tGemini 4 Neon\n", err: ""))
        #expect(ready.state == .ready && ready.note == "用你登录的 Google 账号" && ready.version == "1.5.23")
        let sandboxed = ["-p", LocalToolSandbox.profile(program: file, home: home, work: folder), file.path]
        #expect(await calls.all == [.init(program: LocalToolSandbox.launcher, arguments: sandboxed + ["--version"]),
                                    .init(program: LocalToolSandbox.launcher, arguments: sandboxed + ["models"])], "防：有一条没套沙箱，agy 自己升级")
        let out = await agy(models: .init(status: 1, out: "", err: "Please sign in to view available models. Launch the CLI without arguments to sign in.\n"))
        #expect(out.state == .notLoggedIn && out.note == "还没登录：在终端里运行 agy 登录")
        let broken = await agy(models: .init(status: nil, out: "", err: ""))
        #expect(broken.state == .broken && broken.note == "查不了登录状态：没有回话（超时或者没跑起来）")
    }

    @Test("沙箱真跑（用系统自带的程序）：写不了文件，读不到主目录里、主目录外的文件和偏好设置，列不了文件夹，只读得到 agy 要的状态文件，跑不了别的程序")
    func sandboxBlocks() async throws {
        defer { try? FileManager.default.removeItem(at: folder) }
        let state = home.appending(path: LocalToolSandbox.stateFiles[0])
        try FileManager.default.createDirectory(at: state.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data("abc".utf8).write(to: state)
        try Data("私人的".utf8).write(to: home.appending(path: "笔记.txt"))
        // 后台别的临时文件（视频帧、原图、转文字的录音）和这一回的工作目录都在临时文件夹里：只读得到工作目录
        let work = folder.appending(path: "work")
        try FileManager.default.createDirectory(at: work, withIntermediateDirectories: true)
        try Data("工作目录".utf8).write(to: work.appending(path: "在这.txt"))
        try Data("别的临时文件".utf8).write(to: folder.appending(path: "视频帧.txt"))
        func boxed(_ program: String, _ arguments: [String]) async -> ProgramRun.Output {
            await ProgramRun.run(LocalToolSandbox.launcher, LocalToolSandbox.arguments(URL(filePath: program), arguments, home: home, work: work),
                                 environment: [:], in: work, timeout: .seconds(20))
        }
        let scratch = await boxed("/bin/cat", [folder.appending(path: "视频帧.txt").path])
        #expect(scratch.status != 0 && !scratch.out.contains("别的临时文件"), "防：沙箱里的 agy 读得到 himind 别的临时文件")
        #expect(await boxed("/bin/cat", [work.appending(path: "在这.txt").path]).out == "工作目录")
        let wrote = await boxed("/usr/bin/touch", [folder.appending(path: "写进来.txt").path])
        #expect(wrote.status != 0 && !FileManager.default.fileExists(atPath: folder.appending(path: "写进来.txt").path))
        let secret = await boxed("/bin/cat", [home.appending(path: "笔记.txt").path])
        #expect(secret.status != 0 && !secret.out.contains("私人的"))
        #expect(await boxed("/bin/cat", [state.path]) == .init(status: 0, out: "abc", err: ""))
        let other = await boxed("/bin/sh", ["-c", "/bin/echo 跑起来了"])
        #expect(!other.out.contains("跑起来了"))
        // 技能文件夹里指到主目录外的链接（用户装在 /opt/homebrew、/Applications 里的技能）：列得出来就读得到，所以文件夹一律不许列
        let skills = home.appending(path: ".gemini/skills")
        try FileManager.default.createDirectory(at: skills, withIntermediateDirectories: true)
        try FileManager.default.createSymbolicLink(at: skills.appending(path: "外面的技能"), withDestinationURL: URL(filePath: "/usr/share"))
        let listed = await boxed("/bin/ls", [skills.path])
        #expect(listed.status != 0 && !listed.out.contains("外面的技能") && listed.err.contains("Operation not permitted"),
                "防：agy 列得出技能文件夹，顺着链接把用户装在主目录外的技能带进去（要的是被沙箱拒绝，不是跑超时）")
        // 读一律挡、只许 agy 要的（待定第 108 张）：主目录外的文件（拿人人都有的 /etc/hosts 代替 /Applications、/opt/homebrew 里的配置）、
        // 偏好设置读不到；名字固定的状态文件换成链接、指到主目录外，也读不到
        let outside = await boxed("/bin/cat", ["/etc/hosts"])
        #expect(outside.status != 0 && !outside.out.contains("localhost"), "防：沙箱只挡几处、别的都许，主目录外装的配置读得到")
        let preferences = home.appending(path: "Library/Preferences")
        try FileManager.default.createDirectory(at: preferences, withIntermediateDirectories: true)
        try Data("偏好".utf8).write(to: preferences.appending(path: "com.example.app.plist"))
        let preferred = await boxed("/bin/cat", [preferences.appending(path: "com.example.app.plist").path])
        #expect(preferred.status != 0 && !preferred.out.contains("偏好"), "防：别的应用的偏好设置 agy 读得到")
        let linked = home.appending(path: LocalToolSandbox.stateFiles[1])
        try FileManager.default.createDirectory(at: linked.deletingLastPathComponent(), withIntermediateDirectories: true)
        try FileManager.default.createSymbolicLink(at: linked, withDestinationURL: URL(filePath: "/etc/hosts"))
        let followed = await boxed("/bin/cat", [linked.path])
        #expect(followed.status != 0 && !followed.out.contains("localhost"), "防：名字固定的文件换成指到外面的链接，顺着读进去")
    }

    @Test("官方签名（真核对）：苹果签的系统程序认得；换一个开发者、改过一个字节、没签名的都不认") func signatures() throws {
        defer { try? FileManager.default.removeItem(at: folder) }
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let copy = folder.appending(path: "ls")
        try FileManager.default.copyItem(at: URL(filePath: "/bin/ls"), to: copy)
        #expect(CodeSignature.satisfies(copy, "anchor apple"))
        #expect(!CodeSignature.satisfies(copy, CodeSignature.requirement(team: LocalToolCatalog.claude.team)))
        let script = try FakeTool().write(to: folder.appending(path: "claude"))
        #expect(!CodeSignature.satisfies(script, "anchor apple"))
        let handle = try FileHandle(forWritingTo: copy)
        try handle.seekToEnd()
        try handle.write(contentsOf: Data([0]))
        try handle.close()
        #expect(!CodeSignature.satisfies(copy, "anchor apple"))
    }

    @Test("跑命令：两路输出分开拿；到点没跑完停掉、算没回话；起不来的也是没回话") func runs() async throws {
        defer { try? FileManager.default.removeItem(at: folder) }
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let both = await ProgramRun.run(URL(filePath: "/bin/sh"), ["-c", "echo 说; echo 错 >&2; exit 3"], environment: [:], in: folder, timeout: .seconds(20))
        #expect(both == .init(status: 3, out: "说\n", err: "错\n"))
        let start = ContinuousClock.now
        let slow = await ProgramRun.run(URL(filePath: "/bin/sleep"), ["30"], environment: [:], in: folder, timeout: .milliseconds(300))
        #expect(slow.status == nil && ContinuousClock.now - start < .seconds(10))
        let missing = await ProgramRun.run(URL(filePath: "/没有/这个程序"), [], environment: [:], in: folder, timeout: .seconds(5))
        #expect(missing.status == nil)
        // 到点停掉时它起的子进程一起停：子进程不理会「停」（交互式 zsh、卡住的命令），不能留在后台；秒数是这一回独有的，好认
        let marker = "sleep 3\(Int.random(in: 10000...99999)).5"
        let parent = await ProgramRun.run(URL(filePath: "/bin/sh"), ["-c", "(trap '' TERM; exec /bin/\(marker)) & wait"], environment: [:], in: folder,
                                          timeout: .milliseconds(300))
        let left = await ProgramRun.run(URL(filePath: "/usr/bin/pgrep"), ["-f", marker], environment: [:], in: folder, timeout: .seconds(5))
        #expect(parent.status == nil && left.out.isEmpty, "防：子进程留在后台接着跑")
        // 没拦住时收拾：它不理会「停」，要强行停
        _ = await ProgramRun.run(URL(filePath: "/usr/bin/pkill"), ["-9", "-f", marker], environment: [:], in: folder, timeout: .seconds(5))
    }

    @Test("逐行听（问本机 AI 时用）：一行分几次到也拼成整行，一次到几行都分开，空行照样交，最后没换行的那一截也交过去，听过的不攒进 out")
    func listens() async throws {
        defer { try? FileManager.default.removeItem(at: folder) }
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let heard = OSAllocatedUnfairLock(initialState: [String]())
        let script = "printf 'ab'; sleep 0.2; printf 'c\\nde\\n\\nf'; sleep 0.2; printf 'g\\nh'"
        let output = await ProgramRun.run(URL(filePath: "/bin/sh"), ["-c", script], environment: [:], in: folder, patience: .init(first: .seconds(20)),
                                          lines: { line in heard.withLock { $0.append(line) }; return .nothing })
        #expect(heard.withLock { $0 } == ["abc", "de", "", "fg", "h"], "防：只找新来的那一截以后，跨两次到的行、一次到的几行、最后一截拼错或丢了")
        #expect(output.status == 0 && output.out.isEmpty)
    }

    @Test("挑哪个：能用的先于用不了的，同样的挑版本新的；帮助里的开关要整个对上；版本号从说的话里认") func picks() {
        func tool(_ state: AIModelAPI.LocalToolState, _ version: String?) -> AIModelAPI.LocalTool {
            .init(id: "claude", name: "Claude Code", state: state, note: "", version: version, path: "/\(state)/\(version ?? "")")
        }
        let tools = [tool(.notOfficial, "9.9.9"), tool(.ready, "2.1.9"), tool(.ready, "2.1.336"), tool(.notLoggedIn, "3.0.0"), tool(.ready, nil)]
        #expect(tools.min(by: LocalToolSearch.better) == tool(.ready, "2.1.336"))
        #expect(LocalToolSearch.newer("1.5.23", than: "1.5.9") && !LocalToolSearch.newer("1.5.9", than: "1.5.23") && LocalToolSearch.newer("1.0", than: nil))
        #expect(LocalToolCheck.mentions("  --tools <x>", "--tools") && LocalToolCheck.mentions("--tools,", "--tools"))
        #expect(!LocalToolCheck.mentions("--toolsets", "--tools") && !LocalToolCheck.mentions("--tools-x", "--tools"))
        #expect(LocalToolCheck.version(in: "2.1.336 (Claude Code)") == "2.1.336" && LocalToolCheck.version(in: "agy 1.5.23\n") == "1.5.23")
        #expect(LocalToolCheck.version(in: "Error") == nil)
    }
}

/// 记下跑了哪几条
private actor Calls {
    struct Call: Equatable {
        let program: URL
        let arguments: [String]
    }

    private(set) var all: [Call] = []

    func add(_ program: URL, _ arguments: [String]) {
        all.append(Call(program: program, arguments: arguments))
    }
}
