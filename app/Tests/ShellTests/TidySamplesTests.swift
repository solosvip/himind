import Foundation
import Shared
import Testing
@testable import Shell

// 「整理备份」的消息样例（app/Tests/Samples/WindowMessages.json 的 tidyList、tidyCounts 和 webToShell 里的 requestTidy、decideTidy、eraseTidy，
// 备份整理第 04 张）：后台写出来的和样例一样；网页列一类、记决定、立即删除，外框读得懂、转得过去。后台读不读得懂网页发的正文在 TidyTests。
extension WindowMessageSamplesTests {
    @Test("整理备份（备份整理第 04 张）：后台写出来的一类、各有几条和样例一样（彻底删除的没有编号，备份里也没有的 places 是空的）；网页发的外框转得过去")
    func tidy() throws {
        let list = TidyAPI.List(items: [
            .init(kind: .only, folder: "收藏/X/@tester/2026-11-02 虚构推文", id: 812, source: "x", title: "虚构推文：用一张白板讲清楚向量搜索", images: 4,
                  bytes: 3_145_728, at: Date(timeIntervalSince1970: 1_795_857_120), places: ["a1b2c3d4", "c9d0e1f2"], choice: .keep),
            .init(kind: .only, folder: "收藏/YouTube/虚构频道/2026-10-15 虚构视频", source: "youtube", title: "虚构视频：一个人做播客的设备清单", videos: 1,
                  whole: true, bytes: 52_428_800, at: Date(timeIntervalSince1970: 1_795_143_600), lost: true, places: ["a1b2c3d4"], choice: .delete,
                  due: Date(timeIntervalSince1970: 1_796_724_000)),
            .init(kind: .broken, folder: "收藏/小红书/虚构作者/2026-11-10 虚构笔记", id: 905, source: "xhs", title: "虚构笔记：厨房收纳改造前后", images: 2,
                  at: Date(timeIntervalSince1970: 1_794_988_800), choice: .restore, problem: "备份中没有此文件，可从原网站重新下载"),
        ])
        #expect(try written(list) == json(sample("tidyList")))
        let counts = TidyAPI.Counts(only: 12, broken: 2, kept: 3, restoring: 4, failed: 1, deleting: 1, due: Date(timeIntervalSince1970: 1_796_724_000),
                                    message: "「旧硬盘」未连接，连接后接着恢复", eraseMessage: "「NAS」：此位置不允许删除文件，可能已开启防删除保护")
        #expect(try written(counts) == json(sample("tidyCounts")))
        #expect(BridgeMessage.parse(try sample("webToShell", "requestTidy")) == .request(id: 158, method: "GET", path: "\(TidyAPI.list)?kind=only", body: nil))
        let decide = #"{"decisions":[{"kind":"only","folder":"收藏/X/@tester/2026-11-02 虚构推文","choice":"restore"},"#
            + #"{"kind":"broken","folder":"收藏/小红书/虚构作者/2026-11-10 虚构笔记","choice":null}]}"#
        #expect(BridgeMessage.parse(try sample("webToShell", "decideTidy")) == .request(id: 159, method: "POST", path: TidyAPI.decide, body: decide))
        #expect(BridgeMessage.parse(try sample("webToShell", "eraseTidy"))
            == .request(id: 160, method: "POST", path: TidyAPI.erase, body: #"{"folders":["收藏/YouTube/虚构频道/2026-10-15 虚构视频"]}"#))
        #expect([TidyAPI.list, TidyAPI.decide, TidyAPI.erase].allSatisfy(WindowAPI.forwarded.contains))
    }
}
