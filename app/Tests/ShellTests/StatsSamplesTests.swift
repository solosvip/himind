import Foundation
import Shared
import Testing
@testable import Shell

// 设置「统计」的消息样例（app/Tests/Samples/WindowMessages.json 的 stats 和 webToShell 里的 requestStats，统计页第 01 张）：
// 后台写出来的统计和样例一样；网页要统计，外框读得懂、转得过去。和 WindowMessageSamplesTests 同一组，单放一个文件（那个文件快 500 行了）。
extension WindowMessageSamplesTests {
    @Test("统计（统计页第 01～05 张）：后台写出来的和样例一样（作者和作者目录的写法一样，没下好头像的不写 avatar；媒体四种照顺序；AI 处理；知识库；后台开了多久、重启几次）；网页要统计外框转得过去")
    func stats() throws {
        let days = [8, 14, 6, 11, 22, 17, 9, 4, 13, 19, 25, 31, 12, 7, 5, 16, 21, 18, 27, 10, 3, 9, 15, 38, 24, 13, 20, 11, 17, 12]
        let amu = AuthorAPI.Author(id: "123456", name: "工具箱阿木", handle: "amu_tools", avatar: "himind://files/avatar/x/123456?v=1731301234", initials: "gjxam",
                                   letter: "G", count: 214, lastSaved: Date(timeIntervalSince1970: 1_794_272_400), pinned: true)
        let quiet = AuthorAPI.Author(id: "gh_quiet", name: "纸上谈兵", handle: "gh_quiet", avatar: nil, initials: "zstb", letter: "Z", count: 121,
                                     lastSaved: Date(timeIntervalSince1970: 1_794_186_000), pinned: false)
        let stats = StatsAPI.Stats(
            saved: StatsAPI.Periods(today: 12, week: 86, month: 342, year: 2918, all: 4286), days: days,
            sources: [StatsAPI.SourceCounts(source: "x", saved: StatsAPI.Periods(today: 9, week: 61, month: 248, year: 2101, all: 3102)),
                      StatsAPI.SourceCounts(source: "wechat", saved: StatsAPI.Periods(today: 3, week: 25, month: 94, year: 817, all: 1184))],
            tidy: StatsAPI.Tidy(unread: 1204, starred: 187, unsorted: 963, trashed: 24, categories: 14, authors: 326),
            topAuthors: [StatsAPI.TopAuthor(source: "x", author: amu), StatsAPI.TopAuthor(source: "wechat", author: quiet)],
            media: StatsAPI.Media(kinds: [StatsAPI.MediaCounts(name: "image", stored: 18240, remote: 312, failed: 46),
                                          StatsAPI.MediaCounts(name: "clip", stored: 402, remote: 18, failed: 3),
                                          StatsAPI.MediaCounts(name: "video", stored: 1136, remote: 529, failed: 37),
                                          StatsAPI.MediaCounts(name: "avatar", stored: 326, remote: 0, failed: 5)], videosThisMonth: 64),
            ai: StatsAPI.AI(transcribed: 412, seconds: 138_000, waiting: 3, failed: 6, proofread: 355, translated: 1284,
                            semantic: StatsAPI.Semantic(indexed: 4102, remaining: 131)),
            knowledge: StatsAPI.Knowledge(topics: 57, trunks: 4, entries: 320, items: 86, waiting: 3, asks: 312, recentAsks: 56, sent: 1_204_000,
                                          got: 183_500, cost: 1.25),
            service: StatsAPI.Service(startedAt: Date(timeIntervalSince1970: 1_793_993_400), restarts: 1))
        #expect(try written(stats) == json(sample("stats")))
        // 语义搜索没开：不写 semantic（网页照它写「未打开」，不写成 0 条）
        var off = stats
        off.ai.semantic = nil
        #expect(try !written(off).contains("\"semantic\""))
        // 接口都没报过花了多少：不写 cost；一次都没拆过：整个不写
        off.knowledge?.cost = nil
        #expect(try !written(off).contains("\"cost\"") && written(off).contains("\"recent_asks\""))
        off.knowledge = nil
        #expect(try !written(off).contains("\"knowledge\""))
        #expect(BridgeMessage.parse(try sample("webToShell", "requestStats")) == .request(id: 157, method: "GET", path: StatsAPI.stats, body: nil))
        #expect(WindowAPI.forwarded.contains(StatsAPI.stats))
    }
}
