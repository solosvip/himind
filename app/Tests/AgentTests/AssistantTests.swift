import Foundation
import Shared
import Testing
@testable import Agent

/// 和助手说话（助手第 02 张，docs/adr/0029）：像窗口那样说，看交给模型的是什么、记下了什么。模型是假的（AssistantDesk.Listener），说的话全是编的。
/// 防：后一句接不上前一句、换了模型和重开以后忘了前面说过的、压要点时把刚说的压没了、停下和没答成的说不清楚。
@Suite struct AssistantTests {
    typealias Desk = AssistantDesk
    typealias API = AssistantAPI

    private static let two = "把第一处改成红的，第二处改成蓝的", back = "第二处撤回来"

    @Test("没有会话的模型：每句把规矩、前面说过的一起发，各是谁说的分得清；说完推送一声；点「新对话」从头开始")
    func talksOn() async throws {
        let model = Desk.Listener("甲")
        let desk = try await Desk.start(model)
        defer { desk.agent.stop() }
        #expect(try await desk.lines().isEmpty)
        let before = desk.agent.agent.library.changes.sequence, instance = desk.agent.agent.library.changes.instance
        let first = try await desk.say(Self.two)
        #expect(first.state == .done && first.said == Self.two && first.answer.hasSuffix(Self.two) && first.askedAt == TestAgent.now)
        let moved = await desk.agent.agent.library.changes.next(after: before, instance: instance, hold: .zero)
        #expect(moved.assistant == true && moved.categories == nil && moved.changed == [], "防：说一句话，窗口把分类也重新要一遍")

        desk.clock.advance(hours: 25)
        try await desk.say(Self.back)
        let sent = try #require(model.asked.last)
        #expect(sent.map(\.role) == ["system", "user", "assistant", "user"])
        #expect(sent[0].content == AssistantScript.rules)
        #expect(sent[1].content == "【用户】（2026-11-10 09:00）\n" + Self.two && sent[2].content == first.answer,
                "防：前面说过的没带上，它不知道第二处是哪一处；找到的材料只在当时那一句里带")
        #expect(sent[3].content.hasPrefix("【用户】（2026-11-11 10:00）\n" + Self.back + "\n\n<资料 "), "防：没写哪天说的，「昨天那个」对不上")
        #expect(try await desk.lines().map(\.said) == [Self.two, Self.back])

