import Foundation
import Shared
import Testing
@testable import Shell

// 归档 GitHub 项目（GitHub这条线第 14 张）的消息样例。和 WindowMessageSamplesTests 同一组，单放一个文件（那个文件快 500 行了）。
extension WindowMessageSamplesTests {
    @Test("归档：后台写出来的一条带着为什么；网页要归档、只要归档的，外框读得懂、转得过去") func archives() throws {
        var item = plain
        item.trashed = true
        item.archived = .unstarred
        #expect(try written(WindowAPI.Items(items: [item])) == json(sample("archivedLookup")))
        #expect(BridgeMessage.parse(try sample("webToShell", "archiveItems"))
            == .request(id: 999, method: "POST", path: TrashAPI.archive, body: #"{"ids":[7],"archived":true}"#))
        #expect(BridgeMessage.parse(try sample("webToShell", "requestArchived"))
            == .request(id: 1000, method: "GET", path: "/v1/items?source=github&limit=3000&archived=1", body: nil))
        #expect(WindowAPI.forwarded.contains(TrashAPI.archive), "防：后台加了路，外框没放行")
    }
}
