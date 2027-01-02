import Foundation
import Shared
import Testing
@testable import Agent

/// 聊定了的一页怎么和原来那一页比、怎么回原文里对、写进知识树以后别的路碰不碰它（知识库第 42 张）；和「收藏里又有几条相关的」。内容是编的。
/// 防：编的原话、编的数写进知识库；没动的几行又写一遍；换了说法就丢了出处；聊出来的页被自动重写。
@Suite struct KeepWritingTests {
    typealias Keep = KeepModel

    private static let materials = Keep.tweets.prefix(3).map { id, _, name, text in
        ReportMaterial(source: .init(key: "x/\(id)", kind: .item, title: text, author: name), page: text, full: text)
    }
    /// 页上原来有的：两节、一份拿去用的
    private static let old = KeepOld(id: "n0000000001", name: "阳台种番茄", line: "盆要大", rows: [
        .init(claim: "s0000000001", section: "怎么种", label: "花盆", text: "口径 30 厘米起", keys: ["x/9901"]),
        .init(claim: "s0000000002", section: "怎么种", label: "侧枝", text: "早点打掉", keys: ["x/9901", "x/9902"]),
        .init(claim: "s0000000003", section: "怎么种", label: "朝哪边", text: "朝南", keys: []),
    ], handy: [.init(id: "p0000000001", handy: .init(title: "每天看一眼", note: "照着勾", text: "土面干了没有"), isHis: false)])

    private static func proof(_ rows: [String], more: String = "", olds: [KeepOld] = [old]) -> KeepProof {
        var numbers = KeepNumbers()
        for one in materials { numbers.add(one.source.key) }
        return .init(KeepPage(reading: Keep.page(rows, line: "盆要大", handy: more)), olds: olds, numbers: numbers, materials: Array(materials), talk: "一共说好 7 条",
                     trunks: ["种菜", "吃的"], home: "吃的")
    }

    private static func fields(_ rows: [String], more: String = "") throws -> KeepFields {
        try #require(KeepFields(reply: #"{"行":[\#(rows.joined(separator: ","))]\#(more)}"#))
    }

    // MARK: - 和原来的比

    @Test("没动的几行不再写一遍；又有人这么说的只要新那条的原话；换了说法、还是那几条说的，原话照抄过来；写着「删」的拿掉；不认得的「删」不理") func compares() {
        let proof = Self.proof(["花盆：口径 30 厘米起[1][2]", "侧枝：长到 30 厘米再打[1]", "朝哪边：删", "浇水：删"])
        let rows = proof.draft.sections[0].rows
        #expect(proof.draft.topic == Self.old.id && proof.draft.line.isEmpty, "\(proof.draft)")
        #expect(rows.map(\.was) == [.same("s0000000001"), .changed("s0000000002"), .gone("s0000000003")], "\(rows)")
        #expect(rows[1].cites == [.init(key: "x/9901", isWhole: false)], "\(rows[1])")
        let asked = proof.ask()
        #expect(proof.left == [1] && asked.contains("1. 花盆：口径 30 厘米起[2]"), "\(asked)")
        #expect(asked.contains("1. 原来：早点打掉\n   现在：长到 30 厘米再打") && asked.contains("2. 原来：朝南\n   拿掉了"), "\(asked)")
        #expect(!asked.contains("「放在」"), "改旧的一页不问放哪")
        let same = Self.proof(["花盆：口径 30 厘米起[1]", "侧枝：早点打掉。"])
        #expect(same.draft.isEmpty && !same.isNeeded && same.done().isEmpty, "\(same.draft)")
    }

    @Test("「拿去用」的那一份一样的不再写；换了字的换在原来那份上；只写了要改哪儿的接在说明后面；用户自己改过的不动") func handy() {
        func handy(_ more: String, his: Bool = false) -> [KeepDraft.Handy] {
            var old = Self.old
            if his { old.handy[0] = .init(id: old.handy[0].id, handy: old.handy[0].handy, isHis: true) }
            return Self.proof([], more: more, olds: [old]).draft.handy
        }
        func list(_ text: String) -> String { "## 每天看一眼\n\n```\n\(text)\n```" }
        #expect(handy(list("土面干了没有")).isEmpty && handy(list("叶子黄了没有"), his: true).isEmpty)
        #expect(handy(list("叶子黄了没有")) == [.init(id: "p0000000001", handy: .init(title: "每天看一眼", note: "照着勾", text: "叶子黄了没有"))])
        #expect(handy("## 每天看一眼\n\n- 第一条要早上看") == [.init(id: "p0000000001", handy: .init(title: "每天看一眼", note: "照着勾；第一条要早上看", text: "土面干了没有"))])
    }

