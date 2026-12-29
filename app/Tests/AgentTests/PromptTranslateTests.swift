import Foundation
import Shared
import Testing
@testable import Agent

/// 点「中文」（提示词第 08 张）：从本地接口走一遍，像窗口那样点，看存下的那份中文、说清楚没成的原因、再点只翻剩下的、重新整理以后还在不在。
/// 怎么切、怎么接在 PromptSheetTests。模型都是假的，内容全是编的。
@Suite struct PromptTranslateTests {
    typealias G = PromptGatherTests
    typealias P = PromptPageTests
    typealias T = FakeTweets
    typealias Model = PromptModel
    typealias Pick = PromptModel.Pick

    /// 假的翻译模型：交过来的几截一截一截照 reply 回。breaks 是说完前几截就断；holding 时说完头一截停住，等检查放开
    final class Interpreter: AIAsker, @unchecked Sendable {
        struct Asked: Sendable {
            let rules: String
            let texts: [String]
        }

        let name = "假的翻译"
        private let lock = NSLock()
        private var questions: [Asked] = []
        private var answer: @Sendable (String, Int) -> String
        private var stop: Int?, held = false

        /// reply 拿到的是一截外文、第几问
        init(_ reply: @escaping @Sendable (String, Int) -> String) { answer = reply }

        var asked: [Asked] { lock.withLock { questions } }
        var breaks: Int? {
            get { lock.withLock { stop } }
            set { lock.withLock { stop = newValue } }
        }
        var holding: Bool {
            get { lock.withLock { held } }
            set { lock.withLock { held = newValue } }
        }

        func ask(_ messages: [AIClient.Message]) async -> Result<String, AIClient.Failure> { await ask(messages) { _ in } }

        func ask(_ messages: [AIClient.Message], heard: @escaping AIClient.Heard) async -> Result<String, AIClient.Failure> {
            let pieces = (try? JSONValue.parse(Data((messages.last?.content ?? "").utf8)))?.array ?? []
            let (turn, stop) = lock.withLock {
                questions.append(.init(rules: messages.first?.content ?? "", texts: pieces.compactMap { $0["text"].string }))
                return (questions.count, self.stop)
            }
            var said = "["
            for (index, piece) in pieces.enumerated() {
                if index == stop { return .failure(.init(message: "编的：说到一半断了")) }
                let one = JSONValue.object(["id": piece["id"], "text": .string(answer(piece["text"].string ?? "", turn))])
                let more = (index == 0 ? "" : ",") + String(decoding: (try? one.encoded()) ?? Data(), as: UTF8.self)
                said += more
                heard(more)
                while index == 0, holding, !Task.isCancelled { try? await Task.sleep(for: .milliseconds(10)) }
            }
            return .success(said + "]")
        }
    }

    static let boat = "Fold a [PAPER BOAT] out of blue paper and float it on a quiet pond.", light = "Soft morning light over the water"
    static let poster = "\(boat)\n\n\(light) --ar 16:9"
    static let chinese = "用蓝纸折一只[纸船]，放进安静的池塘。\n\n柔和的晨光铺在水面 --ar 16:9"

    static func interpreter() -> Interpreter {
        .init { text, _ in text == light ? "柔和的晨光铺在水面" : "用蓝纸折一只⟦0|[纸船]⟧，放进安静的池塘。" }
    }

    /// 存一条推文、整理出 picks 那几条；没写 interpreter 的是没选翻译模型
    static func start(_ interpreter: Interpreter?, _ text: String = poster, _ picks: Pick...) async throws -> (agent: TestAgent, model: Model, item: Int64) {
        let picks = picks.isEmpty ? [Pick(poster, more: ["slots": Model.words("[PAPER BOAT]")])] : picks
        let model = Model { _, _ in .picks(picks) }
        let agent = try await TestAgent.start(downloadMedia: false, localAskers: { id, _ in id == "fake" ? model : id == "words" ? interpreter : nil })
        try await G.use(agent, "fake")
        if interpreter != nil { try await choose(agent) }
        let item = try await G.save(agent, [T.tweet("100", text: text, lang: "en")])
        try await G.gather(agent, item)
        return (agent, model, item)
    }

