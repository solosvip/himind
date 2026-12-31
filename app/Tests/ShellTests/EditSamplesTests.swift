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
        var told = starring
        told.said = "讲折纸的都标星"
        #expect(try written(API.List(batches: [told, stopped], total: 60)) == json(sample("assistantEdits")))
        let line = AssistantAPI.Line(id: 15, said: "把没分类的归一下", askedAt: began, state: .running, answer: "",
                                     doing: .init(kind: .sort, what: "整理尚未归类的", edit: 8, seen: 24, total: 30), edit: sorting)
        #expect(try written(line) == json(sample("assistantSorting")))
        let changed = AssistantAPI.Line(id: 16, said: "讲折纸的都标星", askedAt: began.addingTimeInterval(60), state: .done, answer: "标好了，一共 2 条。",
                                        undo: .can, edit: starring)
        #expect(try written(changed) == json(sample("assistantChanged")))
        let noted = AssistantAPI.Line(id: 17, said: "", askedAt: began.addingTimeInterval(120), state: .running, answer: "", notes: [
            .init(row: 83, title: "纸船遇见纸鲸", text: "放进折纸"), .init(row: 82, title: "造船", text: "叫船坞"),
        ], doing: .init(kind: .change))
        #expect(try written(noted) == json(sample("assistantNoted")))
        let batch = API.Batch(id: 8, kind: .sort, title: "整理尚未归类的和放错的", state: .failed, problem: "余额不足", beganAt: began, total: 30, seen: 24,
                              unsorted: 26, counts: [.init(category: 3, count: 12)], rows: [
            .init(id: 81, kind: .filed, state: .undone, item: 7, to: [paper], why: "讲的是怎么折"),
            .init(id: 82, kind: .made, state: .done, place: ship, why: "怎么造船"),
            .init(id: 83, kind: .filed, state: .done, item: 8, from: [.init(id: nil, name: "旧名字")], to: [ship], mine: true, note: "讲的是船"),
            .init(id: 84, kind: .filed, state: .unsure, item: 9, options: [paper]),
            .init(id: 85, kind: .starred, state: .done, item: 7, on: true),
            .init(id: 86, kind: .reason, state: .done, item: 7, on: false, text: "想试试"),
            .init(id: 87, kind: .renamed, state: .done, place: .init(id: 3, name: "纸"), text: "折纸"),
        ])
        #expect(try written(API.Done(batch: batch, kept: [83])) == json(sample("assistantEditDone")))

        let noting = #"{"text":"","place":{"edit":8},"notes":[{"row":83,"text":"放进折纸"},{"row":82,"text":"叫船坞"}]}"#
        let saying = #"{"text":"第二条撤回来","place":{"page":"整理尚未归类的","edit":8}}"#
        let sent: [(String, Int, String, String, String?)] = [
            ("requestEdits", 1055, "GET", API.list, nil), ("requestAllEdits", 1070, "GET", API.list + "?limit=\(API.mostListed)", nil),
            ("requestEdit", 1056, "GET", API.one + "?id=8", nil),
            ("undoEdits", 1057, "POST", API.undo, #"{"batch":8}"#), ("undoEdit", 1058, "POST", API.undo, #"{"batch":8,"rows":[81]}"#),
            ("redoEdit", 1059, "POST", API.redo, #"{"batch":8,"rows":[81]}"#), ("pickEdit", 1060, "POST", API.pick, #"{"row":84,"category":3}"#),
            ("unpickEdit", 1061, "POST", API.pick, #"{"row":84}"#), ("sayAboutEdit", 1062, "POST", AssistantAPI.say, saying),
            ("sayWithNotes", 1063, "POST", AssistantAPI.say, noting),
        ]
        for (name, id, method, path, body) in sent {
            #expect(BridgeMessage.parse(try sample("webToShell", name)) == .request(id: id, method: method, path: path, body: body), "\(name)")
        }
        let asked = try WindowAPI.decoder.decode(AssistantAPI.Saying.self, from: Data(saying.utf8))
        #expect(asked.place == .init(page: "整理尚未归类的", edit: 8), "防：网页写的，后台读不出来")
        let pointed = try WindowAPI.decoder.decode(AssistantAPI.Saying.self, from: Data(noting.utf8))
        #expect(pointed == .init(text: "", place: .init(edit: 8), notes: [.init(row: 83, text: "放进折纸"), .init(row: 82, text: "叫船坞")]))
    }

    @Test("每日检查的单子、选没选模型、这几处不改，后台写出来的和样例一样，没有的不写；外框转得过去、后台读得出来") func check() throws {
        let began = Date(timeIntervalSince1970: 1_794_273_060)
        let looked = Date(timeIntervalSince1970: 1_794_315_600)
        #expect(try written(CheckAPI.Sheet(on: true, batch: 12, left: 2, checkedAt: looked)) == json(sample("assistantCheck")))
        #expect(try written(CheckAPI.Sheet(on: false, left: 0)) == json(sample("assistantCheckOff")))
        let paper = EditAPI.Place(id: 3, name: "折纸", up: "手工"), ship = EditAPI.Place(id: 9, name: "造船")
        let batch = EditAPI.Batch(id: 12, kind: .check, title: "每日检查", state: .done, beganAt: began, looked: .init(items: 14, prompts: 3, claims: 9), rows: [
            .init(id: 102, kind: .filed, state: .asked, item: 8, from: [ship], to: [paper], why: "讲的是怎么折"),
            .init(id: 101, kind: .filed, state: .declined, item: 7, to: [ship]),
            .init(id: 103, kind: .renamed, state: .asked, text: "纸船出港", was: "蓝色的船", prompt: .init(id: 3, title: "蓝色的船"), why: "主角是纸船"),
        ])
        #expect(try written(EditAPI.Done(batch: batch)) == json(sample("assistantCheckDone")))
        let declining = #"{"batch":12,"rows":[101],"on":true}"#
        for (name, id, method, path, body) in [("requestCheck", 1065, "GET", CheckAPI.sheet, nil), ("runCheck", 1066, "POST", CheckAPI.run, nil),
                                               ("declineCheck", 1067, "POST", CheckAPI.decline, declining)] as [(String, Int, String, String, String?)] {
            #expect(BridgeMessage.parse(try sample("webToShell", name)) == .request(id: id, method: method, path: path, body: body), "\(name)")
        }
        let asked = try WindowAPI.decoder.decode(CheckAPI.Declining.self, from: Data(declining.utf8))
        #expect(asked == .init(batch: 12, rows: [101], on: true), "防：网页写的，后台读不出来")
    }

    @Test("改了知识库、提示词的一批，后台写出来的和样例一样，没有的不写；点着主题页上的一句说话，外框转得过去、后台读得出来") func knownEdits() throws {
        typealias API = EditAPI
        let began = Date(timeIntervalSince1970: 1_794_273_060), page = "n0000000011"
        let line = AssistantAPI.Line(id: 18, said: "这里写的不对", askedAt: began, state: .done, answer: "改好了，原文说的是第二遍。", undo: .can,
                                     edit: .init(id: 10, kind: .change, title: "改知识库", state: .done, beganAt: began, done: 1,
                                                 at: .init(topic: page, claim: "s0000000012")))
        #expect(try written(line) == json(sample("assistantKnown")))
        let item = AssistantAPI.Ref(key: "x/7", kind: .item, title: "纸船怎么防水", id: 7, source: "x")
        let batch = API.Batch(id: 11, kind: .change, title: "改知识库和提示词", state: .done, beganAt: began, rows: [
            .init(id: 91, kind: .worded, state: .done, text: "第二遍水等两分钟", was: "第一遍水等两分钟",
                  known: .init(topic: page, name: "折纸船", claim: "s0000000012"), quote: .init(item: item, text: "第二遍等两分钟再下水"),
                  mine: true, why: "原文说的是第二遍"),
            .init(id: 92, kind: .worded, state: .undone, text: "", was: "大概", known: .init(topic: nil, name: "折纸船", section: "结论", passage: "p0000000003"),
                  quote: .init(item: nil, text: "原文没有了")),
            .init(id: 93, kind: .marked, state: .done, text: "wrong", was: "single",
                  known: .init(topic: page, name: "折纸船", claim: "s0000000013", said: "蜡纸不能折")),
            .init(id: 94, kind: .moved, state: .done, text: "图片 › 插画", was: "图片 › 其他", prompt: .init(id: 3, title: "漂着的纸船")),
            .init(id: 95, kind: .trashed, state: .done, on: true, prompt: .init(id: nil, title: "窗台上的纸船")),
        ])
        #expect(try written(batch) == json(sample("assistantEditKnown")))
        let saying = #"{"text":"这里写的不对","place":{"page":"主题","topic":"n0000000011","claim":"s0000000012"}}"#
        #expect(BridgeMessage.parse(try sample("webToShell", "sayAtClaim")) == .request(id: 1064, method: "POST", path: AssistantAPI.say, body: saying))
        let asked = try WindowAPI.decoder.decode(AssistantAPI.Saying.self, from: Data(saying.utf8))
        #expect(asked == .init(text: "这里写的不对", place: .init(page: "主题", topic: page, claim: "s0000000012")))
    }
}
