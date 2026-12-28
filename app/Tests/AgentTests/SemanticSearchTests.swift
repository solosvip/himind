import Foundation
import Shared
import Testing
@testable import Agent

// 按意思搜（搜索第 05 张，规格 .scratch/搜索/spec.md 用户故事 4、8～11、13、19）：新存的马上切段算向量，输入一句话按意思排出收藏，
// 和一字不差搜到的合在一起排，一字不差的人名、@账号排最前；不勾「含评论」评论不比；第一次搜要加载模型时先说「正在准备」。
// 下载对着本机的假下载源（FakeModelServer），向量服务用假的（工具/全链路检查/假向量服务.py）；要看「意思相近的排前面」时
// 往模型文件夹放一份「概念.json」（词 → 第几维），假向量服务照它算，谁和谁像是检查定的。推文全是编的。
@Suite struct SemanticSearchTests {
    typealias T = FakeTweets

    /// 「记忆」「memory」「回想」是一个意思（第 0 维），「画画」第 1 维，「跑步」第 2 维；一个都没有的在第 3 维（和谁都不像）
    static let concepts = ["记忆": 0, "memory": 0, "回想": 0, "画画": 1, "跑步": 2]

    @Test("存一条马上切段算好：第一条和推文串连成一段、评论单独标、不放名字和账号，算的时候不带检索指令；重新抓取多了评论再算一回")
    func computesOnSave() async throws {
        let ready = try await Ready.start()
        defer { ready.stop() }
        let agent = ready.agent
        let conversation = [
            T.tweet("100", handle: "alice", name: "爱丽丝", text: "讲长记忆的一篇：把旧对话压成几句摘要"),
            T.tweet("101", handle: "alice", name: "爱丽丝", text: "@alice 第二条：要用时再找回来", replyTo: "100"),
            T.tweet("102", handle: "bob", name: "鲍勃", text: "@alice 这个思路和我们组的一样", replyTo: "100"),
            T.tweet("103", handle: "alice", name: "爱丽丝", text: "@bob 欢迎来交流一下", replyTo: "102"),
        ]
        _ = try await agent.post("/v1/collect", T.collect(root: "100", conversation))
        try await settled(agent)
        let stored = try await passages(agent, 1)
        #expect(stored.filter { !$0.comment }.map(\.text) == ["讲长记忆的一篇：把旧对话压成几句摘要\n第二条：要用时再找回来"],
                "第一条和推文串连成一段（作者一口气说的一件事）：\(stored)")
        #expect(stored.filter(\.comment).map(\.text) == ["这个思路和我们组的一样\n欢迎来交流一下"], "评论一条条攒成一段、单独标：\(stored)")
        #expect(!stored.contains { $0.text.contains("爱丽丝") || $0.text.contains("鲍勃") }, "防：名字算进意思里，搜什么都先出这个人")
        #expect(try await agent.agent.library.semanticQueued() == 0, "算好了从队伍里拿掉")
        let calls = try ready.embedCalls()
        #expect(calls.last == LocalModelTests.Embedded(texts: stored.map(\.text), instruction: nil), "收藏的段不带检索指令（只有搜的那句带）：\(calls)")

