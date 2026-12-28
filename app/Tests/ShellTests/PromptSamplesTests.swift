import Foundation
import Shared
import Testing
@testable import Shell

// 整理提示词（提示词第 01 张）的消息样例。和 WindowMessageSamplesTests 同一组、同一份样例。
extension WindowMessageSamplesTests {
    @Test("整理提示词：整理到哪了，后台写出来的和样例一样，没有的不写；网页点整理、问到哪了，外框转得过去，试跑的那条不转") func prompts() throws {
        typealias API = PromptAPI
        #expect(try written(API.Gathering(phase: .done, made: 3, missed: 1)) == json(sample("gathering")))
        #expect(try written(API.Gathering(phase: .done, made: 0, missed: 0, none: "只讲了思路，没有给出全文")) == json(sample("gatheringNone")))
        #expect(try written(API.Gathering(phase: .waiting, problem: "模型繁忙，稍后自动继续")) == json(sample("gatheringHeld")))

        let sent: [(String, Int, String, String, String?)] = [
            ("gatherPrompts", 1018, "POST", API.gather, #"{"id":7}"#), ("requestGathering", 1019, "GET", API.gathering + "?id=7", nil),
        ]
        for (name, id, method, path, body) in sent {
            #expect(BridgeMessage.parse(try sample("webToShell", name)) == .request(id: id, method: method, path: path, body: body), "\(name)")
        }
        #expect(API.forwarded.isSubset(of: WindowAPI.forwarded), "防：后台加了路，外框没放行")
        #expect(!WindowAPI.forwarded.contains(API.trial), "防：窗口里也能叫试跑，花了钱还看不到结果")
    }
}