    static func choose(_ agent: TestAgent) async throws {
        let choice = JSONValue.object(["feature": .string("translate"), "model": .string("words")])
        #expect(try await agent.post(AIModelAPI.use, choice, origin: nil).status == 200)
    }

    static func translate(_ agent: TestAgent, _ id: Int64) async throws -> TestAgent.Reply { try await G.post(agent, PromptAPI.translate, #"{"id": \#(id)}"#) }

    static func first(_ agent: TestAgent) async throws -> PromptAPI.Prompt { try #require(try await G.list(agent).first) }

    static func progress(_ agent: TestAgent, _ id: Int64) async throws -> TestAgent.Reply { try await agent.get("\(PromptAPI.translate)?id=\(id)") }

    /// 等模型说完头一截、停在那儿
    static func halfway(_ agent: TestAgent, _ id: Int64) async throws -> Int64? {
        for _ in Patience() {
            if let percent = try await progress(agent, id).body["percent"].int, percent > 0 { return percent }
            try await Task.sleep(for: .milliseconds(10))
        }
        return nil
    }

    // MARK: -

    @Test("翻好存下：可替换处、参数都对，原文一个字不动，提示词.md 里多一份译文，窗口听得到；再点不再问；本来就是中文的、没有的说清楚") func once() async throws {
        let interpreter = Self.interpreter(), poster = Pick(Self.poster, more: ["slots": Model.words("[PAPER BOAT]")])
        let (agent, _, _) = try await Self.start(interpreter, "\(Self.poster)\n\(G.boat)", poster, Pick(G.boat))
        defer { agent.stop() }
        let made = try await G.list(agent)
        try #require(made.count == 2)
        #expect(made.map(\.foreign) == [true, nil] && made[0].chinese == nil)
        var reply: TestAgent.Reply?
        let said = try await P.said(agent) { reply = try await Self.translate(agent, made[0].id) }
        #expect(reply?.status == 200 && reply.map(P.changed) == [made[0].id] && said.prompts == [made[0].id], "\(String(describing: reply?.body))")
        let now = try await Self.first(agent), chinese = try #require(now.chinese)
        #expect(now.text == Self.poster && chinese.text == Self.chinese && chinese.slots.map(\.of) == [0])
        #expect(chinese.slots.map { PromptSheetTests.part(chinese.text, $0.at, $0.length) } == ["[纸船]"])
        let page = try G.page(agent, now)
        #expect(page.contains(Self.poster) && page.contains("## 译文\n\n```\n\(Self.chinese)\n```"), "\(page)")
        #expect(interpreter.asked.map(\.texts) == [["Fold a ⟦0|[PAPER BOAT]⟧ out of blue paper and float it on a quiet pond.", Self.light]])
        #expect(interpreter.asked.first?.rules == PromptTranslation.instructions)

        #expect(P.changed(try await Self.translate(agent, made[0].id)) == [] && interpreter.asked.count == 1)
        let plain = try await Self.translate(agent, made[1].id), none = try await Self.translate(agent, 999)
        #expect(plain.status == 409 && plain.body["error"].string == "这条提示词的原文就是中文" && none.status == 404)
        #expect(try await G.post(agent, PromptAPI.translate, #"{"prompt": 1}"#).status == 400)
        #expect(try await Self.progress(agent, made[0].id).status == 404)
    }

    @Test("没给「外文翻译」选模型的回 428，说清去哪选；选了再点就翻") func unset() async throws {
        let interpreter = Self.interpreter(), model = Model(Pick(Self.poster))
        let agent = try await TestAgent.start(downloadMedia: false, localAskers: { id, _ in id == "fake" ? model : id == "words" ? interpreter : nil })
        defer { agent.stop() }
        try await G.use(agent, "fake")
        try await G.gather(agent, try await G.save(agent, [T.tweet("100", text: Self.poster, lang: "en")]))
        let id = try await Self.first(agent).id, reply = try await Self.translate(agent, id)
        #expect(reply.status == 428 && reply.body["error"].string == TranslateAPI.noModel)
        try await Self.choose(agent)
        #expect(try await Self.translate(agent, id).status == 200)
    }

    @Test("翻到一半看得到几成，这时又点的等同一回；断了照实说、什么都不存，再点只翻剩下的那几截") func halves() async throws {
        let interpreter = Self.interpreter()
        let (agent, _, _) = try await Self.start(interpreter)
        defer { agent.stop() }
        let one = try await Self.first(agent)
        (interpreter.holding, interpreter.breaks) = (true, 1)
        async let clicked = Self.translate(agent, one.id)
        let sizes = PromptSheet(one.text, slots: one.slots, segments: []).pieces.map(\.text.count)
        #expect(try await Self.halfway(agent, one.id) == Int64(sizes[0] * 100 / (sizes[0] + sizes[1])))
        async let again = Self.translate(agent, one.id)
        try await Task.sleep(for: .milliseconds(100))
        interpreter.holding = false
        let replies = try await [clicked, again]
        #expect(replies.map(\.status) == [502, 502] && replies[0].body["error"].string == "编的：说到一半断了", "\(replies.map(\.body))")
        #expect(interpreter.asked.count == 1, "防：点两下花两回钱")
        #expect(try await Self.progress(agent, one.id).status == 404)
        #expect(try await Self.first(agent).chinese == nil)

        interpreter.breaks = nil
        #expect(try await Self.translate(agent, one.id).status == 200)
        #expect(interpreter.asked.last?.texts == [Self.light], "防：翻好的又花钱翻一遍")
        #expect(try await Self.first(agent).chinese?.text == Self.chinese)
    }

    @Test("正翻着原文换了、整条删掉了：翻好也不存到新的上，说清楚") func moved() async throws {
        let interpreter = Self.interpreter()
        let (agent, _, _) = try await Self.start(interpreter)
        defer { agent.stop() }
        let id = try await Self.first(agent).id
        interpreter.holding = true
        async let clicked = Self.translate(agent, id)
        #expect(try await Self.halfway(agent, id) != nil)
        try agent.sql("UPDATE prompts SET text = 'A longer version of the same boat' WHERE id = \(id)")
        interpreter.holding = false
        let reply = try await clicked
        #expect(reply.status == 409 && reply.body["error"].string == "这条提示词的原文已更新，请重新翻译")
        #expect(try await Self.first(agent).chinese == nil)

        interpreter.holding = true
        async let late = Self.translate(agent, id)
        #expect(try await Self.halfway(agent, id) != nil)
        try agent.sql("DELETE FROM prompts WHERE id = \(id)")
        interpreter.holding = false
        #expect(try await late.status == 404)
    }

    @Test("原样回英文的合起来再问一回：整条都没翻的照实说没翻成；只剩几截照原样留着的收下。丢了可替换处的也再问一回") func stubborn() async throws {
        let sign = "The sign above the harbor gate reads exactly like this for every visitor"
        let text = "\(Self.boat)\n\n\(sign)", pick = Pick(text, more: ["slots": Model.words("[PAPER BOAT]")])
        let deaf = Interpreter { text, _ in text }, (agent, _, _) = try await Self.start(deaf, text, pick)
        defer { agent.stop() }
        let reply = try await Self.translate(agent, try await Self.first(agent).id)
        #expect(reply.status == 502 && reply.body["error"].string?.contains("没有把这段翻成中文") == true)
        #expect(deaf.asked.count == 2 && deaf.asked.last?.rules.contains(Translator.again) == true)
        #expect(try await Self.first(agent).chinese == nil)

        let careless = Interpreter { text, turn in text == sign ? sign : turn < 3 ? "折一只纸船。" : "折一只⟦0|[纸船]⟧。" }
        let (other, _, _) = try await Self.start(careless, text, pick)
        defer { other.stop() }
        #expect(try await Self.translate(other, try await Self.first(other).id).status == 200)
        let made = try #require(try await Self.first(other).chinese)
        #expect(made.text == "折一只[纸船]。\n\n\(sign)" && made.slots.map(\.of) == [0])
        #expect(careless.asked.map(\.texts.count) == [2, 1, 1] && careless.asked.last?.rules.contains(PromptTranslation.dropped) == true)
    }

    @Test("作者自己给了中文的直接用、不花钱，可替换处对得上；原文是中文、另给了英文的，英文照留着，不当成要翻的") func own() async throws {
        let interpreter = Self.interpreter(), given = "用蓝纸折一只【填写哪种船】，放进池塘。"
        let more: [String: JSONValue] = ["slots": Model.words("[PAPER BOAT]"), "other": .array([Model.mark(2, "用蓝纸折一只", 2, "放进池塘。")])]
        let (agent, _, _) = try await Self.start(interpreter, "\(Self.boat)\n\(given)", Pick(Self.boat, more: more))
        defer { agent.stop() }
        let one = try await Self.first(agent)
        #expect(one.foreign == true && one.chinese?.text == given && one.translation == nil, "\(one)")
        #expect(one.chinese?.slots.map { PromptSheetTests.part(given, $0.at, $0.length) } == ["【填写哪种船】"])
        #expect(try G.page(agent, one).contains("## 译文\n\n```\n\(given)"))
        #expect(P.changed(try await Self.translate(agent, one.id)) == [] && interpreter.asked.isEmpty)

        let back: [String: JSONValue] = ["other": .array([Model.mark(1, "Fold a [PAPE", 1, "quiet pond.")])]
        let (other, _, _) = try await Self.start(interpreter, "\(Self.boat)\n\(given)", Pick(given, more: back))
        defer { other.stop() }
        let home = try await Self.first(other)
        #expect(home.foreign == nil && home.chinese == nil && home.translation == Self.boat)
        #expect(try G.page(other, home).contains("## 译文\n\n```\n\(Self.boat)"))
    }

    @Test("重新整理：字没变的，翻好的中文留着；标的可替换处变了的，在中文里重新对一遍；字变了的不留") func again() async throws {
        let interpreter = Self.interpreter()
        let (agent, model, item) = try await Self.start(interpreter)
        defer { agent.stop() }
        let id = try await Self.first(agent).id
        #expect(try await Self.translate(agent, id).status == 200)
        let before = try await Self.first(agent).chinese
        try await G.gather(agent, item)
        #expect(try await Self.first(agent).chinese == before && before != nil, "防：重新整理一遍，花钱翻的没了")

        model.now(Pick(Self.poster))
        try await G.gather(agent, item)
        #expect(try await Self.first(agent).chinese == .init(text: Self.chinese))
        model.now(Pick(Self.poster, more: ["slots": Model.words("[PAPER BOAT]")]))
        try await G.gather(agent, item)
        #expect(try await Self.first(agent).chinese == before)

        let trimmed = "\(Self.boat)\n\n\(Self.light)"
        model.now(Pick(trimmed, more: ["slots": Model.words("[PAPER BOAT]")]))
        try await G.gather(agent, item)
        let shorter = try await Self.first(agent)
        #expect(shorter.id == id && shorter.text == trimmed && shorter.chinese == nil)
        let page = try G.page(agent, shorter)
        #expect(!page.contains("## 译文"))
    }

    @Test("整条都是参数，没有要翻的：不去问模型，照实说（防：说成模型没翻，叫人白换一个模型）") func bare() async throws {
        let interpreter = Self.interpreter(), bare = PromptTranslation("--ar 16:9 --style raw --v 7", slots: [], segments: [])
        let refused = await #expect(throws: Rejection.self) { try await bare.run(with: interpreter) }
        #expect(refused?.message == "这条提示词没有需要翻译的文字" && interpreter.asked.isEmpty)
    }

    @Test("试翻：和点「中文」问的一样，翻成什么、说了什么都回，什么都不存；没翻成的写原因。位置写错的、标了「不给其他 AI 看」的不收") func trial() async throws {
        let interpreter = Self.interpreter()
        let (agent, _, item) = try await Self.start(interpreter)
        defer { agent.stop() }
        let slot = try #require(try await Self.first(agent).slots.first)
        func ask(at: Int, _ length: Int) async throws -> TestAgent.Reply {
            let slots = JSONValue.array([.object(["at": .int(Int64(at)), "length": .int(Int64(length))])])
            let foreign = JSONValue.object(["text": .string(Self.poster), "slots": slots])
            return try await agent.post(PromptAPI.trial, .object(["id": .int(item), "translate": foreign]), origin: nil)
        }
        let reply = try await ask(at: slot.at, slot.length)
        #expect(reply.status == 200 && reply.body["chinese"]["text"].string == Self.chinese && reply.body["problem"].string == nil, "\(reply.body)")
        #expect(reply.body["slots"].array?.map(\.string) == ["[纸船]"])
        let turns = reply.body["turns"].array ?? []
        #expect(turns.count == 1 && turns[0]["pieces"].string?.contains(Self.light) == true && turns[0]["complaint"].string == nil)
        #expect(try await Self.first(agent).chinese == nil, "防：试一试把没看过的译文存进去了")

        interpreter.breaks = 1
        let broken = try await ask(at: slot.at, slot.length)
        #expect(broken.status == 200 && broken.body["problem"].string == "编的：说到一半断了" && broken.body["chinese"]["text"].string == nil)
        #expect(try await G.post(agent, PromptAPI.trial, #"{"id": \#(item), "translate": {}}"#).status == 400)
        for (at, length) in [(-1, 3), (0, 0), (Self.poster.utf16.count, 1), (4, Int.max), (Int.max, 1)] {
            #expect(try await ask(at: at, length).status == 400, "防：位置写错，整个后台停掉")
        }
        #expect(try await G.post(agent, MarkAPI.mark, #"{"ids": [\#(item)], "withheld": true}"#).status == 200)
        #expect(try await ask(at: slot.at, slot.length).status == 409)
        #expect(interpreter.asked.count == 2)
    }

    @Test("收藏的题目后来翻成了中文：从它里面整理出来的合集跟着换名字，窗口听得到") func bundle() async throws {
        let lines = (1...10).map { "Number \($0) paper boat under a stone bridge, watercolor" }
        let interpreter = Interpreter { text, _ in
            text.replacing("Ten paper boats for you", with: "十只纸船").replacing("paper boat under a stone bridge", with: "纸船在石桥下")
        }
        let model = Model { _, _ in .picks(lines.map { Pick($0) }) }
        let agent = try await TestAgent.start(downloadMedia: false, localAskers: { id, _ in id == "fake" ? model : id == "words" ? interpreter : nil })
        defer { agent.stop() }
        try await G.use(agent, "fake")
        try await Self.choose(agent)
        let item = try await G.save(agent, [T.tweet("100", text: "Ten paper boats for you\n\(lines.joined(separator: "\n"))", lang: "en")])
        try await G.gather(agent, item)
        #expect(try await PromptBundleTests.names(agent) == Array(repeating: "Ten paper boats for you", count: 10))
        let ids = try await G.list(agent).map(\.id).sorted()
        var reply: TestAgent.Reply?
        let said = try await P.said(agent) { reply = try await G.post(agent, TranslateAPI.path, #"{"id": \#(item), "part": "main"}"#) }
        #expect(reply?.status == 200)
        #expect(try await PromptBundleTests.names(agent) == Array(repeating: "十只纸船", count: 10))
        #expect(said.prompts?.sorted() == ids)
    }
}