        // 重新抓取多了一条评论：再算一回，换掉原来的
        let newer = T.tweet("104", handle: "carol", text: "@alice 第三个人的评论来了", replyTo: "100")
        _ = try await agent.post("/v1/collect", T.collect("refresh", root: "100", conversation + [newer]))
        try await until { try await passages(agent, 1).contains { $0.text.contains("第三个人的评论来了") } }
        #expect(try await passages(agent, 1).filter(\.comment).count == 1, "防：重新抓取以后旧的几段还留着，同一条比两回")
    }

    @Test("意思相近的排前面（中文搜得到英文）；两边都搜到的最前；不勾「含评论」评论不比，勾了评论里像的也排上来；一字不差的作者排最前（人名加一句描述也认）；只在范围里搜，废纸篓里的不出；搜过以后新存的照样搜得到；向量服务出错只排关键词搜到的")
    func ranks() async throws {
        let ready = try await Ready.start(concepts: Self.concepts)
        defer { ready.stop() }
        let agent = ready.agent
        let saves: [(String, String, String?, String, [JSONValue])] = [
            ("500", "ann", nil, "How LLM memory works: summarise old chats into notes", []),
            ("600", "ben", nil, "画画入门：怎么练线条和阴影", []),
            ("700", "cat", nil, "今天跑步五公里，腿很酸", [T.tweet("701", handle: "dan", text: "@cat 这让我回想起高中的时候", replyTo: "700")]),
            ("800", "eve", nil, "长记忆这个说法我第一次听到", []),
            // 打 @账号搜：账号是 zhou_note 的这条正文里没有这个词；下一条正文里有、又是新存的，不按人名排的话它在前面
            ("900", "zhou_note", "小周", "今天又去跑步了", []),
            ("1000", "fay", nil, "zhou_note 说过的话我都留着", []),
        ]
        for (id, handle, name, text, comments) in saves {
            _ = try await agent.post("/v1/collect", T.collect(root: id, [T.tweet(id, handle: handle, name: name, text: text)] + comments))
        }
        try await settled(agent)
        #expect(try await agent.agent.library.semanticComputed() == saves.count + 1, "每条一段正文，跑步那条多一段评论")

        // 「长记忆」：讲 memory 的英文那条一个字都对不上，照样排第二；一字不差也搜得到的那条最前
        let plain = try await search(agent, "长记忆")
        #expect(Array(plain.items.map(\.id).prefix(2)) == [4, 1], "\(plain.items.map(\.id))")
        #expect(plain.hits[0].exact && plain.hits[0].part == .body)
        #expect(!plain.hits[1].exact && plain.hits[1].part == .body && plain.hits[1].text?.contains("memory") == true, "防：只认得一字不差的，英文原文搜不到")
        let run = try #require(plain.hits.first { $0.id == 3 })
        #expect(run.part == .body && plain.items.map(\.id).firstIndex(of: 3)! > 1, "防：不勾含评论，评论里一句「回想起」就把跑步那条顶上来：\(plain.hits)")

        // 含评论：评论里像的那条排上来，标着是评论里的哪一段
        let withComments = try await search(agent, "长记忆", "&comments=1")
        #expect(Array(withComments.items.map(\.id).prefix(3)) == [4, 3, 1], "\(withComments.items.map(\.id))")
        #expect(withComments.hits[1].part == .comment && withComments.hits[1].text?.contains("回想起高中") == true)

        // 打的是作者的 @账号：这个作者的排最前，哪怕别的那条两边都搜得到（又新、意思上也最像）
        let named = try await search(agent, "zhou_note")
        #expect(Array(named.items.map(\.id).prefix(2)) == [5, 6], "一字不差的 @账号排最前：\(named.items.map(\.id))")
        #expect(try await search(agent, "@zhou_note").items.first?.id == 5, "带 @ 的一样")
        #expect(try await search(agent, "小周").items.first?.id == 5, "名字也一样")
        let both = try await search(agent, "ann 长记忆")
        #expect(Array(both.items.map(\.id).prefix(2)) == [1, 4], "人名加一句描述：这个人的排前面，没有两边都对上的也认：\(both.items.map(\.id))")

        // 范围：只在这个作者的里搜；挪进废纸篓的不出
        #expect(try await search(agent, "长记忆", "&source=x&author=u-ann").items.map(\.id) == [1])
        _ = try await agent.post(TrashAPI.trash, .object(["ids": .array([.int(4)]), "trashed": .bool(true)]), origin: nil)
        let afterTrash = try await search(agent, "长记忆")
        #expect(!afterTrash.items.contains { $0.id == 4 } && afterTrash.items.first?.id == 1, "防：扔掉的还搜得出来：\(afterTrash.items.map(\.id))")
        #expect(afterTrash.items.count <= SemanticAPI.maxResults && afterTrash.items.count == afterTrash.hits.count)

        // 搜过以后（内存里那一整块读好了）再存一条：只换改过的那条，照样搜得到
        _ = try await agent.post("/v1/collect", T.collect(root: "1100", [T.tweet("1100", handle: "gus", text: "那些回想起来的记忆")]))
        try await settled(agent)
        #expect(try await search(agent, "长记忆").items.contains { $0.id == 7 }, "防：内存里那一整块没跟上，新存的搜不到")

        // 向量服务出错：不报错，只排关键词搜到的；好了又按意思排
        let broken = ready.model.appending(path: "算不成.txt")
        try Data().write(to: broken)
        let fallback = try await search(agent, "跑步")
        #expect(fallback.items.map(\.id) == [5, 3] && fallback.hits.allSatisfy(\.exact), "防：向量服务一出错整个搜索都不出东西：\(fallback.hits)")
        try FileManager.default.removeItem(at: broken)
        #expect(try await search(agent, "长记忆").hits.contains { !$0.exact }, "好了又按意思搜")
    }

    @Test("第一次搜要加载模型：先回「正在准备」、叫它起来，带 wait 的等它起好再搜；关掉语义搜索只排关键词搜到的、新存的不算；删掉模型连算好的一起删")
    func preparingOffAndDelete() async throws {
        let ready = try await Ready.start(embeddingIdle: .seconds(1))
        defer { ready.stop() }
        let agent = ready.agent
        _ = try await agent.post("/v1/collect", T.collect(root: "100", [T.tweet("100", text: "讲长记忆的一篇笔记")]))
        try await settled(agent)
        #expect(try await agent.agent.library.semanticComputed() == 1)
        _ = try await agent.semanticUntil { !$0.running }

        let first = try await search(agent, "长记忆的笔记", wait: false)
        #expect(first == SemanticAPI.Results(preparing: true, items: [], hits: []), "\(first)")
        let again = try await search(agent, "长记忆的笔记")
        #expect(!again.preparing && again.items.map(\.id) == [1] && again.hits[0].part == .body)

        // 关掉：照样回，只是关键词搜到的；新存的不进队伍
        try await agent.act(.off)
        let off = try await search(agent, "长记忆", wait: false)
        #expect(!off.preparing && off.items.map(\.id) == [1] && off.hits == [SemanticAPI.Hit(id: 1, part: nil, text: nil, exact: true)], "\(off)")
        #expect(try await search(agent, "笔记本").items.isEmpty, "关着时意思像也不出（一字不差的才出）")
        _ = try await agent.post("/v1/collect", T.collect(root: "200", [T.tweet("200", text: "关着时存的这一条")]))
        #expect(try await agent.agent.library.semanticQueued() == 0, "防：关着也起向量服务算")

        // 删掉模型：算好的一起删
        try await agent.act(.delete)
        #expect(try await agent.agent.library.semanticComputed() == 0, "防：删了模型，几万段向量还白占着地方")
        #expect(try await passages(agent, 1).isEmpty)
    }

    @Test("拒收：没写搜什么、写了未读标星或废纸篓、含评论和 wait 只认 1；插件那边（带 Origin）不收")
    func rejects() async throws {
        let agent = try await TestAgent.start()
        defer { agent.stop() }
        for (query, error) in [
            ("q=%20", "q 要写搜什么"),
            ("q=a&filter=unread", "按意思搜不分未读、标星，也不搜废纸篓"),
            ("q=a&trash=1", "按意思搜不分未读、标星，也不搜废纸篓"),
            ("q=a&comments=2", nil),
            ("q=a&wait=yes", nil),
        ] as [(String, String?)] {
            let reply = try await agent.get("\(SemanticAPI.path)?\(query)")
            #expect(reply.status == 400, "\(query)：\(reply.body)")
            if let error { #expect(reply.body["error"].string == error, "\(query)") }
        }
        #expect(try await agent.get("\(SemanticAPI.path)?q=a", origin: TestAgent.pluginOrigin).status == 403)
        let off = try await search(agent, "虚构", wait: false)
        #expect(!off.preparing && off.items.isEmpty, "没下模型：照样回，只是关键词搜到的（这里一条都没存）")
    }

    @Test("三边消息样例：排好的一串、只有一字不差的、正在准备、比较接近的、一条都没有的、命中画面的、能搜的数，读得进写得出和样例一样；网页发的几条请求后台读得懂")
    func samples() async throws {
        let file = URL(filePath: #filePath).deletingLastPathComponent().deletingLastPathComponent().appending(path: "Samples/WindowMessages.json")
        let samples = try JSONSerialization.jsonObject(with: Data(contentsOf: file)) as? [String: Any] ?? [:]
        for name in ["semanticResults", "semanticExactOnly", "semanticPreparing", "semanticUpdating", "semanticPaused", "semanticNear", "semanticNothing",
                     "semanticPictures"] {
            let sample = try #require(samples[name], "\(name)")
            let decoded = try Self.decoder.decode(SemanticAPI.Results.self, from: JSONSerialization.data(withJSONObject: sample))
            // 防：后台改了字段名、没有的写不写（part、text 只有意思上搜到的才写），网页读不出搜到的是哪一段
            #expect(try JSONSerialization.jsonObject(with: WindowAPI.listEncoder.encode(decoded)) as? NSDictionary == sample as? NSDictionary, "\(name)")
        }
        let parsed = try Self.decoder.decode(SemanticAPI.Results.self, from: JSONSerialization.data(withJSONObject: samples["semanticResults"]!))
        #expect(parsed.hits.map(\.part) == [.body, .comment] && parsed.hits.map(\.id) == parsed.items.map(\.id))
        let pictures = try Self.decoder.decode(SemanticAPI.Results.self, from: JSONSerialization.data(withJSONObject: samples["semanticPictures"]!))
        #expect(pictures.hits.first?.media == SemanticAPI.Hit.Media(kind: .video, name: "6.mp4", second: 64, comment: false, tile: 4,
                                                                    thumb: "himind://files/thumb/7/5.webp?v=1731301234"))
        let counts = try #require(samples["semanticMediaCounts"])
        let decodedCounts = try JSONDecoder().decode(SemanticAPI.MediaCounts.self, from: JSONSerialization.data(withJSONObject: counts))
        #expect(try JSONSerialization.jsonObject(with: JSONEncoder().encode(decodedCounts)) as? NSDictionary == counts as? NSDictionary)

        let agent = try await TestAgent.start()
        defer { agent.stop() }
        let web = try #require(samples["webToShell"] as? [String: [String: Any]])
        for name in ["requestSemantic", "requestSemanticWait", "requestSemanticPictures", "requestSemanticMedia"] {
            let sample = try #require(web[name])
            let reply = try await agent.send(sample["method"] as! String, sample["path"] as! String, origin: nil)
            #expect(reply.status == 200, "\(name)：\(reply.body)")
        }
    }

    // MARK: - 小工具

    /// 下好、开着语义搜索的后台（下的是假模型）；concepts 写了就放进模型文件夹，假向量服务照它算；downloadMedia 同 TestAgent
    struct Ready {
        let agent: TestAgent
        let fake: FakeModelServer

        static func start(concepts: [String: Int]? = nil, embeddingIdle: Duration = .seconds(600), clock: TestClock? = nil,
                          machine: TestMachine? = nil, queueSlowPause: Duration = .seconds(1), downloadMedia: Bool = true) async throws -> Ready {
            let fake = try FakeModelServer.start()
            let agent = try await TestAgent.start(clock: clock, downloadMedia: downloadMedia, semanticSources: fake.sources(), embeddingIdle: embeddingIdle,
                                                  machine: machine, queueSlowPause: queueSlowPause)
            let ready = Ready(agent: agent, fake: fake)
            do {
                try await agent.act(.download)
                _ = try await agent.semanticUntil { $0.state == .ready && $0.on }
                if let concepts { try JSONEncoder().encode(concepts).write(to: ready.model.appending(path: "概念.json")) }
            } catch {
                ready.stop()
                throw error
            }
            return ready
        }

        var model: URL { agent.library.appending(path: "模型/Tiny-Embedding") }

        func embedCalls() throws -> [LocalModelTests.Embedded] { try LocalModelTests().embedCalls(model) }

        func stop() {
            agent.stop()
            fake.stop()
        }
    }

    /// 列表那一行写的是下划线的字段名（WindowAPI.Item 自己写的），读回来照窗口接口的读法
    static var decoder: JSONDecoder { WindowAPI.decoder }

    /// 窗口要的按意思搜（不带 Origin）；wait 默认带上（等向量服务起好再搜）
    func search(_ agent: TestAgent, _ q: String, _ more: String = "", wait: Bool = true) async throws -> SemanticAPI.Results {
        let encoded = q.addingPercentEncoding(withAllowedCharacters: .alphanumerics)!
        let reply = try await agent.get("\(SemanticAPI.path)?q=\(encoded)\(more)\(wait ? "&wait=1" : "")")
        guard reply.status == 200 else { throw RawHTTP.Failure(description: "按意思搜回了 \(reply.status)：\(reply.body)") }
        return try Self.decoder.decode(SemanticAPI.Results.self, from: reply.data)
    }

    /// 一条收藏算好的几段（照先后）
    func passages(_ agent: TestAgent, _ id: Int64) async throws -> [Contents.Passage] {
        var all: [Contents.Passage] = []
        while let one = try await agent.agent.library.semanticPassage(item: id, seq: Int64(all.count)) { all.append(one) }
        return all
    }

    /// 排着马上算的都算完了（存的时候就排上了，算好存进去才从队伍里拿掉）
    func settled(_ agent: TestAgent) async throws {
        try await until { try await agent.agent.library.semanticQueued() == 0 }
    }

    /// 等到条件成立
    func until(_ condition: @Sendable () async throws -> Bool) async throws {
        for _ in Patience() {
            if try await condition() { return }
            try await Task.sleep(for: .milliseconds(50))
        }
        Issue.record("\(Patience.ranOut)")
        throw CancellationError()
    }
}

