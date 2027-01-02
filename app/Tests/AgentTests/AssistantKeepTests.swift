import Foundation
import Shared
import Testing
@testable import Agent

/// 点「存到知识库」的整条路（知识库第 42 张、助手第 18 张）：读、说看法、接着聊、聊定了写成一页、整回撤。模型是假的，收藏是编的（KeepModel）。
/// 防：没说写就写进去了、说过的话接不上、改一句却整页重写、撤了和原来不一样、不给看的拿去整理了。
@Suite struct AssistantKeepTests {
    typealias Desk = AssistantDesk
    typealias Keep = KeepModel
    typealias E = AssistantEditTests

    private static func topic(_ desk: Desk, _ line: AssistantAPI.Line) async throws -> Knowledge.Topic {
        try await desk.agent.agent.library.knowledgeTopic(try #require(line.refs.first { $0.kind == .topic }).key)
    }
    private static func tree(_ desk: Desk) async throws -> Set<String> { try await KnowledgeTreeTests.snapshot(desk.agent.agent.library) }
    private static func asked(_ model: Desk.Listener, _ step: Keep.Step) -> [String] {
        model.asked.compactMap { $0.last?.content }.filter { Keep.step($0) == step }
    }
    private static func undo(_ desk: Desk, _ line: AssistantAPI.Line) async throws -> Int {
        try await desk.post(AssistantAPI.undo, ["id": .int(line.id)]).status
    }

    // MARK: - 先聊，再写

    @Test("先说看法、给几句回话，这时候什么都没动；点「写成一页」才写进知识树：出处是原话，外文的带中文意思，它补的写明；整回撤掉和原来一样，再说写还写得成")
    func talksThenWrites() async throws {
        let model = Desk.Listener("甲"), desk = try await Keep.desk(model)
        defer { desk.agent.stop() }
        let tree = try await Self.tree(desk), marks = try E.state(desk)
        let view = try await desk.keep([1, 3])
        #expect(view.state == .done && view.said == "存到知识库" && view.answer == "讲阳台上怎么种番茄，要紧的是盆够大[[x/9901]]。", "\(view)")
        #expect(view.replies == ["写成一页", "盆多大算大"] && view.undo == nil && view.refs.map(\.key) == ["x/9901"], "\(view)")
        #expect(try await Self.tree(desk) == tree, "防：还没说写就写进去了")
        let opening = try #require(Self.asked(model, .open).first)
        for one in ["刚才他选了 2 条收藏", "[1]\n", "花盆口径三十厘米起", "Water tomatoes"] { #expect(opening.contains(one), "没有「\(one)」：\(opening)") }

        let done = try await desk.say("写成一页"), page = try await Self.topic(desk, done)
        #expect(done.answer == "写好了，放在知识树的「种菜」下面。我自己补的 1 条，行末都写明了。[[\(page.id)]]" && done.undo == .can && done.replies == nil, "\(done)")
        #expect(page.name == "阳台种番茄" && page.line == "盆要大，侧枝早点打" && page.rest.path.map(\.name) == ["种菜"] && page.rest.facets.map(\.name) == ["怎么种"], "\(page)")
        let rows = page.rest.claims
        #expect(rows.map(\.label) == ["花盆", "什么时候浇", "朝哪边"] && rows.map(\.mark) == [.single, .single, .opinion], "\(rows)")
        #expect(rows[0].short == "口径 30 厘米起" && rows[0].supports.map(\.item) == ["x/9901"], "\(rows[0])")
        let quote = try #require(rows[1].supports.first?.quotes.first)
        #expect(quote.text == "Water tomatoes in the morning, never at night" && quote.zh == "早上给番茄浇水，晚上绝不浇", "\(quote)")
        #expect(rows[2].supports.isEmpty && rows[2].why == "收藏里没有人这么说，是 AI 写这一页时补的", "\(rows[2])")
        #expect(page.rest.uses?.first?.rows.first?.take?.text == "〔今天〕土面干了没有")
        #expect(try E.state(desk) == marks, "聊的时候不改收藏原因、分类")

        let kept = try #require(page.rest.together?.first)
        #expect(kept.item == "x/9901" && kept.picked == [.init(title: "你回的", texts: ["写成一页"])] && kept.said == nil && kept.what == nil, "\(kept)")
        let noted = try desk.agent.rows("SELECT told, offered, seen FROM kb_keeps")
        #expect(noted.count == 1 && noted[0][0].text?.hasPrefix("讲阳台上怎么种番茄") == true && noted[0][1].text == #"["写成一页","盆多大算大"]"#, "\(noted)")

        #expect(try await Self.undo(desk, done) == 200)
        #expect(try await desk.line(done.id).undo == .done)
        #expect(try await Self.tree(desk) == tree, "防：撤了还留着几样")
        #expect(try await Self.undo(desk, done) < 500, "再撤一回不出错")
        #expect(try await desk.say("还是写成一页吧").answer.hasPrefix("写好了"), "撤掉的那一页不在了，重新写一页")
    }

    @Test("他自己说的话接得上：带着前面说过的，himind 重开过也一样；他写的话和点的那几句分开记") func goesOn() async throws {
        let model = Desk.Listener("甲")
        var desk = try await Keep.desk(model)
        defer { desk.agent.stop() }
        _ = try await desk.keep([1])
        let answer = try await desk.say("我家阳台朝北，行吗")
        #expect(answer.answer == "三十厘米起[[x/9901]]，再小根伸不开。" && answer.replies == ["写成一页"], "\(answer)")
        #expect(try await desk.lines().map { $0.replies == nil } == [false, false], "前面那几句还在，窗口只摆最后一句的")
        let asked = try #require(Self.asked(model, .follow).first)
        #expect(asked.contains("----- 你跟他说 -----\n讲阳台上怎么种番茄，要紧的是盆够大[1]。\n\n----- 他回 -----\n我家阳台朝北，行吗"), "\(asked)")
        #expect(!asked.contains("存到知识库\n") && !asked.contains("把它改成更好的一页"), "还没有这一页，不提怎么改：\(asked)")

        desk.agent.stop(keepLibrary: true)
        desk = try await Desk.start(model, library: desk.agent.library)
        let done = try await desk.say("写成一页"), page = try await Self.topic(desk, done)
        #expect(Self.asked(model, .follow).last?.contains("再小根伸不开") == true)
        let kept = try #require(page.rest.together?.first)
        #expect(kept.picked.map(\.texts) == [["写成一页"]] && kept.said == "我家阳台朝北，行吗", "\(kept)")
    }

    @Test("要先查的去查，查完那几句回话还摆着、接着聊得下去；说的是别的事照平常答，后面的话不再当成在聊这一条") func steps() async throws {
        let model = Desk.Listener("甲"), desk = try await Keep.desk(model, [.follow: ["去查", Keep.more, "别的", Keep.more]])
        defer { desk.agent.stop() }
        _ = try await desk.keep([1])
        let looked = try await desk.say("别人都用多大的盆")
        #expect(looked.answer == "好。" && looked.replies == ["写成一页", "盆多大算大"], "\(looked)")
        _ = try await desk.say("那就三十")
        #expect(Self.asked(model, .follow).last?.contains("别人都用多大的盆\n\n----- 你跟他说 -----\n好。") == true)
        let other = try await desk.say("搬家那条讲了什么")
        #expect(other.answer == "好。" && other.replies == nil, "\(other)")
        let count = Self.asked(model, .follow).count
        #expect(try await desk.say("写在哪了").answer == "好。")
        #expect(Self.asked(model, .follow).count == count, "防：聊完别的，又当成在聊那一条")
    }

    // MARK: - 改已经有的一页

    @Test("写成以后接着说就是改那一页：只动写到的几行，换掉的留着原来的、写明为什么，拿掉的说一声；没提到的一行不动；用户自己改过的不动；撤掉这一回只退这一回")
    func improves() async throws {
        let model = Desk.Listener("甲"), desk = try await Keep.desk(model), library = desk.agent.agent.library
        defer { desk.agent.stop() }
        _ = try await desk.keep([1, 3])
        let first = try await Self.topic(desk, try await desk.say("写成一页")), tree = try await Self.tree(desk)
        desk.clock.advance(hours: 1)
        Keep.plays(model, [.follow: [Keep.page(["什么时候浇：早上浇[2]", "朝哪边：删", "打侧枝：长到 30 厘米就打掉[1]"])]])
        let done = try await desk.say("浇水那行短一点"), page = try await Self.topic(desk, done)
        #expect(done.answer == "改好了：多了 1 条，改了 1 条，去掉 1 条，别的没动。点「改过」能看到原来怎么写的。[[\(first.id)]]", "\(done)")
        #expect(Self.asked(model, .follow).last?.contains("把它改成更好的一页") == true)
        #expect(page.rest.claims.map(\.label) == ["花盆", "什么时候浇", "打侧枝"] && page.rest.claims.map(\.short) == ["口径 30 厘米起", "早上浇", "长到 30 厘米就打掉"],
                "换了说法的那句还在原来的位置：\(page.rest.claims)")
        #expect(page.rest.claims[0] == first.rest.claims[0], "防：没提到的也动了")
        #expect(page.rest.claims[1].supports.first?.quotes == first.rest.claims[1].supports.first?.quotes, "还是那几条说的，原话照抄过来")
        let past = try #require(page.rest.past?.first { $0.id == first.rest.claims[1].id })
        #expect(past.why == "早上浇更稳" && past.became == page.rest.claims[1].id, "\(past)")
        #expect(page.rest.together?.count == 2 && page.rest.uses == first.rest.uses && page.line == first.line, "\(page)")

        #expect(try await Self.undo(desk, done) == 200)
        #expect(try await Self.tree(desk) == tree)

        _ = try await KnowledgeTreeTests.change(library, .init(op: .edit, id: first.rest.claims[0].id, field: "text", text: "花盆：至少要 40 厘米"))
        Keep.plays(model, [.follow: [Keep.page(["花盆：口径 30 厘米就够[1]", "打侧枝：长到 30 厘米就打掉[1]"])]])
        let held = try await desk.say("盆那行改一下"), now = try await Self.topic(desk, held)
        #expect(held.answer.contains("有 1 条是你自己改过的，没有动。") && now.rest.claims[0].text.contains("40 厘米"), "\(held) \(now.rest.claims[0])")
    }

    @Test("撤掉后写的一页，先写的那一页一个字不少：它自己补的几句没有出处，也不跟着收走；改一页时忘了写题目的，叫它带上题目重新交") func others() async throws {
        let model = Desk.Listener("甲"), desk = try await Keep.desk(model)
        defer { desk.agent.stop() }
        _ = try await desk.keep([1])
        let first = try await Self.topic(desk, try await desk.say("写成一页")), tree = try await Self.tree(desk)
        #expect(first.rest.claims.contains { $0.supports.isEmpty }, "\(first.rest.claims)")
        Keep.plays(model, [.follow: [Keep.page(["箱子：书装小箱[1]", "标签：写上哪一间[补]"], title: "搬家")],
                           .prove: [Keep.proof([Keep.row(1, [(1, "搬家时书装小箱", "")])])]])
        _ = try await desk.keep([4])
        let second = try await desk.say("写成一页")
        #expect(try await Self.topic(desk, second).name == "搬家")
        #expect(try await Self.undo(desk, second) == 200)
        #expect(try await Self.tree(desk) == tree, "防：撤这一页，把别的页上它补的几句也带走了")

        Keep.plays(model, [.follow: ["## 怎么种\n- 朝哪边：朝东也行[补]", Keep.page(["朝哪边：朝东也行[补]"])]])
        _ = try await desk.keep([1], into: first.id)
        let count = Self.asked(model, .follow).count, done = try await desk.say("朝东行不行，写进去"), page = try await Self.topic(desk, done)
        #expect(page.id == first.id && page.rest.claims.last?.short == "朝东也行", "\(done) \(page.rest.claims)")
        #expect(Self.asked(model, .follow).count == count + 1 && model.asked.contains { $0.last?.content.hasPrefix("刚才交的没有写题目") == true })
    }

    @Test("补进已经有的一页：拿新来的和那一页对；说的一样的添上出处，两个人都这么说的算已证实；什么都不用改的说一声，不记一回") func adds() async throws {
        let model = Desk.Listener("甲"), desk = try await Keep.desk(model)
        defer { desk.agent.stop() }
        _ = try await desk.keep([1])
        let page = try await Self.topic(desk, try await desk.say("写成一页"))
        desk.clock.advance(hours: 1)
        Keep.plays(model, [.follow: [Keep.page(["花盆：口径 30 厘米起[1][2]"])], .prove: [Keep.proof([Keep.row(1, [(2, "三十厘米打底", "")])])]])
        let view = try await desk.keep([2], into: page.id), opening = try #require(Self.asked(model, .open).last)
        #expect(view.said == "补进知识库的这一页" && opening.contains("他想补进「阳台种番茄」这一页。"), "\(view)")
        #expect(opening.contains("# 阳台种番茄") && opening.contains("- 花盆：口径 30 厘米起[1]") && opening.contains("- 朝哪边：朝南，晒得到太阳[补]"), "\(opening)")

        let done = try await desk.say("写进去"), now = try await Self.topic(desk, done)
        #expect(done.answer == "改好了：1 条又有人这么说，别的没动。[[\(page.id)]]", "\(done)")
        let pot = try #require(now.rest.claims.first)
        #expect(pot.id == page.rest.claims[0].id && pot.mark == .confirmed && now.rest.claims.count == 3, "\(pot)")
        #expect(pot.supports.map(\.item) == ["x/9901", "x/9902"])
        #expect(now.rest.history.contains { $0.text.contains("1 条又有人这么说") }, "\(now.rest.history)")

        let same = try await desk.say("再写一遍")
        #expect(same.answer == "这一页上已经都有了，没有要改的。[[\(page.id)]]" && same.undo == nil, "\(same)")
        #expect(try await Self.topic(desk, same).rest.together?.count == 2)
    }

    // MARK: - 对原文

    @Test("抄不出原话的再要一回；还是抄不出的算它自己补的，里面的数原文里没有的不写；一行都没剩的说没写成") func proves() async throws {
        let wrong = Keep.proof([Keep.row(1, [(1, "花盆口径三十厘米起", "")]), Keep.row(2, [(1, "每天浇三遍", "")]), Keep.row(3, [(1, "侧枝要留着", "")])])
        let model = Desk.Listener("甲")
        let desk = try await Keep.desk(model, [.follow: [Keep.page([Keep.pot, "浇几回：一天浇 3 遍[1]", "侧枝：先留着[1]"])], .prove: [wrong], .again: [wrong]])
        defer { desk.agent.stop() }
        _ = try await desk.keep([1])
        let done = try await desk.say("写成一页"), page = try await Self.topic(desk, done), again = Self.asked(model, .again)
        #expect(again.count == 1 && again[0].contains("[1] 里没有「每天浇三遍」这一句") && !again[0].contains("花盆："), "只重要没对上的：\(again)")
        #expect(page.rest.claims.map(\.label) == ["花盆", "侧枝"] && page.rest.claims.map(\.mark) == [.single, .opinion], "\(page.rest.claims)")
        #expect(done.answer.contains("我自己补的 1 条") && done.answer.contains("有 1 行和原文对不上，没有写进去。"), "\(done.answer)")

        let tree = try await Self.tree(desk)
        Keep.plays(model, [.follow: [Keep.page(["浇几回：一天浇 3 遍[1]"], title: "浇水")], .prove: [Keep.proof([])]])
        _ = try await desk.keep([4])
        let none = try await desk.say("写成一页")
        #expect(none.state == .failed && none.problem?.contains("都和原文对不上") == true, "\(none)")
        #expect(try await Self.tree(desk) == tree)
    }

    // MARK: - 没成、停下、拦住

    @Test("没想成的能照原来那几条再来；正写着的时候末尾给他的回话不露出来；写到一半点停一样没写进去，接着说还能写；正忙着不收第二回") func stops() async throws {
        let model = Desk.Listener("甲"), desk = try await Keep.desk(model)
        defer { desk.agent.stop() }
        model.answer = { _ in .failure(.init(message: "所选模型的服务暂时出错")) }
        let failed = try await desk.keep([1, 2])
        #expect(failed.state == .failed && failed.problem == "所选模型的服务暂时出错" && failed.keep == .init(items: [1, 2]), "\(failed)")

        Keep.plays(model)
        model.writes = { Keep.step($0) == .open ? "讲怎么种番茄[1]，要紧的\n\n> 写成" : nil }
        let began: AssistantAPI.Line = try Desk.read(try await desk.post(AssistantKeepAPI.keep, ["items": .array([.int(1)])]))
        #expect(try await desk.written(began.id).answer == "讲怎么种番茄[[x/9901]]，要紧的")
        _ = try await desk.post(AssistantAPI.stop)

        let tree = try await Self.tree(desk)
        model.writes = { Keep.step($0) == .follow ? "# 阳台种番茄\n\n盆要" : nil }
        let line = try await desk.begin("写成一页"), writing = try await desk.until(line.id) { $0.doing?.kind == .page && $0.doing?.what != nil }
        #expect(writing.doing?.what == "阳台种番茄" && writing.answer.isEmpty, "防：把正写着的那一页当成话露出来：\(writing)")
        #expect(try await desk.post(AssistantKeepAPI.keep, ["items": .array([.int(2)])]).status == 409)
        _ = try await desk.post(AssistantAPI.stop)
        let stopped = try await desk.line(line.id)
        #expect(stopped.state == .stopped && stopped.undo == nil, "\(stopped)")
        #expect(try await Self.tree(desk) == tree)
        model.writes = { _ in nil }
        #expect(try await desk.say("接着写").answer.hasPrefix("写好了"))
    }

    @Test("整理不了的当场说：没有的、废纸篓里的、标了不给看的、知识库里没有这一页、没选模型、一回太多条；聊到一半标了不给看的，不再往外发") func refuses() async throws {
        let model = Desk.Listener("甲"), desk = try await Keep.desk(model), library = desk.agent.agent.library
        defer { desk.agent.stop() }
        _ = try await desk.keep([4])
        _ = try await library.trash(.init(ids: [3], trashed: true))
        _ = try await library.mark(.init(ids: [2, 4], withheld: true))
        func status(_ items: [Int64], _ topic: String? = nil) async throws -> Int {
            try await desk.post(AssistantKeepAPI.keep, ["items": .array(items.map { .int($0) }), "topic": topic.map(JSONValue.string) ?? .null]).status
        }
        let gone = try await [status([99]), status([3]), status([1, 2]), status([1], "n0000000000"), status([]), status(Array(1...21))]
        #expect(gone == [404, 404, 409, 404, 400, 400])
        let count = model.asked.count, late = try await desk.say("写成一页")
        #expect(late.state == .failed && late.problem == "这条收藏标了「不给其他 AI 看」，不拿去整理" && model.asked.count == count, "\(late)")
        _ = try await library.updateAIModels { $0.uses[AIModelAPI.Feature.assistant.rawValue] = nil }
        #expect(try await status([1]) == AssistantAPI.noModelStatus)
        #expect(try await desk.lines().count == 2, "拦下的不在聊天里留一句")
    }

    // MARK: - 叫助手存

    @Test("叫助手「把这条存到知识库」：和点的一样先说看法、给回话，知道他说了什么；中间聊了别的再叫它存，接着原来那一回；说补进没有的那一页，告诉它没有")
    func asksAssistant() async throws {
        let order = #"{"do":[{"keep":["x/9901"]}]}"#
        let model = Desk.Listener("甲"), desk = try await Keep.desk(model, [.talk: [order, "搬家的。", order], .follow: ["别的", Keep.more]])
        defer { desk.agent.stop() }
        let line = try await desk.say("把这条存到知识库", ["item": .int(1)])
        #expect(line.answer.hasPrefix("讲阳台上怎么种番茄") && line.replies?.first == "写成一页", "\(line)")
        #expect(model.asked[0].last?.content.contains("他叫你存到知识库的，写") == true)
        #expect(Self.asked(model, .open).first?.contains("他说：「把这条存到知识库」。") == true)
        #expect(try await desk.say("第四条讲什么").answer == "搬家的。")
        let again = try await desk.say("番茄那条接着存到知识库")
        #expect(again.answer.hasPrefix("三十厘米起") && Self.asked(model, .open).count == 1, "同一条接着聊，不从头再说一遍看法：\(again)")

        Keep.plays(model, [.follow: ["别的"], .talk: [#"{"do":[{"keep":["x/9903"],"into":"没开过的页"}]}"#, "知识库里没有这一页。"]])
        #expect(try await desk.say("把第三条补进没开过的页").replies == nil)
        #expect(model.asked.last?.last?.content.contains("知识库里没有这一页") == true, "\(String(describing: model.asked.last?.last))")
    }

    // MARK: - 先认图、先转文字

    @Test("没认过的图先认完、没转过的视频先转完才说看法；等得太久的照现有的说，告诉它哪几个视频没听到") func waits() async throws {
        let (ai, images, clock, model) = (try FakeAIServer.start(), try FakeImageServer.start(), TestClock(), Desk.Listener("甲"))
        defer { ai.stop(); images.stop() }
        Keep.plays(model)
        let limits = Assistant.Limits(pictures: .seconds(Patience.seconds), speech: .seconds(Patience.seconds), look: .milliseconds(10))
        let agent = try await TestAgent.start(clock: clock, transcribeChunk: 1, localAskers: { id, _ in id == "甲" ? model : nil }, assistantLimits: limits)
        defer { agent.stop() }
        let desk = Desk(agent: agent, clock: clock), library = agent.agent.library
        try await desk.choose("甲")
        ai.reply = { _ in "7304 9186" }
        let eyes: [String: JSONValue] = ["url": .string(ai.base), "model": .string(FakeAIServer.model), "key": .string(FakeAIServer.key)]
        let id = try #require(try await desk.post(AIModelAPI.models, eyes).body["models"].array?.last?["id"].string)
        #expect(try await desk.post(AIModelAPI.use, ["feature": .string("readPictures"), "model": .string(id)]).status == 200)
        ai.reply = { _ in PictureFlowTests.words }
        _ = try await agent.saveTranscribe(url: ai.base, key: FakeAIServer.key, when: .manual)
        let photo = ListFixtures.tweet("100", media: [ListFixtures.photo(images.url(PictureFlowTests.one[0]), width: 600, height: 400)])
        let (talking, mute) = (TranscribeTests.tweet(images, id: "200"), TranscribeTests.tweet(images, id: "300", kind: "mute"))
        for (root, tweet) in [("100", photo), ("200", talking), ("300", mute)] {
            _ = try await agent.post("/v1/collect", FakeTweets.collect(root: root, [tweet]))
        }
        await agent.downloaded()

        #expect(try await desk.keep([1]).state == .done)
        #expect(Self.asked(model, .open).last?.contains(PictureFlowTests.words) == true, "防：没等图里的字就说了看法")
        #expect(try await desk.keep([2]).state == .done)
        #expect(Self.asked(model, .open).last?.contains("第 3 段") == true && Self.asked(model, .open).last?.contains("你看不到") == false, "防：没等视频转完")
        #expect(try await desk.keep([3]).state == .done)
        #expect(Self.asked(model, .open).last?.contains("这一条里有 1 个视频还没有转成文字") == true)
        #expect(try await library.unheard(3) == 1)
    }

    // MARK: - 整理时的选择

    @Test("删掉「整理时的选择」：那一页上不见了，正文不动；撤得回来；删了满三十天真的删，没满、撤回了的都留着") func forgets() async throws {
        let model = Desk.Listener("甲"), desk = try await Keep.desk(model), library = desk.agent.agent.library
        defer { desk.agent.stop() }
        _ = try await desk.keep([1])
        let page = try await Self.topic(desk, try await desk.say("写成一页"))
        func forget() async throws -> String {
            try await KnowledgeTreeTests.change(library, .init(op: .forget, turn: try #require(page.rest.together?.first).turn)).turn
        }
        func left() async throws -> Int? { try await library.knowledgeTopic(page.id).rest.together?.count }
        let gone = try await forget()
        #expect(try await left() == nil)
        #expect(try await library.knowledgeTopic(page.id).rest.claims == page.rest.claims)
        _ = try await KnowledgeTreeTests.change(library, .init(op: .undo, turn: gone))
        desk.clock.advance(days: 40)
        try await library.sweepKeeps()
        #expect(try await left() == 1, "撤回来了的不能真删")
        let now = desk.clock.date
        _ = try await library.withKnowledge { try $0.change(.init(op: .forget, turn: "k1"), at: now).reply }
        desk.clock.advance(days: 29)
        try await library.sweepKeeps()
        #expect(try desk.agent.rows("SELECT id FROM kb_keeps").count == 1)
        desk.clock.advance(days: 2)
        try await library.sweepKeeps()
        #expect(try desk.agent.rows("SELECT id FROM kb_keeps UNION ALL SELECT keep FROM kb_keep_pages").isEmpty)
        await #expect(throws: Rejection.self, "已经删了的再删一回") { _ = try await forget() }
    }
}