    @Test("交来的是不是那一页：题目一样、一个是另一个的一截、小名字多半是那一页上的才算；讲别的是新的一页") func same() {
        func isSame(_ title: String, _ rows: [String]) -> Bool { Self.old.isSame(as: KeepPage(reading: Keep.page(rows, title: title))) }
        #expect(isSame("阳台种番茄", []) && isSame("种番茄", []) && isSame("养番茄的规矩", ["花盆：大", "侧枝：打", "浇水：早上"]))
        #expect(!isSame("搬家", ["箱子：小", "花盆：最后搬"]) && Self.proof(["箱子：小"], olds: []).draft.topic == nil)
    }

    @Test("旧的一页给它看的样子：一行一件事标着号，没出处的写 [补]，段落里的记号换成号，拿去用的放进代码框") func tells() {
        var old = Self.old, numbers = KeepNumbers()
        numbers.add("x/9902")
        numbers.add("x/9901")
        old.sections = [("怎么种", [.row(old.rows[0]), .row(old.rows[2]), .text("| 侧枝 | 打[^s0000000002] |")])]
        let told = old.told(numbers)
        #expect(told == "# 阳台种番茄\n\n盆要大\n\n## 怎么种\n- 花盆：口径 30 厘米起[2]\n- 朝哪边：朝南[补]\n| 侧枝 | 打[2][1] |\n\n## 每天看一眼\n照着勾\n\n```\n土面干了没有\n```", "\(told)")
    }

    // MARK: - 回原文里对

