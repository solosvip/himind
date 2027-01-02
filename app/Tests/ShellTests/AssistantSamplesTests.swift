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
                  answer: "是编的画师发的这条[[x/101|纸船漂出港口]]，知识库里也有[[n0000000301]]；网上查到的一样[[w1|漂了四十分钟]]。",
                  refs: [.init(key: "x/101", kind: .item, title: "纸船遇见纸鲸", id: 7, author: "编的画师", source: "x"),
                         .init(key: "n0000000301", kind: .topic, title: "纸船怎么折"),
                         .init(key: "w1", kind: .web, title: "纸船下水试验", author: "paperboat.example", url: "https://paperboat.example/water?id=1")]),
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
        let revising = #"{"text":"这里再细一点","place":{"page":"纸船怎么折","report":4,"quote":"差在底","passage":"两种折法1，差在底。"}}"#
        let sent: [(String, Int, String, String, String?)] = [
            ("requestAssistant", 1040, "GET", API.talk, nil), ("requestAssistantLine", 1041, "GET", API.line + "?id=12", nil),
            ("sayToAssistant", 1042, "POST", API.say, saying), ("stopAssistant", 1043, "POST", API.stop, "{}"),
            ("newAssistantTalk", 1044, "POST", API.fresh, "{}"), ("requestPastTalks", 1045, "GET", API.past, nil),
            ("reopenAssistantTalk", 1046, "POST", API.reopen, #"{"id":3}"#),
            ("requestReports", 1047, "GET", ReportAPI.list, nil), ("requestReport", 1048, "GET", ReportAPI.one + "?id=4", nil),
            ("removeReport", 1049, "POST", ReportAPI.remove, #"{"id":4}"#), ("restoreReport", 1050, "POST", ReportAPI.restore, #"{"id":4}"#),
            ("renameReport", 1068, "POST", ReportAPI.rename, #"{"id":4,"title":"纸船折法"}"#), ("purgeReports", 1069, "POST", ReportAPI.purge, #"{"ids":[3]}"#),
            ("undoReport", 1051, "POST", ReportAPI.undo, #"{"id":4}"#), ("undoAssistantLine", 1052, "POST", API.undo, #"{"id":14}"#),
            ("pickAssistantDeed", 1074, "POST", API.deed, #"{"id":42,"choice":"run"}"#),
            ("sayAboutReport", 1053, "POST", API.say, revising),
        ]
        for (name, id, method, path, body) in sent {
            #expect(BridgeMessage.parse(try sample("webToShell", name)) == .request(id: id, method: method, path: path, body: body), "\(name)")
        }
        let read = try WindowAPI.decoder.decode(API.Saying.self, from: Data(saying.utf8))
        #expect(read == .init(text: "这条讲了什么", place: .init(page: "X", item: 7, quote: "纸船漂出港口")), "防：网页写的，后台读不出来")
        let asked = try WindowAPI.decoder.decode(API.Saying.self, from: Data(revising.utf8))
        #expect(asked.place == .init(page: "纸船怎么折", report: 4, quote: "差在底", passage: "两种折法1，差在底。"))
        #expect(BridgeMessage.parse(try sample("webToShell", "revealReport")) == .reveal(id: 1054, what: .report(4)))
    }

    @Test("替他点的几样、带他去的地方，后台写出来的和样例一样，没有的不写；点「执行」后台读得懂") func deeds() throws {
        typealias API = AssistantAPI
        let paper = API.Ref(key: "x/101", kind: .item, title: "纸船遇见纸鲸", id: 7, source: "x")
        let line = API.Line(id: 19, said: "导出那两条，再清空废纸篓", askedAt: Date(timeIntervalSince1970: 1_794_273_120), state: .done,
                            answer: "导出好了；废纸篓备好了，点「执行」就清空。", deeds: [
            .init(id: 41, title: "导出：2 条收藏", state: .doing), .init(id: 42, title: "清空废纸篓：X", detail: "彻底删除后找不回来", state: .waiting),
            .init(id: 43, title: "改外观：米灰", state: .done, undoable: true),
            .init(id: 44, title: "断开 Telegram", state: .failed, problem: "无法连接 Telegram"),
            .init(id: 45, title: "小红书 › 星标", state: .done, going: .init(page: ["xhs"], filter: .starred)),
            .init(id: 46, title: "提示词 › 视频", state: .done, going: .init(page: ["提示词"], kind: "video")),
            .init(id: 47, title: "在访达中显示《纸船遇见纸鲸》", state: .done, going: .init(ref: paper, how: .finder)),
        ])
        #expect(try written(line) == json(sample("assistantDeeds")))
        let pick = try WindowAPI.decoder.decode(API.Pick.self, from: Data(#"{"id":42,"choice":"run"}"#.utf8))
        #expect(pick == .init(id: 42, choice: .run))
    }

    @Test("「存到知识库」等图里的字、说完看法给的几句回话、写好了一页、没想成的，后台写出来的和样例一样，没有的不写；点那一下后台读得懂") func keeping() throws {
        typealias API = AssistantKeepAPI
        let began = Date(timeIntervalSince1970: 1_794_273_120), boat = AssistantAPI.Ref(key: "n0000000301", kind: .topic, title: "纸船怎么折")
        let whale = AssistantAPI.Ref(key: "x/101", kind: .item, title: "纸船遇见纸鲸", id: 7, author: "编的画师", source: "x")
        let waiting = AssistantAPI.Line(id: 19, said: "存到知识库", askedAt: began, state: .running, answer: "", doing: .init(kind: .picture, what: "3 / 8"))
        #expect(try written(waiting) == json(sample("assistantWaiting")))
        let asking = AssistantAPI.Line(id: 20, said: "存到知识库", askedAt: began.addingTimeInterval(60), state: .done,
                                       answer: "讲怎么把船底撑开，和你存过的那条[[x/101]]说的正相反。", refs: [whale], replies: ["写成一页", "先看看哪种不会沉"])
        #expect(try written(asking) == json(sample("assistantAsking")))
        let done = AssistantAPI.Line(id: 21, said: "写成一页", askedAt: began.addingTimeInterval(120), state: .done,
                                     answer: "写好了，放在知识树的「手工」下面。[[n0000000301]]", refs: [boat], undo: .can)
        #expect(try written(done) == json(sample("assistantWritten")))
        let unkept = AssistantAPI.Line(id: 22, said: "补进知识库的这一页", askedAt: began.addingTimeInterval(180), state: .failed, answer: "", problem: "余额不足",
                                       keep: .init(items: [7, 9], topic: "n0000000301"))
        #expect(try written(unkept) == json(sample("assistantUnkept")))

        let keep = #"{"items":[7,9],"topic":"n0000000301"}"#
        #expect(BridgeMessage.parse(try sample("webToShell", "keepItems")) == .request(id: 1075, method: "POST", path: API.keep, body: keep))
        #expect(try WindowAPI.decoder.decode(API.Keep.self, from: Data(keep.utf8)) == .init(items: [7, 9], topic: "n0000000301"), "防：网页写的，后台读不出来")
    }

    @Test("写好的报告、正在写的、写过的那几份，后台写出来的和样例一样，没有的不写") func report() throws {
        typealias API = ReportAPI
        let began = Date(timeIntervalSince1970: 1_794_272_580)
        let list = API.List(reports: [.init(id: 5, title: "纸鲸有几种", state: .writing, beganAt: began.addingTimeInterval(120)),
                                      .init(id: 4, title: "纸船怎么折", state: .done, beganAt: began, lead: "两种折法，差在底。", used: 3)],
                            trashed: [.init(id: 3, title: "纸船怎么折不沉", state: .stopped, beganAt: began.addingTimeInterval(-120), lead: "写到一半的。", used: 1)])
        #expect(try written(list) == json(sample("assistantReports")))
        let line = AssistantAPI.Line(id: 13, said: "纸船怎么折，我存过的都怎么说", askedAt: began, state: .running, answer: "",
                                     doing: .init(kind: .write, what: "纸船怎么折", report: 4),
                                     refs: [.init(key: "r4", kind: .report, title: "纸船怎么折", id: 4)])
        #expect(try written(line) == json(sample("assistantReporting")))
        var revised = AssistantAPI.Line(id: 14, said: "这里再细一点", askedAt: began.addingTimeInterval(180), state: .running, answer: "", quote: "差在底",
                                        doing: .init(kind: .revise, what: "纸船怎么折", report: 4))
        #expect(try written(revised) == json(sample("assistantRevising")))
        (revised.state, revised.answer, revised.doing) = (.done, "改好了这一段。[[r4]]", nil)
        (revised.refs, revised.undo) = (line.refs, .can)
        #expect(try written(revised) == json(sample("assistantRevised")))
        let photo = API.Figure(key: "x/101", n: 1, text: "折到一半", film: false, src: "himind://files/item/7/1.webp?v=0123abcd", width: 1200, height: 800)
        let film = API.Figure(key: "p5", text: "画出来的样子", film: true, src: "himind://files/prompt/5/1?v=0123abcd",
                              poster: "himind://files/prompt/5/2.webp?v=0123abcd")
        var changing = API.Block(kind: .text, text: "两种折法[[x/101|纸船漂出港口]]，差在底。")
        changing.changing = true
        let done = API.Report(id: 4, title: "纸船怎么折", asked: "纸船怎么折，我存过的都怎么说", state: .done, beganAt: began, edits: 1, blocks: [
            changing, .init(kind: .heading, text: "怎么折"),
            .init(kind: .list, ordered: true, items: [.init(text: "对折两回[[n0000000301]]", figures: [photo]), .init(text: "把底撑开", changing: true)]),
            .init(kind: .table, head: ["", "薄纸", "厚纸"], rows: [["漂多久", "一刻钟", "没写到"]]), .init(kind: .figures, figures: [film]),
        ], sources: [.init(key: "n0000000301", group: .knowledge, kind: .topic, title: "纸船怎么折", note: "手工 › 折纸"),
                     .init(key: "x/101", group: .item, kind: .item, title: "纸船遇见纸鲸", gone: true),
                     .init(key: "p5", group: .prompt, kind: .prompt, title: "纸船出港", note: "视频提示词 · 编的模型", id: 5),
                     .init(key: "w1", group: .web, kind: .web, title: "纸船下水试验", note: "paperboat.example", url: "https://paperboat.example/water?id=1")])
        #expect(try written(done) == json(sample("assistantReport")))
        let writing = API.Report(id: 5, title: "纸鲸有几种", asked: "纸鲸都有哪几种", state: .writing, checking: true, beganAt: began.addingTimeInterval(120),
                                 blocks: [], sources: [])
        #expect(try written(writing) == json(sample("assistantReportWriting")))
    }
}