        #expect(try await desk.post(API.fresh).status == 200)
        #expect(try await desk.lines().isEmpty)
        try await desk.say("换个话题")
        #expect(model.asked.last?.count == 2, "防：点了新对话，旧的还带着")
        #expect(try desk.agent.rows("SELECT COUNT(*) FROM assistant_lines")[0][0] == .integer(3), "旧的那段收着，没有删")
        let rounds = try desk.agent.rows("SELECT model, line_id, sent > 0, got > 0, problem FROM assistant_rounds ORDER BY id")
        #expect(rounds.map { $0[0].text } == ["甲", "甲", "甲"] && rounds.allSatisfy { $0[2] == .integer(1) && $0[3] == .integer(1) && $0[4] == .null })
    }

    @Test("有会话的：开着就只交新说的；它自己断了、换了模型、后台重开，都另开一段，带上前面说过的，写清哪句是谁说的")
    func sessions() async throws {
        let one = Desk.Listener("甲", talks: true), other = Desk.Listener("乙", talks: true)
        var desk = try await Desk.start(one, other)
        try await desk.say(Self.two)
        try await desk.say(Self.back)
        #expect(one.opened.count == 1 && one.opened[0].rules == AssistantScript.rules)
        #expect(one.opened[0].said.map(Desk.said) == [Self.two, Self.back] && one.opened[0].said.allSatisfy { $0.hasPrefix("【用户】（2026-11-10 09:00）\n") },
                "防：会话开着，又把前面的带了一遍")

        /// 另开的那段，头一句里前面说过的都在、分得清是谁说的，这一句在最后
        func carries(_ talk: Desk.Talk?, _ now: String) {
            let text = talk?.said.first ?? ""
            #expect(text.contains("【用户】（2026-11-10 09:00）\n" + Self.two) && text.contains("【用户】（2026-11-10 09:00）\n" + Self.back), "\(text)")
            #expect(text.contains("【你】\n答：") && Desk.said(in: text) == now, "\(text)")
        }
        one.opened[0].cut()
        try await desk.say("第一处呢")
        #expect(one.opened.count == 2)
        carries(one.opened.last, "第一处呢")

        try await desk.choose("乙")
        try await desk.say("换了模型")
        #expect(!one.opened[1].isOpen, "防：换了模型，原来那个还开着")
        carries(other.opened.last, "换了模型")

        desk.agent.stop(keepLibrary: true)
        let again = Desk.Listener("乙", talks: true)
        desk = try await Desk.start(again, library: desk.agent.library)
        defer { desk.agent.stop() }
        try await desk.say("重开以后")
        carries(again.opened.last, "重开以后")
        #expect(try await desk.lines().count == 5)
    }

    @Test("接着说的那一问马上断了：多半是会话早就没了，另开一段再问一回；头一句就断的、说清楚了为什么的不再问")
    func dropped() async throws {
        let model = Desk.Listener("甲", talks: true)
        let desk = try await Desk.start(model)
        defer { desk.agent.stop() }
        try await desk.say(Self.two)
        // 接着说的那一句说不成，另开的那段（带着前面说过的）说得成
        model.answer = { $0.contains("前面说过的") ? .success("好") : .failure(.init(message: "异常退出", reach: .unsure)) }
        #expect(try await desk.say(Self.back).state == .done && model.opened.count == 2)

        model.answer = { _ in .failure(.init(message: "额度用完了")) }
        let spent = try await desk.say("再来")
        #expect(spent.state == .failed && spent.problem == "额度用完了" && model.opened.count == 2, "防：额度用完了还另开一段再问")
        model.answer = { _ in .failure(.init(message: "异常退出", reach: .unsure)) }
        #expect(try await desk.say("又来").state == .failed && model.opened.count == 3, "防：一直断，没完没了地另开")
        #expect(model.opened.last?.said.first?.contains("（没有答成）") == true, "没答成的那句也带着，写明没答成")
    }

    @Test("原话攒多了：答完以后把更早的压成要点，最近的原样留着；以后带的是要点加留着的几句，窗口里照样一句不少")
    func condenses() async throws {
        let model = Desk.Listener("甲")
        model.answer = { $0.contains("【接着说的】") ? .success("相机那几条不要动") : .success("好") }
        let desk = try await Desk.start(model, limits: .init(most: 100, keep: 30))
        defer { desk.agent.stop() }
        let long = "相机那几条不要动。" + String(repeating: "长", count: 60)
        try await desk.say(long)
        #expect(!model.asked.contains { $0.last?.content.contains("【接着说的】") == true }, "防：还没攒够就压")
        try await desk.say("短的一句" + String(repeating: "中", count: 40))
        let folding = try #require(model.asked.last?.last?.content)
        #expect(folding.contains("【接着说的】") && folding.contains(long) && !folding.contains("短的一句"), "只压更早的，刚说的那句留着：\(folding)")

        try await desk.say("接着")
        let sent = try #require(model.asked.last { Desk.said(in: $0.last?.content ?? "") == "接着" })
        #expect(sent[0].content.hasSuffix("记成了要点：\n相机那几条不要动") && sent.map(\.role) == ["system", "user", "assistant", "user"], "\(sent)")
        #expect(sent[1].content.contains("短的一句") && !sent.contains { $0.content.contains(long) })
        #expect(try await desk.lines().first?.said == long, "防：压过的在窗口里看不到了")
        #expect(try desk.agent.rows("SELECT COUNT(*) FROM assistant_rounds WHERE line_id IS NULL")[0][0] == .integer(1))
    }

    @Test("压过以后，开着的会话照新的另开；压没成的接着用原话，不每句都再压一回")
    func afterCondensing() async throws {
        let model = Desk.Listener("甲", talks: true)
        model.answer = { _ in .success("好") }
        let desk = try await Desk.start(model, limits: .init(most: 100, keep: 30))
        defer { desk.agent.stop() }
        let long = String(repeating: "长", count: 90)
        try await desk.say(long)
        try await desk.say("短" + String(repeating: "中", count: 20))
        #expect(model.asked.count == 1, "压要点是另问的一回，不混在会话里")
        try await desk.say("接着")
        #expect(model.opened.count == 2 && model.opened[1].said[0].contains("【更早说过的，记成了要点】\n好") && !model.opened[1].said[0].contains(long))

        // 又攒够了，这回压不成
        model.answer = { $0.contains("【接着说的】") ? .failure(.init(message: "忙", temporary: .busy)) : .success("好") }
        try await desk.say(long)
        try await desk.say("甲")
        try await desk.say("乙")
        #expect(model.asked.count == 2, "防：压不成，每说一句都白问一回")
        #expect(model.opened.count == 2 && model.opened[1].said.count == 4, "没压成的不用另开")
    }

    @Test("模型说太长了：当场压掉一半再问一回，用户只多等一会儿；压要点那一问也嫌长，就切短了分几回；真没得压了照实说")
    func tooLong() async throws {
        let model = Desk.Listener("甲"), desk = try await Desk.start(model, limits: .init(most: 4000, keep: 1000))
        defer { desk.agent.stop() }
        model.answer = { _ in .success("好") }
        for n in 1...6 { try await desk.say("第\(n)句" + String(repeating: "长", count: 500)) }
        #expect(!model.asked.contains { $0.last?.content.contains("【接着说的】") == true })
        model.answer = { $0.contains("【接着说的】") ? ($0.count > 2400 ? .failure(.init(message: "太长", reach: .shorter)) : .success("要点")) : .success("好") }
        // 头一问嫌长，压过以后的不嫌
        let once = Once()
        let folds = model.answer
        model.answer = { said in Desk.said(in: said) == "最后一句" && once.first() ? .failure(.init(message: "内容过长", reach: .shorter)) : folds(said) }
        let line = try await desk.say("最后一句")
        #expect(line.state == .done && line.answer == "好")
        let sent = try #require(model.asked.last)
        #expect(sent[0].content.contains("要点") && sent.count < 14 && sent[sent.count - 3].content.contains("第6句"), "最近的几句还是原话")
        let bites = model.asked.filter { $0.last?.content.contains("【接着说的】") == true }
        #expect(bites.count == 3 && bites[1].last?.content.contains("第1句") == true && bites[2].last?.content.contains("【原来的要点】\n要点") == true,
                "头一回嫌长，切短了分两回，后一回接着前一回的要点")

        model.answer = { _ in .failure(.init(message: "内容过长", reach: .shorter)) }
        let gone = try await desk.say("还是太长")
        #expect(gone.state == .failed && gone.problem == "内容过长")
    }

    @Test("停下：写出来的留着，下一句知道是停在哪；答到一半不收第二句；答到一半 himind 关了的，再打开写着停下")
    func stops() async throws {
        let model = Desk.Listener("甲", talks: true)
        let desk = try await Desk.start(model)
        defer { desk.agent.stop() }
        model.holding = true
        let line = try await desk.begin(Self.two)
        #expect(line.state == .running && line.answer.isEmpty)
        #expect(try await desk.written(line.id).answer == "答：", "防：写到哪了窗口看不到")
        #expect(try await desk.post(API.say, ["text": .string("插一句")]).status == 409)
        let talk = try Desk.read(try await desk.post(API.stop), API.Talk.self)
        #expect(talk.lines == [.init(id: line.id, said: Self.two, askedAt: TestAgent.now, state: .stopped, answer: "答：")])
        #expect(!model.opened[0].isOpen, "防：停下了，模型还在后面写")

        model.holding = false
        try await desk.say("接着说")
        #expect(model.opened.last?.said.first?.contains("答：\n（说到这里，用户停下了）") == true)
        #expect(try await desk.post(API.stop).status == 200, "没有在答的，停也照样回")

        try desk.agent.sql("INSERT INTO assistant_lines (talk_id, said, asked_at, state) SELECT id, '关掉那会儿说的', began_at, 'running' FROM assistant_talks")
        #expect(try await desk.lines().last?.state == .stopped, "防：再打开还写着正在答，一直转")
        try await desk.say("又说一句")
        #expect(try desk.agent.rows("SELECT COUNT(*) FROM assistant_lines WHERE state = 'running'")[0][0] == .integer(0))
    }

    @Test("收起来的几段：露头一句和哪天说的，最近说过的在前；接着哪一段说，就带上那一段的，现在这段换过去收着；说到一半换的先停下")
    func goesBack() async throws {
        let model = Desk.Listener("甲", talks: true)
        let desk = try await Desk.start(model)
        defer { desk.agent.stop() }
        func past() async throws -> [API.Closed] { try Desk.read(try await desk.agent.get(API.past), API.Past.self).talks }
        #expect(try await past().isEmpty)
        try await desk.say(Self.two)
        #expect(try await past().isEmpty, "防：正说着的这段也列进去了")
        #expect(try await desk.post(API.fresh).status == 200)
        desk.clock.advance(hours: 1)
        let long = String(repeating: "长", count: API.longestOpener + 20)
        try await desk.say(long)
        #expect(try await desk.post(API.fresh).status == 200)
        let closed = try await past()
        #expect(closed.map(\.said) == [String(long.prefix(API.longestOpener)), Self.two])
        #expect(closed.map(\.at) == [TestAgent.now.addingTimeInterval(3600), TestAgent.now])

        desk.clock.advance(hours: 1)
        model.holding = true
        let cut = try await desk.begin("说到一半的")
        let first = try #require(closed.last)
        let talk = try Desk.read(try await desk.post(API.reopen, ["id": .int(first.id)]), API.Talk.self)
        #expect(talk.lines.map(\.said) == [Self.two])
        #expect(try await desk.line(cut.id).state == .stopped, "防：换了一段，原来那句还在后面写")
        #expect(try await past().map(\.said) == ["说到一半的", String(long.prefix(API.longestOpener))])
        model.holding = false
        try await desk.say(Self.back)
        #expect(model.opened.last?.said.first?.contains(Self.two) == true, "防：回到那一段，它不记得那一段说过什么")
        #expect(try await desk.lines().map(\.said) == [Self.two, Self.back])

        #expect(try await desk.post(API.reopen, ["id": .int(99)]).status == 404)
        #expect(try await desk.post(API.reopen, [:]).status == 400)
        #expect(try await desk.lines().count == 2, "没有那一段，现在这段照旧")
    }

    @Test("没选模型回 428、什么都不记；空的、太长的、写错名字的、网页来的不收") func refuses() async throws {
        let desk = try await Desk.start()
        defer { desk.agent.stop() }
        let unset = try await desk.post(API.say, ["text": .string("在吗")])
        #expect(unset.status == API.noModelStatus && unset.body["error"] == .string(API.noModel))
        #expect(try await desk.lines().isEmpty)
        let long = String(repeating: "长", count: API.longest + 1)
        let odd: JSONValue = .object(["item": .string("不是编号")])
        for body: [String: JSONValue] in [["text": .string(" \n")], ["text": .string(long)], ["words": .string("在吗")], [:],
                                          ["text": .string("在吗"), "place": odd]] {
            #expect(try await desk.post(API.say, body).status == 400)
        }
        #expect(try await desk.agent.get(API.talk, origin: TestAgent.pluginOrigin).status == 403)
        #expect(try await desk.agent.get("\(API.line)?id=9").status == 404)
        // 报告的文件在哪只告诉外框，不给网页
        for path in API.paths { #expect(WindowAPI.forwarded.contains(path) == (path != ReportAPI.place), "防：后台加了路，外框没放行：\(path)") }
    }
}

/// 只有头一回是真的
private final class Once: @unchecked Sendable {
    private let lock = NSLock()
    private var used = false
    func first() -> Bool {
        lock.withLock {
            defer { used = true }
            return !used
        }
    }
}
