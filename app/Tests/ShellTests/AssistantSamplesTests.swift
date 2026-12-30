import Foundation
import Shared
import Testing
@testable import Shell

// 和助手说话（助手第 05 张）的消息样例。和 WindowMessageSamplesTests 同一组、同一份样例，单放一个文件（那个文件快 500 行了）。
extension WindowMessageSamplesTests {
    @Test("和助手说话：说过的、收起来的几段，后台写出来的和样例一样，没有的不写；说一句、停下、换一段，外框读得懂、转得过去") func assistant() throws {
        typealias API = AssistantAPI
        let began = Date(timeIntervalSince1970: 1_794_272_400)
        let talk = API.Talk(lines: [
            .init(id: 10, said: "有条讲纸船漂出港口的，是哪条", askedAt: began, state: .done,
                  answer: "是编的画师发的这条[[x/101|纸船漂出港口]]，知识库里也有[[n0000000301]]。",
                  refs: [.init(key: "x/101", kind: .item, title: "纸船遇见纸鲸", id: 7, author: "编的画师", source: "x"),
                         .init(key: "n0000000301", kind: .topic, title: "纸船怎么折")]),
            .init(id: 11, said: "再细说说", askedAt: began.addingTimeInterval(60), state: .failed, answer: "", problem: "余额不足"),
            .init(id: 12, said: "那条讲了什么", askedAt: began.addingTimeInterval(120), state: .running, answer: "",
                  quote: "漂出港口", doing: .init(kind: .read, what: "纸船遇见纸鲸")),
        ])
        #expect(try written(talk) == json(sample("assistantTalk")))
        let past = API.Past(talks: [.init(id: 3, said: "纸船怎么折才不沉", at: Date(timeIntervalSince1970: 1_794_204_000))])
        #expect(try written(past) == json(sample("assistantPast")))
        #expect(try json(BridgeMessage.assistant) == json(sample("shellToWeb", "assistant")))
        #expect(try json(BridgeMessage.command(.ask)) == json(sample("shellToWeb", "commandAsk")))

        let saying = #"{"text":"这条讲了什么","place":{"page":"X","item":7,"quote":"纸船漂出港口"}}"#
        let sent: [(String, Int, String, String, String?)] = [
            ("requestAssistant", 1040, "GET", API.talk, nil), ("requestAssistantLine", 1041, "GET", API.line + "?id=12", nil),
            ("sayToAssistant", 1042, "POST", API.say, saying), ("stopAssistant", 1043, "POST", API.stop, "{}"),
            ("newAssistantTalk", 1044, "POST", API.fresh, "{}"), ("requestPastTalks", 1045, "GET", API.past, nil),
            ("reopenAssistantTalk", 1046, "POST", API.reopen, #"{"id":3}"#),
        ]
        for (name, id, method, path, body) in sent {
            #expect(BridgeMessage.parse(try sample("webToShell", name)) == .request(id: id, method: method, path: path, body: body), "\(name)")
        }
        let read = try WindowAPI.decoder.decode(API.Saying.self, from: Data(saying.utf8))
        #expect(read == .init(text: "这条讲了什么", place: .init(page: "X", item: 7, quote: "纸船漂出港口")), "防：网页写的，后台读不出来")
    }
}
