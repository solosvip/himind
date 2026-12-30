import Foundation
import Shared
import Synchronization
import Testing
@testable import Agent

/// 和本机 AI 工具开着说（助手第 02 张）：用假的 claude、agy 跑真的 ProgramRun，看是不是一个程序答到底、每句只交新说的，
/// 卡住了、闲久了、停下了程序留没留在后台，知识库的活跑着时要不要等。最后一条把四种问法都经助手说两句。
@Suite struct LocalTalkTests {
    let folder = TestTemp.root.appending(path: "himind-talk-\(UUID().uuidString)")

    private func asker(_ fake: FakeClaude, _ limits: LocalTalk.Limits = .init()) -> any AIAsker {
        let tool = LocalAskTests.tool(fake.file)
        return LocalAsk(stored: { _ in tool }, verify: { _, _ in true }, home: URL(filePath: "/Users/someone"), talkLimits: limits).askers("claude", .init())!
    }

    /// 沙箱不许跑 sh：剥掉那一层再跑（和 AgyAskTests 一样）
    private func asker(_ fake: FakeAgy, model: String? = nil) -> any AIAsker {
        let tool = AIModelAPI.LocalTool(id: "agy", name: "Antigravity", state: .ready, note: "", version: "1.5.23", path: fake.file.path)
        let ask = LocalAsk(stored: { _ in tool }, verify: { _, _ in true }, home: URL(filePath: "/Users/someone")) {
            await ProgramRun.run(URL(filePath: $1[2]), Array($1.dropFirst(3)), environment: $2, in: $3, patience: $4, feed: $5, lines: $6)
        }
        return ask.askers("agy", .init(model: model))!
    }

    /// 交给假 claude 的几句
    private func given(_ fake: FakeClaude) -> [String?] {
        fake.read("stdin").split(separator: "\n").map { line in
            let sent = try? JSONValue.parse(Data(line.utf8))
            return sent?["type"] == .string("user") && sent?["message"]["role"] == .string("user") ? sent?["message"]["content"].string : nil
        }
    }

    private func closed(_ talk: any AITalk) async throws -> Bool {
        for _ in Patience() {
            if !talk.isOpen { return true }
            try await Task.sleep(for: .milliseconds(20))
        }
        return false
    }

    @Test("Claude Code：一个程序答到底，每句只交新说的、边写边听；开关和问一句的一样，只多一个「话一行行给」；关了以后程序退掉、文件夹删掉")
    func claude() async throws {
        defer { try? FileManager.default.removeItem(at: folder) }
        let fake = try FakeClaude(in: folder, talking: [FakeClaude.answerLines("记下了"), FakeClaude.answerLines("撤回了")])
        let talk = try #require(try await asker(fake).talk("只说中文")?.get())
        let heard = Mutex<[String]>([])
        #expect(try await talk.say("第一处\n第二处", heard: { piece in heard.withLock { $0.append(piece) } }).get() == "记下了")
        #expect(heard.withLock { $0 } == ["记", "下", "了"])
        #expect(try await talk.say("第二处撤回来", heard: { _ in }).get() == "撤回了")
        #expect(given(fake) == ["第一处\n第二处", "第二处撤回来"] && fake.read("turns") == "start\n", "防：每句新起一个程序，用户每句多等三四秒")
        #expect(fake.read("system") == LocalAsk.talkPreamble + "\n\n只说中文")
        let file = try #require(fake.arguments.first { $0.hasSuffix("himind-system.txt") })
        #expect(fake.arguments == ClaudePrint.arguments(systemFile: URL(filePath: file)) + ClaudePrint.talking)
        #expect(!fake.arguments.contains { $0.contains("第一处") || $0.contains("只说中文") }, "防：说的话出现在别的程序看得到的参数里")
        let work = fake.read("pwd").trimmingCharacters(in: .newlines)
        #expect(fake.read("mode").trimmingCharacters(in: .newlines) == "700" && FileManager.default.fileExists(atPath: work))
        await talk.close()
        #expect(!talk.isOpen && !FileManager.default.fileExists(atPath: work), "防：关了以后，说过的话留在临时文件夹")
        #expect(await talk.say("还在吗", heard: { _ in }).failureMessage == "Claude Code 的会话已结束")
    }

