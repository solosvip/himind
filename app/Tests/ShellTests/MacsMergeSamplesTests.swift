import Foundation
import Shared
import Testing
@testable import Shell

// 旧 Mac 多存的收藏并入这台（备份整理第 11 张）的消息样例（app/Tests/Samples/WindowMessages.json 的 macExtra 和 webToShell 里的
// requestMacsExtra、mergeOldMac）：后台写出来的多存了哪几条和样例一样；网页问多存了哪几条、答已不用并入，外框读得懂、转得过去。
// 后台读不读得懂网页发的正文在 MergeOldMacTests。
extension WindowMessageSamplesTests {
    @Test("旧 Mac 多存的并入这台（备份整理第 11 张）：后台写的多存了哪几条和样例一样；网页问多存了哪几条、答已不用并入，外框转得过去")
    func macsMerge() throws {
        let extra = BackupAPI.Extra(name: "MacBook Pro", count: 5, items: [
            .init(source: "x", title: "虚构推文：独立开发者的第一年，我做对和做错的几件事"),
            .init(source: "wechat", title: "虚构文章：一文看懂 Mac 上的本地大模型"),
            .init(source: "xhs", title: "虚构笔记：一件大衣的五种搭法"),
        ])
        #expect(try written(extra) == json(sample("macExtra")))
        #expect(extra.items.count == BackupAPI.extraListed, "样例照确认框列的条数写")
        #expect(BridgeMessage.parse(try sample("webToShell", "requestMacsExtra")) == .request(id: 951, method: "GET", path: BackupAPI.macsExtra, body: nil))
        #expect(BridgeMessage.parse(try sample("webToShell", "mergeOldMac"))
            == .request(id: 952, method: "POST", path: BackupAPI.macs, body: #"{"choice":"retired","merge":true}"#))
        #expect([BackupAPI.macsExtra, BackupAPI.macs].allSatisfy(WindowAPI.forwarded.contains), "防：外框不转，网页一直等不到")
    }
}
