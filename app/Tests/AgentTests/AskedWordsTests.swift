import Foundation
import Shared
import Testing
@testable import Agent

// 打的是一句话时怎么找（搜索第 10 张）：拆开了按字找，给出来的那一段从答案前后截。字全是编的。
@Suite struct AskedWordsTests {
    typealias T = FakeTweets
    let semantic = SemanticSearchTests()

    /// 一篇讲好几件不相干的事：问的那件在中间
    static let list = """
        这周读到的几件事
        阳台上的薄荷剪到只剩两节，十天又长满一盆，关键是别让土干透。
        老式收音机的旋钮松了，拿一小段热缩管套上去就不打滑，比胶水干净。
        有人把奶奶留下的脚踏缝纫机改成了书桌，桌面用的是旧门板，连打磨带上漆一共花了三百六十块，两个周末做完。
        冬天骑车手冷，在手套里再套一层薄丝袜，比换厚手套管用。
        """

    @Test("拆成五截以上才算一句话；一两个词、人名、@账号不算（窗口那边 query.test.ts 是同一组例子）；虚字不拿去找")
    func sentences() throws {
        for one in ["旧自行车改电动要花多少钱", "how to fix an old bike", "周老师 讲长记忆那篇", "机器学习入门"] { #expect(AskedWords(one) != nil, "\(one)") }
        for one in ["提示词工程", "自行车 电动", "@zhou_note", "GPT-4o 价格", "人工智能", "", "？！"] { #expect(AskedWords(one) == nil, "\(one)") }
        let asked = try #require(AskedWords("缝纫机改成书桌要花多少钱"))
        #expect(asked.words.contains("缝纫") && asked.words.contains("书桌") && !asked.words.contains("多少"), "\(asked.words)")
        #expect(asked.singles.contains("机") && !asked.singles.contains("多"), "\(asked.singles)")
    }

    @Test("截出来的是答案前后那几句：不停在篇名上；从一句的开头起；两头截了的写「…」；作者名字那一行不算；一截都没对上是 nil")
    func excerpts() throws {
        let asked = try #require(AskedWords("缝纫机改书桌一共花了多少钱"))
        let part = try #require(asked.excerpt(of: Self.list, length: 70))
        #expect(part.contains("三百六十块") && part.hasPrefix("…有人把奶奶留下的") && part.hasSuffix("…") && part.count <= 72, "\(part)")
        // 篇名里也写着「缝纫机」「书桌」，正文里到处都是：越是满篇都有的，越不拿它定位
        let titled = "缝纫机改书桌全记录\n" + String(repeating: "缝纫机改书桌之前先量尺寸，记在本子上。", count: 30) + "\n算下来一共花了三百六十块。\n" + String(repeating: "书桌晾两天再用。", count: 40)
        #expect(asked.excerpt(of: titled, length: 80)?.contains("三百六十块") == true)
        let named = "缝纫机改书桌的老周\n今天说说怎么给缝纫机上油。"
        #expect(asked.excerpt(of: named, length: 80, skipping: ["缝纫机改书桌的老周"]) == "今天说说怎么给缝纫机上油。")
        #expect(asked.excerpt(of: "👍 dry run", length: 80) == nil)
        // 大小写不分，截出来的照原样
        let english = try #require(AskedWords("how much did the old sewing table cost"))
        #expect(english.excerpt(of: "Notes\nThe Sewing Table: 360 in all", length: 80)?.contains("Sewing Table: 360") == true)
    }

    @Test("算向量前切短：一段不过 250 字，一个字都不丢；头一段整段也留着、排最前；短的、画面照旧")
    func shortened() {
        let long = Passages.make(body: ["怎么修一把旧椅子\n" + (1...60).map { "第\($0)步要做的事写在这里，慢慢来别着急。" }.joined(separator: "\n")],
                                 comments: [String(repeating: "评论里说的话。", count: 60)])
        let image = Contents.Passage(text: "", media: .init(kind: .image, path: "图片/1.webp"))
        let small = Passages.shortened(long + [image])
        #expect(small.first == long.first, "防：相近的项目照头一段比，切短了就和以前比不到一起")
        let body = small.dropFirst().filter { !$0.comment && $0.media == nil }
        #expect(body.count > 3 && body.allSatisfy { $0.text.count <= Passages.short }, "\(body.map(\.text.count))")
        #expect(body.map(\.text).joined(separator: "\n") == long.filter { !$0.comment }.map(\.text).joined(separator: "\n"), "切丢了字")
        #expect(small.filter(\.comment).count > 1 && small.last == image, "\(small)")
        #expect(Passages.shortened([.init(text: "一句短短的正文")]) == [.init(text: "一句短短的正文")])
        let page = Passages.shortened([.init(text: "头一段"), .init(text: String(repeating: "第三页上的话。", count: 60), page: 3)])
        #expect(page.count > 2 && page.dropFirst().allSatisfy { $0.page == 3 }, "PDF 切短以后还记得在第几页：\(page)")
    }

    @Test("以前切得长的：开库时都当没算过、照新的切法重算，算完以前照样搜得到；只这么一回")
    func upgrades() throws {
        let folder = TestTemp.root.appending(path: "semantic-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: folder) }
        do {
            let index = try SemanticIndex(folder: folder)
            try index.enqueue([1], urgent: true)
            let job = try #require(try index.next())
            #expect(try index.store(job, [(Contents.Passage(text: "以前的一长段"), SemanticIndex.encode([1, 0]))]))
        }
        #expect(try SemanticIndex(folder: folder).known(1...1) == [1], "照新的切法算过的，再打开不重来")
        try SQLite(path: folder.appending(path: SemanticIndex.fileName).path).execute("PRAGMA user_version = 0")
        let index = try SemanticIndex(folder: folder)
        #expect(try index.known(1...1).isEmpty, "防：旧的长段一直留着，问细节还是搜不到")
        #expect(try index.matrix(dimensions: 2).count == 1, "算完以前旧的照样在")
    }

    /// 没开语义搜索：两篇讲好几件事的，和一篇满是家常话、什么都沾一点的
    private func keep(_ agent: TestAgent) async throws {
        let chatter = (1...40).map { "第\($0)天，今天也是要花一点时间把家里收拾收拾的一天，钱花了多少没有记。" }.joined(separator: "\n")
        for (id, handle, text) in [("100", "ann", Self.list), ("200", "ben", "怎么给盆栽换土\n先把旧土抖掉一半，根须修一修，再换进新土。"), ("300", "cat", chatter)] {
            _ = try await agent.post("/v1/collect", T.collect(root: id, [T.tweet(id, handle: handle, text: text)]))
        }
    }

    @Test("没开语义搜索，一整句话也找得到：那条排最前，列表那一行和给出来的那一段里都写着答案；没收过的不列；整句写着的照旧最前；范围照管")
    func wordsOnly() async throws {
        let agent = try await TestAgent.start()
        defer { agent.stop() }
        try await keep(agent)
        let found = try await semantic.search(agent, "脚踏缝纫机改书桌要花多少钱")
        #expect(found.items.first?.id == 1 && found.hits.first?.exact == false && found.near == nil, "\(found.items.map(\.id))")
        #expect(found.items.first?.snippet?.contains("三百六十块") == true, "\(found.items.first?.snippet ?? "没有")")
        #expect(found.hits.first?.text?.contains("三百六十块") == true && found.hits.first?.part == .body)
        #expect(try await semantic.search(agent, "潜水表的表带怎么换").items.isEmpty, "没收过的照旧说没有")
        #expect(try await semantic.search(agent, "脚踏缝纫机改书桌要花多少钱", "&source=x&author=u-ben").items.isEmpty, "防：只在这个作者里搜，别人的也出来")
        let whole = try await semantic.search(agent, "冬天骑车手冷")
        #expect(whole.items.map(\.id) == [1] && whole.hits[0].exact, "\(whole.hits)")
        #expect(try await semantic.search(agent, "缝纫机").hits.map(\.exact) == [true], "一个词还是一字不差地找")
    }
}