// 切段和比向量（纯算的部分，不起后台）
struct PassagesTests {
    @Test("切段：短的一块一段；长的先照换行、再照句子切，一段不超过 800 字；太短的（👍、哈哈）不算；评论攒成段，最多 8 段")
    func split() {
        #expect(Passages.make(body: ["一句短短的正文", "👍", "  "], comments: []) == [.init(text: "一句短短的正文")])
        let long = (1...60).map { "第\($0)句话写得比较长一些，用来凑够切段的长度。" }.joined()
        let pieces = Passages.split(long)
        #expect(pieces.count > 1 && pieces.allSatisfy { $0.count <= Passages.maxCharacters } && pieces.joined() == long, "防：切丢了字、切出超长的一段")
        #expect(Passages.split(String(repeating: "字", count: 2000)).allSatisfy { $0.count <= Passages.maxCharacters }, "一句都放不下的硬切")
        let comments = (1...200).map { _ in String(repeating: "评论", count: 150) }
        let made = Passages.make(body: [], comments: comments)
        #expect(made.count == Passages.maxComments && made.allSatisfy(\.comment), "防：几百条评论的收藏算上几百回")
        #expect(Passages.make(body: [], comments: ["好文章收藏了", "谢谢分享这个"]).map(\.text) == ["好文章收藏了\n谢谢分享这个"])
    }

