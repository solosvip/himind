import Foundation
import Shared
import Testing
@testable import Shell

// 在访达里显示一条收藏（公众号这条线第 21 张）的消息样例。和 WindowMessageSamplesTests 同一组、同一份样例，单放一个文件（那个文件 500 行了）。
extension WindowMessageSamplesTests {
    @Test("在访达里显示一条收藏（公众号这条线第 21 张）：网页发的外框读得懂；外框回的和样例一样只有 path") func revealItem() throws {
        #expect(BridgeMessage.parse(try sample("webToShell", "revealItem")) == .reveal(id: 950, what: .item(7)))
        #expect(BridgeMessage.parse(try sample("webToShell", "openOriginal")) == .reveal(id: 952, what: .original(7)))
        let path = try #require(try sample("shellToWeb", "itemFile", "body", "path") as? String)
        let written = try JSONSerialization.jsonObject(with: Bridge.path(path)) as? [String: String]
        #expect(written == ["path": path])
    }
}
