import Foundation
import Shared
import Synchronization
import Testing
@testable import Agent

// 问本机 AI 工具一句（本机 AI 工具第 04 张）：用假的 claude（Support/FakeClaude）跑真的 ProgramRun，看交过去的参数、环境、文件夹、标准输入，
// 回来的话和出错的说法，卡住了停不停得干净，同时问两句是不是一句一句来。签名核对换成假的（真核对另有 LocalToolCheckTests）。
@Suite struct LocalAskTests {
    let folder = TestTemp.root.appending(path: "himind-ask-\(UUID().uuidString)")

    final class Count: @unchecked Sendable {
        private let lock = NSLock()
        private var value = 0
        func add() { lock.withLock { value += 1 } }
        var now: Int { lock.withLock { value } }
    }

    static func tool(_ file: URL, _ state: AIModelAPI.LocalToolState = .ready, note: String = "用你的 Claude 订阅") -> AIModelAPI.LocalTool {
        AIModelAPI.LocalTool(id: "claude", name: "Claude Code", state: state, note: note, version: "2.1.336", path: file.path)
    }

    func asker(_ fake: FakeClaude, limits: LocalAsk.Limits = .init(), verify: @escaping LocalAsk.Verify = { _, _ in true },
               stored: AIModelAPI.LocalTool? = nil) -> any AIAsker {
        let tool = stored ?? Self.tool(fake.file)
        let ask = LocalAsk(stored: { _ in tool }, verify: verify, home: URL(filePath: "/Users/someone"), limits: limits)
        return ask.askers("claude", .init())!
    }

    static let messages: [AIClient.Message] = [.init(role: "system", content: "把下面的话译成中文。推文：秘密原文"), .init(role: "user", content: "Hello there")]