    @Test("比向量：每条取最像的那段；不含评论时评论那几段不比；一样像的编号大的在前")
    func best() {
        let rows: [(Int64, Int32, Bool, [Float])] = [
            (1, 0, false, [1, 0]), (1, 1, true, [0, 1]),
            (2, 0, false, [0.6, 0.8]),
            (3, 0, true, [0, 1]),
            (4, 0, false, [1, 0]),
        ]
        let matrix = SemanticMatrix(dimensions: 2, items: rows.map(\.0), seqs: rows.map(\.1), comments: rows.map(\.2),
                                    vectors: rows.flatMap { $0.3.map(Float16.init) }, generation: 1)
        let body = matrix.best([0, 1], comments: false, limit: 10)
        #expect(body.map(\.item) == [2, 4, 1], "评论那几段不比：\(body)")
        let all = matrix.best([0, 1], comments: true, limit: 10)
        #expect(all.map(\.item) == [3, 1, 2, 4] && all[1].seq == 1, "同一条几段取最像的那段：\(all)")
        #expect(matrix.best([0, 1], comments: true, limit: 2).count == 2)
        #expect(matrix.best([1, 0], comments: false, among: [2], limit: 1).map(\.item) == [2], "先照范围过一遍再挑：范围里那条不够像也挑得到")
    }

