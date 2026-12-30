import Foundation
import Shared
import Testing
@testable import Shell

// 助手改过的（助手第 07 张）的消息样例。和 AssistantSamplesTests 同一组、同一份样例。
extension WindowMessageSamplesTests {
    @Test("改过的几批、一批的每一处、聊天里那一句带着的，后台写出来的和样例一样，没有的不写；撤一处、再改、点放哪，外框转得过去") func edits() throws {
        typealias API = EditAPI
        let began = Date(timeIntervalSince1970: 1_794_272_880)
        let paper = API.Place(id: 3, name: "折纸", up: "手工"), ship = API.Place(id: 9, name: "造船")
        let sorting = API.Summary(id: 8, kind: .sort, title: "整理尚未归类的", state: .running, beganAt: began, done: 20, unsure: 4)
        let starring = API.Summary(id: 9, kind: .change, title: "标星", state: .done, beganAt: began.addingTimeInterval(60), done: 2)
        var stopped = sorting
        (stopped.state, stopped.undone) = (.stopped, 1)
        #expect(try written(API.List(batches: [starring, stopped])) == json(sample("assistantEdits")))
        let line = AssistantAPI.Line(id: 15, said: "把没分类的归一下", askedAt: began, state: .running, answer: "",
                                     doing: .init(kind: .sort, what: "整理尚未归类的", edit: 8, seen: 24, total: 30), edit: sorting)
        #expect(try written(line) == json(sample("assistantSorting")))
        let changed = AssistantAPI.Line(id: 16, said: "讲折纸的都标星", askedAt: began.addingTimeInterval(60), state: .done, answer: "标好了，一共 2 条。",
                                        undo: .can, edit: starring)
        #expect(try written(changed) == json(sample("assistantChanged")))
        let batch = API.Batch(id: 8, kind: .sort, title: "整理尚未归类的和放错的", state: .failed, problem: "余额不足", beganAt: began, total: 30, seen: 24,
                              unsorted: 26, counts: [.init(category: 3, count: 12)], rows: [
            .init(id: 81, kind: .filed, state: .undone, item: 7, to: [paper], why: "讲的是怎么折"),
            .init(id: 82, kind: .made, state: .done, place: ship, why: "怎么造船"),
            .init(id: 83, kind: .filed, state: .done, item: 8, from: [.init(id: nil, name: "旧名字")], to: [ship], mine: true),
            .init(id: 84, kind: .filed, state: .unsure, item: 9, options: [paper]),
            .init(id: 85, kind: .starred, state: .done, item: 7, on: true),
            .init(id: 86, kind: .reason, state: .done, item: 7, on: false, text: "想试试"),
            .init(id: 87, kind: .renamed, state: .done, place: .init(id: 3, name: "纸"), text: "折纸"),
        ])
        #expect(try written(API.Done(batch: batch, kept: [83])) == json(sample("assistantEditDone")))

        let saying = #"{"text":"第二条撤回来","place":{"page":"整理尚未归类的","edit":8}}"#
        let sent: [(String, Int, String, String, String?)] = [
            ("requestEdits", 1055, "GET", API.list, nil), ("requestEdit", 1056, "GET", API.one + "?id=8", nil),
            ("undoEdits", 1057, "POST", API.undo, #"{"batch":8}"#), ("undoEdit", 1058, "POST", API.undo, #"{"batch":8,"rows":[81]}"#),
            ("redoEdit", 1059, "POST", API.redo, #"{"batch":8,"rows":[81]}"#), ("pickEdit", 1060, "POST", API.pick, #"{"row":84,"category":3}"#),
            ("unpickEdit", 1061, "POST", API.pick, #"{"row":84}"#), ("sayAboutEdit", 1062, "POST", AssistantAPI.say, saying),
        ]
        for (name, id, method, path, body) in sent {
            #expect(BridgeMessage.parse(try sample("webToShell", name)) == .request(id: id, method: method, path: path, body: body), "\(name)")
        }
        let asked = try WindowAPI.decoder.decode(AssistantAPI.Saying.self, from: Data(saying.utf8))
        #expect(asked.place == .init(page: "整理尚未归类的", edit: 8), "防：网页写的，后台读不出来")
    }
}
