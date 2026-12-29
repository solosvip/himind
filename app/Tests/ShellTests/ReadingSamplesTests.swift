import Foundation
import Shared
import Testing
@testable import Shell

// 设置「收藏、知识库和提示词」那一组、和「不给其他 AI 看」的消息样例（app/Tests/Samples/WindowMessages.json，知识库第 07 张）：
// 后台写出来的和样例一样；网页发的外框读得懂、转得过去，后台读得懂正文。
extension WindowMessageSamplesTests {
    @Test("给其他 AI 看（知识库第 07 张）：后台写出来的和样例一样，没出错的不写 error") func reading() throws {
        #expect(try written(ReadingAPI.State(on: true)) == json(sample("reading")))
        #expect(try written(ReadingAPI.State(on: true, error: "端口 17862 被别的程序占着")) == json(sample("readingTaken")))
        #expect(try written(ReadingAPI.Guide(text: "请帮我接入 himind。")) == json(sample("readingGuide")))
    }

    @Test("给其他 AI 看：网页发的几条外框放行、后台读得懂正文") func readingRequests() throws {
        for name in ["requestReading", "turnReadingOn", "turnSavingOn", "requestReadingGuide", "withholdItems"] {
            guard case .request(_, _, let path, let body)? = BridgeMessage.parse(try sample("webToShell", name)) else {
                Issue.record("外框读不懂 \(name)")
                continue
            }
            #expect(WindowAPI.forwarded.contains(path), "\(name)")
            let data = Data((body ?? "").utf8)
            if name == "turnReadingOn" { #expect(try JSONDecoder().decode(ReadingAPI.Change.self, from: data) == .init(on: true)) }
            if name == "turnSavingOn" { #expect(try JSONDecoder().decode(ReadingAPI.Change.self, from: data) == .init(saving: true)) }
            if name == "withholdItems" { #expect(try JSONDecoder().decode(MarkAPI.Mark.self, from: data) == .init(ids: [7], withheld: true)) }
        }
    }
}