    @Test("语义索引：半截的文件打开时删掉重建；改过的几条记着，内存里那一整块只换它们（换掉的那段不再比），删过了整块重读")
    func index() throws {
        let folder = TestTemp.root.appending(path: "semantic-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: folder) }
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try Data("这不是数据库，是备份时拍到的半截".utf8).write(to: folder.appending(path: SemanticIndex.fileName))
        let index = try SemanticIndex(folder: folder)
        #expect(try index.computed() == 0, "防：打不开就一直起不来")
        func save(_ item: Int64, _ vector: [Float]) throws {
            try index.enqueue([item], urgent: true)
            let job = try #require(try index.next())
            #expect(try index.store(job, [(Contents.Passage(text: "第 \(item) 条"), SemanticIndex.encode(vector))]))
        }
        try save(1, [1, 0])
        var matrix = try index.matrix(dimensions: 2)
        let start = matrix.generation
        try save(2, [1, 0])
        try save(1, [0, 1])
        let changed = try #require(index.changed(since: start))
        #expect(changed == [1, 2])
        matrix.replace(changed, with: try index.matrix(of: changed, dimensions: 2))
        let found = matrix.best([1, 0], comments: false, limit: 10)
        #expect(found.map(\.item) == [2, 1] && found[1].score == 0, "防：第 1 条换了向量，旧的那段还在比：\(found)")
        #expect(matrix.count == 2, "换掉的攒多了挤掉")
        try index.removeAll()
        #expect(index.changed(since: start) == nil, "删过了记不到改了哪几条：整块重读")
    }
}
