import Foundation
import Shared
import Testing
@testable import Shell

// 重新整理 GitHub 项目（GitHub这条线第 16 张）的消息样例。和 WindowMessageSamplesTests 同一组、同一份样例，单放一个文件（那个文件快 500 行了）。
extension WindowMessageSamplesTests {
    @Test("重新整理：到哪了、样本新旧两份，后台写出来的和样例一样，没有的不写；网页问的、点的几样，外框读得懂、转得过去") func projectRework() throws {
        typealias API = ProjectReworkAPI
        let run = API.Run(mode: .all, phase: .running, total: 357, target: 357, done: 45, held: "模型繁忙，稍后自动继续",
                          until: Date(timeIntervalSince1970: 1_795_058_400), failed: [.init(id: 9, name: "lamp-9", problem: "项目没有简介和说明书，无法生成")])
        #expect(try written(API.State(plans: [], run: run)) == json(sample("projectRework")))
        #expect(try written(API.State(plans: [.init(mode: .all, count: 357), .init(mode: .tags, count: 340)])) == json(sample("projectReworkIdle")))
        let intro = ProjectIntro(line: "一句命令开灯", about: "装好就能用。", abilities: ["开灯"], scenes: ["半夜写代码"], usage: nil, aliases: ["台灯遥控器"],
                                 tags: ["生活兴趣"], tech: ["Swift"], edited: [.line])
        var fresh = intro
        (fresh.about, fresh.tags) = ("装好以后打一句命令，灯就亮了。", ["智能家居"])
        #expect(try written(API.Samples(samples: [.init(id: 7, name: "lamp", intro: intro, fresh: fresh)])) == json(sample("projectReworkSamples")))

        let sent: [(String, Int, String, String, String?, API.Act?)] = [
            ("requestRework", 1004, "GET", API.rework, nil, nil),
            ("startRework", 1005, "POST", API.rework, #"{"action":"start","mode":"tags"}"#, .init(.start, mode: .tags)),
            ("proceedRework", 1006, "POST", API.rework, #"{"action":"proceed"}"#, .init(.proceed)),
            ("retryRework", 1007, "POST", API.rework, #"{"action":"retry","id":9}"#, .init(.retry, id: 9)),
            ("requestReworkSamples", 1008, "GET", API.samples, nil, nil),
        ]
        for (name, id, method, path, body, act) in sent {
            #expect(BridgeMessage.parse(try sample("webToShell", name)) == .request(id: id, method: method, path: path, body: body), "\(name)")
            if let body { #expect(try WindowAPI.decoder.decode(API.Act.self, from: Data(body.utf8)) == act, "\(name)") }
        }
        #expect(API.paths == Set(sent.map(\.3)) && API.paths.isSubset(of: WindowAPI.forwarded), "防：后台加了路，外框没放行")
    }
}