    @Test("原话要真在那一条里：抄对了条数写错的认它真在的那条；外文的带中文意思，中文的不用；编的退回去只重要那几行，再要时能改口；还是没有的算它补的") func quotes() throws {
        var proof = Self.proof(["浇水：早上浇[3]", "盆：越大越好[1]", "高矮：长到 30 厘米[1]", "多少：果子多一半[1]"], olds: [])
        #expect(proof.left == [1, 2, 3, 4] && proof.ask().contains("从这几个里挑一个，照抄：种菜、吃的"))
        proof.hear(try Self.fields([
            Keep.row(1, [(3, "Water tomatoes in the morning", "早上给番茄浇水")]), Keep.row(2, [(1, "盆倒是越大越好", "多写了意思")]),
            Keep.row(3, [(1, "长到一米高", "")]), Keep.row(4, [(1, "", "")]),
        ], more: #","放在":"「种菜」","图":["[3]",9]"#))
        let rows = proof.draft.sections[0].rows
        #expect(rows[0].cites.first?.quote?.zh == "早上给番茄浇水" && rows[1].cites.map(\.key) == ["x/9902"] && rows[1].cites[0].quote?.zh == nil, "\(rows)")
        #expect(proof.draft.trunk == "种菜" && proof.draft.shots == ["x/9903"])
        let again = proof.again()
        #expect(proof.left == [3, 4] && again.contains("[1] 里没有「长到一米高」这一句") && again.contains("一句原话都没有抄") && !again.contains("浇水："), "\(again)")
        proof.hear(try Self.fields([Keep.row(3, [(1, "苗长到三十厘米就打掉侧枝", "")], more: #""改成":"长到 30 厘米打侧枝","#)]))
        let draft = proof.done(), left = draft.sections[0].rows
        #expect(proof.left == [4] && left[2].text == "长到 30 厘米打侧枝" && left[3].cites.isEmpty && draft.dropped == 0, "\(left)")
    }

    @Test("抄对了原话、意思却和它相反的：不算那条说的，退回去照原话改；改了的算，不改的当它自己补的。只说到一部分的照样算，不算各自说全了") func against() throws {
        func row(_ number: Int, _ quote: String, _ match: String, _ change: String = "") -> String {
            Keep.row(number, [(1, quote, "")], more: change.isEmpty ? "" : #""改成":"\#(change)","#).replacing(#""合":"是""#, with: #""合":"\#(match)""#)
        }
        var proof = Self.proof(["秆：主秆留三四根[1]", "浇水：土面湿着也浇[1]", "花盆：口径三十厘米起，还要深[1]"], olds: [])
        proof.hear(try Self.fields([row(1, "只留一根主秆", "不是"), row(2, "土面干了再浇", "不是"), row(3, "花盆口径三十厘米起", "一部分")]))
        #expect(proof.left == [1, 2] && proof.again().contains("[1] 的原话「只留一根主秆」说的不是这样"), "\(proof.again())")
        proof.hear(try Self.fields([row(1, "只留一根主秆", "是", "只留一根主秆"), row(2, "", "")]))
        let rows = proof.done().sections[0].rows
        #expect(rows[0].text == "只留一根主秆" && rows.map { $0.cites.map(\.isWhole) } == [[true], [], [false]], "\(rows)")
    }

    @Test("抄错了一两个字的，认原文里真有的那一句，存的是原文的字；数变了、多了「不」的不认") func misspelt() throws {
        var proof = Self.proof(["秆：主秆只留一根[1]", "花盆：口径 30 厘米[1]", "浇水：天天浇一点[1]"], olds: [])
        proof.hear(try Self.fields([
            Keep.row(1, [(1, "苗长到三十厘米就打掉了侧枝，只留一根主秆", "")]), Keep.row(2, [(1, "花盆口径四十厘米起，小了根伸不开", "")]),
            Keep.row(3, [(1, "土面不干了再浇，一次浇透", "")]),
        ]))
        #expect(proof.left == [2, 3], "\(proof.again())")
        #expect(proof.draft.sections[0].rows[0].cites.first?.quote?.text == "苗长到三十厘米就打掉侧枝，只留一根主秆。", "\(proof.draft.sections[0].rows[0])")
    }

    @Test("没抄原话，可写的就是原文里的一句：算它的出处，带上的小名字去掉；换了说法又拿不出原话的，照原来写的那样") func verbatim() throws {
        var proof = Self.proof(["根：小了根伸不开[1]", "浇水：天天浇[1]", "秆：留一根主秆[1]"], olds: [])
        proof.hear(try Self.fields([
            Keep.row(1, [(1, "", "")]), Keep.row(2, [(1, "", "")], more: #""改成":"浇水：土面干了再浇，一次浇透","#),
            Keep.row(3, [(1, "", "")], more: #""改成":"留两根也行","#),
        ]))
        let rows = proof.done().sections[0].rows
        #expect(proof.left == [3] && rows[0].cites.first?.quote?.text == "小了根伸不开", "\(rows)")
        #expect(rows[1].text == "土面干了再浇，一次浇透" && rows[1].cites.map(\.key) == ["x/9901"], "\(rows[1])")
        #expect(rows[2].text == "留一根主秆" && rows[2].cites.isEmpty, "\(rows[2])")
    }

    @Test("数要在那几条、旧的一页、说过的话里找得到，找不到的那一行不写；题目写成一整句的另起一个短的，原来那句当一句话") func figures() throws {
        // 「花盆」是页上原来有的，改了说法、还是同一条说的，不再要原话；「盆底」是新的一行
        var proof = Self.proof(["花盆：口径 45 厘米[1]", "盆底：垫高 40 厘米[1]", "条数：一共 7 条[1]"])
        proof.hear(try Self.fields([Keep.row(2, [(1, "花盆口径三十厘米起", "")]), Keep.row(3, [(1, "一次浇透", "")])]))
        #expect(proof.left == [2] && proof.again().contains("40 厘米在原话那几条里找不到"), "\(proof.again())")
        let draft = proof.done()
        #expect(draft.dropped == 2 && draft.sections[0].rows.map(\.label) == ["条数"], "\(draft)")

        let whole = KeepPage(reading: "# 阳台上种番茄，最要紧的是盆要够大、够深\n\n## 怎么种\n- 朝南")
        var long = KeepProof(whole, olds: [], numbers: .init(), materials: [], talk: "", trunks: ["种菜"], home: "种菜")
        #expect(long.ask().contains("「题目」"))
        long.hear(try Self.fields([], more: #","题目":"「种番茄」""#))
        #expect(long.done().name == "种番茄" && long.done().line == "阳台上种番茄，最要紧的是盆要够大、够深", "\(long.draft)")
    }

    // MARK: - 写进知识树以后

    /// 收着这几条的资料库里写一页，回它的号
    private static func written(_ library: Library, _ rows: [KeepDraft.Row], head: [String] = []) async throws -> String {
        let line = try await library.hearKeep([1], topic: nil), talk = try await library.keepTalk(of: line.id)
        let draft = KeepDraft(name: "种番茄", line: "盆要大", trunk: "种菜", sections: [.init(name: "花盆", rows: rows, head: head)])
        return try #require(try await library.finishKeep(draft, talk, by: line.id, [.init(said: line.said, answer: "看法")], model: "甲", seen: ["x/9901"])).topic
    }

    private static func cite(_ text: String, _ quote: String) -> KeepDraft.Cite { .init(key: "x/9901", quote: QuoteFinder(text).kept(quote)) }

    @Test("聊出来的一页只在聊的时候改：用户改了表里的一句，开着「存进来就读」的那条老路也不来重写它、不给它排结论") func staysTalked() async throws {
        let library = try KnowledgeLibraryTests.library(), text = "阳台种番茄，盆要大，口径三十厘米起"
        try await KnowledgeLibraryTests.keep(library, "9901", text)
        let page = try await Self.written(library, [
            .init(label: "口径", text: "口径，30 厘米起", cites: [Self.cite(text, "口径三十厘米起")], cells: ["口径", "30 厘米起"]),
            .init(label: "材质", text: "材质，陶的", cells: ["材质", "陶的"]),
        ], head: ["看什么", "怎么选"])
        let topic = try await library.knowledgeTopic(page), table = try #require(topic.rest.paragraphs.first)
        #expect(table.text.hasPrefix("| 看什么 | 怎么选 |\n| --- | --- |\n| 口径 | 30 厘米起[^") && topic.rest.claims.map(\.mark) == [.single, .opinion], "\(table)")
        _ = try await KnowledgeTreeTests.change(library, .init(op: .edit, id: topic.rest.claims[0].id, field: "text", text: "口径 40 厘米起"))
        #expect(try await library.knowledgeTopic(page).rest.paragraphs.first?.stale == true, "检查自己的准备：那张表该重写了")
        let waits = try await library.withKnowledge { store in try (store.unwritten(limit: 9), store.unwritten(in: page)) }
        #expect(waits.0.isEmpty && waits.1.isEmpty, "\(waits)")
        let others = try await (library.nextToLayOut(), library.nextTop())
        #expect(others.0 == nil && others.1 == nil, "\(others)")
    }

    // MARK: - 收藏里又有几条相关的

    @Test("整理以后又存了讲同一件事的：打开那一页算一回，写得出是哪几条；整理以前存的、不相干的、废纸篓里的不算；聊的时候也找得到它们和那一页") func tellsMore() async throws {
        let clock = TestClock(), ready = try await SemanticSearchTests.Ready.start(concepts: ["番茄": 0, "侧枝": 0, "搬家": 1], clock: clock)
        defer { ready.stop() }
        let library = ready.agent.agent.library
        func save(_ id: String, _ text: String) async throws {
            clock.advance(seconds: 60)
            try await KnowledgeLibraryTests.keep(library, id, text)
        }
        try await save("9901", "阳台种番茄，盆要大")
        try await save("9902", "番茄侧枝早点打")
        clock.advance(seconds: 60)
        let page = try await Self.written(library, [.init(text: "盆要大", cites: [Self.cite("阳台种番茄，盆要大", "盆要大")])])
        func more() async throws -> [Int64]? {
            try WindowAPI.decoder.decode(Knowledge.Topic.self, from: try await ready.agent.get("\(KnowledgeAPI.topic)?id=\(page)").data).rest.more
        }
        #expect(try await more() == nil)
        try await save("9903", "番茄要多晒太阳")
        try await save("9904", "搬家时书装小箱")
        try await save("9905", "番茄怎么留种")
        _ = try await library.trash(.init(ids: [5], trashed: true))
        try await SemanticSearchTests().settled(ready.agent)
        var found: [Int64]?
        for _ in Patience() {
            found = try await more()
            if found != nil { break }
            try await Task.sleep(for: .milliseconds(20))
        }
        #expect(found == [3], "\(String(describing: found))")

        let near = await ready.agent.agent.assistant.hands.near(try await library.keepHeads([3]), besides: [3])
        #expect(Set(near.near) == ["x/9901", "x/9902"] && near.pages == [page], "\(near)")
        #expect(await ready.agent.agent.assistant.hands.near(try library.keepHeads([4]), besides: [4]) == .init(), "不相干的页不拿来对")
    }
}