    @Test("问一句：开关是第 01 张那一组；问的话只走标准输入，系统提示写进文件，都不在参数里；环境只有白名单加三个；在只有自己能进的文件夹里跑，用完删掉")
    func asks() async throws {
        defer { try? FileManager.default.removeItem(at: folder) }
        let fake = try FakeClaude(in: folder, reply: FakeClaude.answer("你好"))
        #expect(try await asker(fake).ask(Self.messages).get() == "你好")
        // 翻译一段段显示：它写一截听一截
        let heard = Mutex<[String]>([])
        #expect(try await asker(fake).ask(Self.messages, heard: { piece in heard.withLock { $0.append(piece) } }).get() == "你好")
        #expect(heard.withLock { $0 } == ["你", "好"])

        let arguments = fake.arguments
        let systemFile = try #require(arguments.firstIndex(of: "--append-system-prompt-file").map { arguments[$0 + 1] })
        #expect(arguments == ClaudePrint.arguments(systemFile: URL(filePath: systemFile)))
        #expect(!arguments.contains { $0.contains("Hello") || $0.contains("秘密原文") }, "防：问的话、推文原文出现在别的程序看得到的参数里")
        #expect(fake.read("stdin") == "Hello there")
        #expect(fake.read("system") == LocalAsk.preamble + "\n\n把下面的话译成中文。推文：秘密原文")
        let environment = fake.environment
        #expect(Set(environment.keys).subtracting(["PWD", "SHLVL", "_", "OLDPWD"])
                == ["HOME", "USER", "LANG", "PATH", "TMPDIR", "CLAUDE_CODE_DISABLE_CLAUDE_MDS", "CLAUDE_CODE_DISABLE_AUTO_MEMORY",
                    "CLAUDE_CODE_SKIP_PROMPT_HISTORY"], "防：带上密钥、代理、动态库注入")
        // 两个分开比、把值印出来：在 Linux 上偶发过一回用户名对不上，合在一句里看不出取到的是什么（2026-12-23）
        let user = environment["USER"]
        #expect(user == NSUserName(), "防：少了用户名，Claude Code 当成没登录（带的是「\(user ?? "没有")」，这会儿取到的是「\(NSUserName())」）")
        #expect(environment["HOME"] == "/Users/someone")
        let work = fake.read("pwd").trimmingCharacters(in: .newlines)
        #expect(fake.read("mode").trimmingCharacters(in: .newlines) == "700", "防：别的用户进得去这一回的文件夹")
        #expect(environment["TMPDIR"]?.hasSuffix("/" + URL(filePath: work).lastPathComponent + "/tmp") == true, "临时文件也落在这一回的文件夹里")
        #expect(work.contains("himind-后台-\(ProcessInfo.processInfo.processIdentifier)-问本机AI"), "防：后台被强行结束后下回启动认不出来、删不掉")
        #expect(!FileManager.default.fileExists(atPath: work), "防：用完不删，系统提示里的推文原文留在临时文件夹")
    }

    @Test("要上网的一问：只多开搜索、看网页两样，别的开关一个不变；它搜了什么、打开了哪几页照先后带回来。平常的一问照旧不上网") func online() async throws {
        defer { try? FileManager.default.removeItem(at: folder) }
        func using(_ tool: String, _ input: String) -> String {
            #"{"type":"assistant","message":{"role":"assistant","content":[{"type":"tool_use","id":"t1","name":"\#(tool)","input":\#(input)}]}}"#
        }
        let back = #"{"type":"user","message":{"role":"user","content":[{"type":"tool_result","tool_use_id":"t1","content":"……"}]}}"#
        let steps = [using("WebSearch", #"{"query":"手冲 水温"}"#), back, using("WebFetch", #"{"url":"https://example.com/water","prompt":"水温"}"#), back]
        let fake = try FakeClaude(in: folder, reply: FakeClaude.lines(steps + FakeClaude.answerLines("查好了")))
        let asker = asker(fake)

        #expect(try await asker.askLong(Self.messages, web: true).get()
                == .init(text: "查好了", looked: .init(searched: ["手冲 水温"], opened: ["https://example.com/water"])))
        let online = fake.arguments, system = fake.read("system")
        #expect(system.hasPrefix(LocalAsk.preamble + "\n\n" + LocalAsk.webPreamble + "\n\n"), "防：它一边查一边说，最后只回一句「查完了」")

        #expect(try await asker.askLong(Self.messages, web: false).get() == .init(text: "查好了"), "防：没让它上网的一问，也当成查过")
        // 系统提示那份文件每回换一个文件夹，不比
        let plain = fake.arguments, differs = zip(online, plain).filter { $0 != $1 && !$0.hasSuffix("himind-system.txt") }
        #expect(online.count == plain.count && differs.map(\.0) == ["WebSearch,WebFetch", "WebSearch,WebFetch"] && differs.map(\.1) == ["", ""],
                "防：上网时顺手把读写文件、跑命令也放开了：\(differs)")
    }

    @Test("它报的折合多少钱、这一周的额度用到几成，跟着回话带回来；没报、报得离谱的当没有") func plan() async throws {
        defer { try? FileManager.default.removeItem(at: folder) }
        func result(_ cost: String) -> String {
            #"{"type":"result","subtype":"success","is_error":false,"result":"好","num_turns":1,"total_cost_usd":\#(cost)}"#
        }
        func limit(_ used: String) -> String {
            #"{"type":"rate_limit_event","rate_limit_info":{"status":"allowed","unifiedWindows":{"five_hour":{"utilization":0.5,"resetsAt":1796000000},"#
                + #""seven_day":{"utilization":\#(used),"resetsAt":1796400000}}}}"#
        }
        let week = AIClient.Reply.Plan.Week(used: 0.25, resets: Date(timeIntervalSince1970: 1_796_400_000))
        let cases: [([String], AIClient.Reply.Plan?)] = [([limit("0.25"), result("0.1234567")], .init(worth: 123_457, week: week)),
                                                         ([limit("0.25"), result("null")], .init(week: week)), ([result("0.02")], .init(worth: 20_000)),
                                                         ([limit("25"), result("1e30")], nil)]
        for (index, (lines, expected)) in cases.enumerated() {
            let fake = try FakeClaude(in: folder.appending(path: String(index)), reply: FakeClaude.lines(lines))
            #expect(try await asker(fake).askLong(Self.messages, web: false).get() == .init(text: "好", plan: expected), "\(lines)")
        }
    }

    @Test("出错说成人话：没登录、订阅用量到上限（写恢复时间）、用密钥的额度用完、模型不存在、输入太长、网络断了、版本太旧、它自己报的、异常退出、没回内容")
    func failures() async throws {
        defer { try? FileManager.default.removeItem(at: folder) }
        let rejected = #"{"type":"rate_limit_event","rate_limit_info":{"status":"rejected","resetsAt":1796000000,"rateLimitType":"five_hour"}}"#
        let cases: [(String, String, String)] = [
            ("没登录", FakeClaude.failure("Not logged in · Please run /login", error: "authentication_failed"),
             "Claude Code 未登录或登录已过期，请在终端中运行 claude auth login"),
            ("只认得出种类的没登录", FakeClaude.failure("Session ended.", error: "authentication_failed"),
             "Claude Code 未登录或登录已过期，请在终端中运行 claude auth login"),
            ("额度", FakeClaude.failure("You've hit your limit · resets 3pm", error: "rate_limit", extra: [rejected]), "Claude 订阅的用量已达上限，将于"),
            ("老说法的额度", FakeClaude.failure("Claude AI usage limit reached|1796000000"), "Claude 订阅的用量已达上限，将于"),
            ("模型", FakeClaude.failure("There's an issue with the selected model (x). It may not exist or you may not have access to it. "
                                      + "Run --model to pick a different model.", error: "model_not_found"), "Claude Code 中没有所选模型，或无权使用此模型"),
            ("输入太长", FakeClaude.failure("Prompt is too long", error: "invalid_request"), "内容过长，超出了 Claude 单次能处理的长度"),
            ("回得太长", FakeClaude.failure("Claude's response exceeded the 32000 output token maximum.", error: "max_output_tokens"),
             "回复过长，超出了 Claude Code 单次回复的上限"),
            ("用密钥的额度", FakeClaude.failure("Credit balance is too low", error: "billing_error"), "Claude 账户的额度已用完"),
            ("网络", FakeClaude.failure("API Error: Connection error."), "无法连接 Claude，请检查网络"),
            ("太忙", FakeClaude.failure("API Error: Overloaded", error: "overloaded"), "Claude Code 的服务暂时繁忙或出错，请稍后重试"),
            ("服务出错", FakeClaude.failure("API Error: 500 Internal server error", error: "server_error"), "Claude Code 的服务暂时繁忙或出错，请稍后重试"),
            ("版本太旧", "echo \"error: unknown option '--safe-mode'\" >&2; exit 1", "Claude Code 版本过旧，请在终端中运行 claude update"),
            ("它自己报的", FakeClaude.failure("Something odd happened.\\nMore lines"), "Claude Code 报错：Something odd happened."),
            ("异常退出", "echo boom >&2; exit 2", "Claude Code 异常退出（退出码 2）：boom"),
            ("没回内容", FakeClaude.answer(""), "Claude Code 未返回内容"),
        ]
        for (name, reply, expected) in cases {
            let fake = try FakeClaude(in: folder.appending(path: name), reply: reply)
            let answer = await asker(fake).ask(Self.messages)
            let message = answer.failureMessage
            #expect(message?.hasPrefix(expected) == true, "\(name)：\(message ?? "成了")")
            // 太长的两样归「短一点就行」，拆的时候对半分开再问
            if name == "输入太长" || name == "回得太长", case .failure(let failure) = answer { #expect(failure.reach == .shorter, "\(name)") }
            // 它自己已经再问过十回了：算暂时的，排着队的过一会儿再来
            if name == "太忙" || name == "服务出错", case .failure(let failure) = answer { #expect(failure.temporary == .server, "\(name)") }
        }
        let quota = try FakeClaude(in: folder.appending(path: "额度2"), reply: FakeClaude.failure("x", error: "rate_limit", extra: [rejected]))
        let format = DateFormatter()
        format.locale = Locale(identifier: "zh_CN")
        format.dateFormat = "M 月 d 日 HH:mm"
        let resets = format.string(from: Date(timeIntervalSince1970: 1796000000))
        #expect(await asker(quota).ask(Self.messages).failureMessage == "Claude 订阅的用量已达上限，将于 \(resets) 恢复")
    }

    @Test("卡住了停：起步没出字、出字以后没新字，各说各的；停的时候它和它起的进程整棵停掉，不留在后台")
    func stalls() async throws {
        defer { try? FileManager.default.removeItem(at: folder) }
        let marker = "sleep 3\(Int.random(in: 10000...99999)).5"
        let hang = try FakeClaude(in: folder.appending(path: "不出字"), reply: "(trap '' TERM; exec /bin/\(marker)) & trap '' TERM; wait; wait")
        let short = LocalAsk.Limits(patience: .init(first: .seconds(1), quiet: .seconds(1), grace: .milliseconds(300)))
        let start = ContinuousClock.now
        #expect(await asker(hang, limits: short).ask(Self.messages).failureMessage == "Claude Code 响应超时：1 秒内未开始回复，已停止")
        #expect(ContinuousClock.now - start < Patience.limit)
        let left = await ProgramRunTests.left(marker)
        #expect(left.isEmpty, "防：它和它起的进程不理会「停」，留在后台接着跑：\(left)")

        let stall = try FakeClaude(in: folder.appending(path: "出字后停住"), reply: "echo '\(FakeClaude.delta("一"))'; exec /bin/sleep \(Patience.stuck)")
        let patient = LocalAsk.Limits(patience: .init(first: Patience.limit, quiet: .seconds(1), grace: .milliseconds(300)))
        let stalled = ContinuousClock.now
        #expect(await asker(stall, limits: patient).ask(Self.messages).failureMessage == "Claude Code 响应超时：1 秒内没有新的回复，已停止")
        #expect(ContinuousClock.now - stalled < Patience.limit, "防：出了字以后睡到起步的时限才看，晚停二十分钟")

        // 每隔时限的四成出一个字，一共出 2.4 倍时限那么久。机器忙时两个字之间也会隔过 1 秒：没过就把时限和间隔一起放长再来
        let cut = await Patience.stretching { times in
            do {
                let steady = try FakeClaude(in: folder.appending(path: "一直出字-\(times)"), reply: "for i in 1 2 3 4 5 6; do echo '\(FakeClaude.delta("字"))'; "
                                            + "sleep \(0.4 * times); done; " + FakeClaude.answer("好"))
                let limits = LocalAsk.Limits(patience: .init(first: Patience.limit, quiet: .seconds(times), grace: .milliseconds(300)))
                let said = try await asker(steady, limits: limits).ask(Self.messages).get()
                return said == "好" ? nil : said
            } catch { return "\(error)" }
        }
        #expect(cut == nil, "防：长输出一直在出字，总时间超过 quiet 也被误停")

        let long = try FakeClaude(in: folder.appending(path: "太长"), reply: FakeClaude.answer("一二三四五六七八九十"))
        let small = LocalAsk.Limits(maxText: 5)
        // 没过时印出实际回的是什么、用了多久（待定第 110 张：2026-12-04 #360 的 CI 偶发没过，当时只印了期望的那句）
        let longStart = ContinuousClock.now
        let tooLong = await asker(long, limits: small).ask(Self.messages)
        #expect(tooLong.failureMessage == "回复过长，超出了 Claude Code 单次回复的上限", "实际：\(tooLong)，用了 \(ContinuousClock.now - longStart)")

        // 一行一直不换行，攒过 16 MB：停掉，也算回复过长（不说成没能启动），不等到起步时限
        let endless = try FakeClaude(in: folder.appending(path: "不换行"),
                                     reply: "head -c \(ProgramRun.maxLine + 1024) /dev/zero | tr '\\0' a; sleep \(Patience.stuck)")
        let flooded = ContinuousClock.now
        let flood = await asker(endless, limits: patient).ask(Self.messages).failureMessage
        #expect(flood == "回复过长，超出了 Claude Code 单次回复的上限", "防：一行太长被停掉，说成无法启动")
        #expect(ContinuousClock.now - flooded < Patience.limit, "防：一行太长不停，等到起步的时限")
    }

    @Test("同一个工具同时只跑一件事：两句一起问，一句跑完才跑下一句")
    func oneAtATime() async throws {
        defer { try? FileManager.default.removeItem(at: folder) }
        let fake = try FakeClaude(in: folder, reply: "sleep 0.5; " + FakeClaude.answer("好"))
        let ask = LocalAsk(stored: { _ in Self.tool(fake.file) }, verify: { _, _ in true }, home: URL(filePath: "/Users/someone"))
        let asker = try #require(ask.askers("claude", .init()))
        async let first = asker.ask(Self.messages)
        async let second = asker.ask(Self.messages)
        let (one, two) = await (first, second)
        #expect(try one.get() == "好" && two.get() == "好")
        #expect(fake.read("turns") == "start\nend\nstart\nend\n", "防：两句一起跑，同一个账号同时开两个会话")

        // 排着队时程序被换了（比如它自己升级）：轮到了才核对，换成不是官方的就不跑
        let go = folder.appending(path: "放行")
        let swapped = try FakeClaude(in: folder.appending(path: "换"), reply: "while [ ! -e '\(go.path)' ]; do sleep 0.05; done; " + FakeClaude.answer("好"))
        let checking = LocalAsk(stored: { _ in Self.tool(swapped.file) }, verify: { file, _ in
            !((try? String(contentsOf: file, encoding: .utf8)) ?? "").contains("冒名")
        }, home: URL(filePath: "/Users/someone"))
        let queued = try #require(checking.askers("claude", .init()))
        async let running = queued.ask(Self.messages)
        for _ in Patience() { if swapped.read("turns") == "start\n" { break }; try await Task.sleep(for: .milliseconds(20)) }
        async let waiting = queued.ask(Self.messages)
        for _ in Patience() { if await checking.turns["claude"]?.queued == 1 { break }; try await Task.sleep(for: .milliseconds(20)) }
        #expect(swapped.read("turns") == "start\n", "检查自己的准备：头一句在跑")
        #expect(await checking.turns["claude"]?.queued == 1, "检查自己的准备：第二句排着")
        let handle = try FileHandle(forWritingTo: swapped.file)
        try handle.seekToEnd()
        try handle.write(contentsOf: Data("\n# 冒名\n".utf8))
        try handle.close()
        try Data().write(to: go)
        let (done, later) = await (running, waiting)
        #expect(try done.get() == "好")
        #expect(later.failureMessage == "此 Claude Code 不是官方版本，himind 不会使用", "防：排队前核对过，轮到时已经换成别的程序照样跑")
    }

    @Test("找不到了、用不了、不是官方原版：分配照样有问法，问的时候说清；同一个文件只核对一回签名，换了文件再核对；没接上的编号不认")
    func unusable() async throws {
        defer { try? FileManager.default.removeItem(at: folder) }
        let fake = try FakeClaude(in: folder, reply: FakeClaude.answer("好"))
        let gone = LocalAsk(stored: { _ in nil }, verify: { _, _ in true }, home: URL(filePath: "/Users/someone"))
        #expect(await gone.askers("claude", .init())?.ask(Self.messages).failureMessage == "找不到 Claude Code，可能已卸载或移动", "防：卸掉以后分配丢了")
        #expect(await gone.askers("agy", .init())?.ask(Self.messages).failureMessage == "找不到 Antigravity，可能已卸载或移动")
        #expect(gone.askers("codex", .init()) == nil && gone.askers("m0123abcd", .init()) == nil)
        let moved = Self.tool(folder.appending(path: "挪走了"))
        #expect(await asker(fake, stored: moved).ask(Self.messages).failureMessage == "找不到 Claude Code，可能已卸载或移动")
        let unreadable = LocalAsk(stored: { _ in throw CocoaError(.fileReadCorruptFile) }, verify: { _, _ in true }, home: URL(filePath: "/Users/someone"))
        #expect(await unreadable.askers("claude", .init())?.ask(Self.messages).failureMessage?.hasPrefix("无法读取本机 AI 工具的记录") == true,
                "防：读不了资料库说成卸载了")
        #expect(fake.arguments.isEmpty, "防：找不到的照样跑起来")
        let signedOut = Self.tool(fake.file, .notLoggedIn, note: "还没登录：在终端里运行 claude auth login")
        #expect(try await asker(fake, stored: signedOut).ask(Self.messages).get() == "好", "防：上回找的时候没登录，登录以后不重新找就一直用不了")

        let checked = Count()
        let ask = LocalAsk(stored: { _ in Self.tool(fake.file) }, verify: { _, requirement in
            checked.add()
            return requirement == CodeSignature.requirement(team: LocalToolCatalog.claude.team)
        }, home: URL(filePath: "/Users/someone"))
        for _ in 0..<2 { #expect(try await ask.askers("claude", .init())!.ask(Self.messages).get() == "好") }
        #expect(checked.now == 1, "同一个文件没动过不重算")
        let handle = try FileHandle(forWritingTo: fake.file)
        try handle.seekToEnd()
        try handle.write(contentsOf: Data("\n# 换了\n".utf8))
        try handle.close()
        _ = await ask.askers("claude", .init())!.ask(Self.messages)
        #expect(checked.now == 2, "防：找到以后被换成别的程序照样跑")
        // 原地改一个字节、大小不变，再把改动时间原样拨回去（精确到纳秒）：属性改动时间改不回去，照样认得出
        var before = stat()
        #expect(stat(fake.file.path, &before) == 0)
        let writer = try FileHandle(forWritingTo: fake.file)
        try writer.seek(toOffset: UInt64(before.st_size - 2))
        try writer.write(contentsOf: Data("X".utf8))
        try writer.close()
        var times = [before.st_mtimespec, before.st_mtimespec]  // 头一个是读取时间，拨成几点都行
        #expect(utimensat(AT_FDCWD, fake.file.path, &times, 0) == 0)
        var after = stat()
        #expect(stat(fake.file.path, &after) == 0)
        #expect(after.st_ino == before.st_ino && after.st_size == before.st_size && after.st_mtimespec.tv_sec == before.st_mtimespec.tv_sec
                && after.st_mtimespec.tv_nsec == before.st_mtimespec.tv_nsec, "检查自己：只有属性改动时间变了")
        _ = await ask.askers("claude", .init())!.ask(Self.messages)
        #expect(checked.now == 3, "防：原地改了再拨回改动时间，当成没动过不核对")
        let impostor = LocalAsk(stored: { _ in Self.tool(fake.file) }, verify: { _, _ in false }, home: URL(filePath: "/Users/someone"))
        try? FileManager.default.removeItem(atPath: fake.file.path + ".args")
        #expect(await impostor.askers("claude", .init())!.ask(Self.messages).failureMessage == "此 Claude Code 不是官方版本，himind 不会使用")
        #expect(fake.arguments.isEmpty, "防：不是官方的照样跑")
    }

    @Test("叫它的那件事取消了：马上停掉，它和它起的进程不留在后台，排在后面的接着轮到")
    func cancels() async throws {
        defer { try? FileManager.default.removeItem(at: folder) }
        let marker = "sleep 3\(Int.random(in: 10000...99999)).5"
        let fake = try FakeClaude(in: folder, reply: "(exec /bin/\(marker)) & wait")
        // 起步的时限比下面核对的长：取消不管用的话要等到那时才停
        let limits = LocalAsk.Limits(patience: .init(first: .seconds(Patience.stuck), grace: .milliseconds(300)))
        let ask = LocalAsk(stored: { _ in Self.tool(fake.file) }, verify: { _, _ in true }, home: URL(filePath: "/Users/someone"), limits: limits)
        let asker = try #require(ask.askers("claude", .init()))
        let start = ContinuousClock.now
        let first = Task { await asker.ask(Self.messages) }
        let second = Task { await asker.ask(Self.messages) }
        try await Task.sleep(for: .milliseconds(800))
        first.cancel()
        second.cancel()
        let (one, two) = (await first.value, await second.value)
        #expect(one.failureMessage == "已取消" && two.failureMessage == "已取消")
        #expect(ContinuousClock.now - start < Patience.limit, "防：取消了它还跑二十分钟、占着队")
        let left = await ProgramRunTests.left(marker)
        #expect(left.isEmpty, "防：取消以后它起的进程留在后台：\(left)")
    }

    @Test("回得太长、这边说够了时它已经交完退出（停不着它，结果那一行照样读到）：还是说回复过长，不把超过上限的回答当正常回答收下（待定第 110 张）")
    func tooLongAfterExit() throws {
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let exchange = try ClaudePrint.Exchange(system: "系统提示", question: "问的话", model: nil, folder: folder, maxText: 5)
        for line in FakeClaude.answerLines("一二三四五六七八九十") { _ = exchange.hear(line) }
        // 它自己退出、退出码 0，这边没停着它
        let reply = exchange.finish(ProgramRun.Output(status: 0, out: "", err: ""))
        #expect(reply.failureMessage == "回复过长，超出了 Claude Code 单次回复的上限", "实际：\(reply)")
    }

    @Test("交给它的话它没读就退了：后台不出事（管道那头关了不发 SIGPIPE）")
    func unreadInput() async {
        let output = await ProgramRun.run(URL(filePath: "/usr/bin/true"), [], environment: [:], in: URL(filePath: "/"), patience: .init(first: .seconds(20)),
                                          feed: .init(Data(repeating: 0x41, count: 4 << 20)), lines: { _ in .nothing })
        #expect(output.status == 0)
    }
}

extension Result where Failure == AIClient.Failure {
    var failureMessage: String? {
        if case .failure(let failure) = self { return failure.message }
        return nil
    }
}