    @Test("Antigravity：在同一个会话里一句句问，换好模型才问头一句；它一动用工具就整段停掉") func antigravity() async throws {
        defer { try? FileManager.default.removeItem(at: folder) }
        let chosen = FakeAgy.say([#"{"jsonrpc":"2.0","result":{},"id":3}"#])
        let fake = try FakeAgy(in: folder, steps: [
            FakeAgy.initialized(), FakeAgy.opened, chosen, FakeAgy.say([FakeAgy.thought, FakeAgy.chunk("记下"), FakeAgy.chunk("了"), FakeAgy.done(id: 4)]),
            FakeAgy.say([FakeAgy.chunk("撤回了"), FakeAgy.done(id: 5)]), FakeAgy.say([FakeAgy.chunk("我来改文件"), FakeAgy.toolCall]),
        ])
        let talk = try #require(try await asker(fake, model: "gemini-4-neon-low").talk("只说中文")?.get())
        #expect(try await talk.say("第一处、第二处", heard: { _ in }).get() == "记下了")
        #expect(try await talk.say("第二处撤回来", heard: { _ in }).get() == "撤回了", "防：上一句的话还留着，拼进了这一句")
        #expect(fake.sent.map { $0["method"] as? String } == ["initialize", "session/new", "session/set_model", "session/prompt", "session/prompt"])
        let prompts = fake.sent.suffix(2).compactMap { $0["params"] as? [String: Any] }
        #expect(prompts.allSatisfy { $0["sessionId"] as? String == FakeAgy.session })
        let texts = prompts.map { (($0["prompt"] as? [[String: Any]])?.last?["resource"] as? [String: Any])?["text"] as? String }
        #expect(texts == ["第一处、第二处", "第二处撤回来"])
        let meta = ((fake.sent[1]["params"] as? [String: Any])?["_meta"] as? [String: Any])?["antigravity"] as? [String: Any]
        #expect((meta?["systemPrompt"] as? [String: Any])?["append"] as? String == LocalAsk.talkPreamble + "\n\n只说中文")
        #expect(await talk.say("改一下", heard: { _ in }).failureMessage == AgyAcp.reached("Antigravity").message && !talk.isOpen)
    }

    @Test("它报错、自己退了：说清楚原因，这一段就关了") func breaks() async throws {
        defer { try? FileManager.default.removeItem(at: folder) }
        let long = #"{"type":"result","subtype":"success","is_error":true,"result":"Prompt is too long","terminal_reason":"api_error"}"#
        let wordy = try FakeClaude(in: folder.appending(path: "太长"), talking: [FakeClaude.answerLines("好"), [long]])
        let talk = try #require(try await asker(wordy).talk("规矩")?.get())
        _ = await talk.say("一", heard: { _ in })
        guard case .failure(let failure) = await talk.say("二", heard: { _ in }) else {
            Issue.record("该说太长")
            return
        }
        #expect(failure.reach == .shorter && !talk.isOpen, "防：分不出是太长，不会减半再来：\(failure)")

        let quits = try FakeClaude(in: folder.appending(path: "退了"), script: "IFS= read -r line; echo boom >&2; exit 3")
        let gone = try #require(try await asker(quits).talk("规矩")?.get())
        #expect(await gone.say("一", heard: { _ in }).failureMessage == "Claude Code 异常退出（退出码 3）：boom")
        #expect(!gone.isOpen)
    }

    @Test("闲久了自己关；答不出来的到点停；用户停下的当场停。程序都不留在后台") func ends() async throws {
        defer { try? FileManager.default.removeItem(at: folder) }
        let idle = try FakeClaude(in: folder.appending(path: "闲着"), talking: [FakeClaude.answerLines("好")])
        let quiet = try #require(try await asker(idle, .init(idle: .seconds(2), look: .milliseconds(50))).talk("规矩")?.get())
        #expect(try await quiet.say("一", heard: { _ in }).get() == "好")
        #expect(try await closed(quiet), "防：闲着也一直开着，占两三百 MB")

        let marker = "sleep 3\(Int.random(in: 10000...99999)).5"
        let stuck = try FakeClaude(in: folder.appending(path: "卡住"), script: "IFS= read -r line; /bin/\(marker) & wait")
        let start = ContinuousClock.now
        let slow = try #require(try await asker(stuck, .init(first: .seconds(1), look: .milliseconds(50))).talk("规矩")?.get())
        #expect(await slow.say("一", heard: { _ in }).failureMessage == "Claude Code 响应超时：1 秒内未开始回复，已停止")

        let talk = try #require(try await asker(stuck).talk("规矩")?.get())
        let saying = Task { await talk.say("一", heard: { _ in }) }
        try await Task.sleep(for: .milliseconds(200))
        saying.cancel()
        #expect(await saying.value.failureMessage == "已取消" && !talk.isOpen)
        await talk.close()
        await slow.close()
        #expect(ContinuousClock.now - start < Patience.limit)
        let left = await ProgramRunTests.left(marker)
        #expect(left.isEmpty, "防：停下了，它起的进程还在后台跑：\(left)")
    }

    @Test("知识库整理正用着同一个工具，助手不用等它") func beside() async throws {
        defer { try? FileManager.default.removeItem(at: folder) }
        let log = folder.appending(path: "claude").path
        let script = "case \" $* \" in *\" --input-format \"*) ;; *) echo busy > '\(log).busy'; exec /bin/sleep \(Patience.stuck);; esac\n"
            + FakeClaude.talking([FakeClaude.answerLines("在")], log: log)
        let fake = try FakeClaude(in: folder, script: script), asker = asker(fake)
        let long = Task { await asker.askLong(LocalAskTests.messages) }
        for _ in Patience() {
            if fake.read("busy") == "busy\n" { break }
            try await Task.sleep(for: .milliseconds(20))
        }
        let start = ContinuousClock.now, talk = try #require(try await asker.talk("规矩")?.get())
        #expect(try await talk.say("在吗", heard: { _ in }).get() == "在")
        #expect(ContinuousClock.now - start < Patience.limit, "防：排在整理后面，等它几分钟")
        long.cancel()
        _ = await long.value
        await talk.close()
    }

    @Test("四种问法经助手说两句：接口、ChatGPT 把前一句一起带上，Claude Code、Antigravity 在同一段里只交新的") func everyRoute() async throws {
        defer { try? FileManager.default.removeItem(at: folder) }
        let one = "把第一处改成红的，第二处改成蓝的", two = "第二处撤回来", stamp = "【用户】（2026-11-10 09:00）\n"
        let claude = try FakeClaude(in: folder, talking: [FakeClaude.answerLines("好"), FakeClaude.answerLines("撤回了")])
        let agy = try FakeAgy(in: folder, steps: [FakeAgy.initialized(), FakeAgy.opened, FakeAgy.say([FakeAgy.chunk("好"), FakeAgy.done()]),
                                                  FakeAgy.say([FakeAgy.chunk("撤回了"), FakeAgy.done(id: 4)])])
        let tools = ["claude": asker(claude), "agy": asker(agy)]
        let online = try FakeAIServer.start(), openAI = try FakeOpenAI.start()
        defer { (online.stop(), openAI.stop()) }
        online.streams = .lines
        online.reply = { AssistantDesk.said(in: $0) == two ? "撤回了" : "好" }
        openAI.now = { TestAgent.now }
        openAI.reply = { .text([AssistantDesk.said(in: $0["input"].array?.last?["content"].string ?? "") == two ? "撤回了" : "好"]) }
        let agent = try await TestAgent.start(localAskers: { id, _ in tools[id] }, chatgpt: openAI.endpoints)
        defer { agent.stop() }
        let desk = AssistantDesk(agent: agent, clock: TestClock())
        let model: [String: JSONValue] = ["name": .string("假的"), "url": .string(online.base), "model": .string(FakeAIServer.model),
                                          "key": .string(FakeAIServer.key)]
        #expect(try await desk.post(AIModelAPI.models, model).status == 200)
        let page = try await desk.post(ChatGPTAPI.signIn)
        try await openAI.approve(try #require(page.body["url"].string))
        for _ in Patience() {
            if try await agent.get(ChatGPTAPI.state).body["signed_in"] == .bool(true) { break }
            try await Task.sleep(for: .milliseconds(25))
        }

        for id in [try #require(try await agent.agent.ai.list().models.first?.id), "chatgpt", "claude", "agy"] {
            try await desk.choose(id)
            _ = try await desk.post(AssistantAPI.fresh)
            #expect(try await desk.say(one).answer == "好", "\(id)")
            #expect(try await desk.say(two).answer == "撤回了", "\(id)")
        }
        let says = online.asked.last?.says ?? []
        #expect(says.prefix(3) == [AssistantScript.rules, stamp + one, "好"] && says.count == 4 && AssistantDesk.said(in: says[3]) == two, "\(says)")
        let input = openAI.asked.last?["input"].array ?? []
        #expect(input.map { $0["role"].string } == ["user", "assistant", "user"], "\(input)")
        let contents = input.map { $0["content"].string ?? "" }
        #expect(contents.prefix(2) == [stamp + one, "好"] && AssistantDesk.said(in: contents.last ?? "") == two, "\(contents)")
        #expect(openAI.asked.last?["instructions"] == .string(AssistantScript.rules))
        let told = given(claude).map { $0 ?? "" }
        #expect(told.map(AssistantDesk.said) == [one, two] && told.allSatisfy { $0.hasPrefix(stamp) }, "\(told)")
        #expect(agy.sent.count == 4 && agy.sent.map { $0["method"] as? String }.suffix(2) == ["session/prompt", "session/prompt"])
    }
}
