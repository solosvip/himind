import Foundation
import Shared
import Testing
@testable import Shell

// GitHub 标签表和待确认的建议（GitHub这条线第 15 张）的消息样例。和 WindowMessageSamplesTests 同一组、同一份样例。
extension WindowMessageSamplesTests {
    @Test("标签表：后台写出来的和样例一样，没写的不带；网页要一遍、改一样，外框读得懂、转得过去，后台读得懂改什么") func projectTags() throws {
        typealias API = ProjectTagsAPI
        let lamp = API.Project(id: 7, name: "tiny-lamp")
        let tags = API.Tags(usage: [.init(name: "智能家居", count: 2, note: "控制家里的灯和电器"), .init(name: "AI 助手", count: 0)],
                            tech: [.init(name: "Swift", count: 1)],
                            proposals: [.init(id: 3, kind: .tag, name: "台灯", projects: [lamp]),
                                        .init(id: 4, kind: .category, name: "硬件", projects: [lamp, .init(id: 8, name: "desk-fan")])])
        #expect(try written(tags) == json(sample("projectTags")))
        let changed = API.Changed(tags: .init(usage: [.init(name: "台灯", count: 1)], tech: []), projects: 1, full: 2)
        #expect(try written(Undoable(changed, undo: 9)) == json(sample("projectTagsChanged")))

        let merge = #"{"action":"merge","names":["台灯","夜灯"],"to":"灯具"}"#
        let sent: [(String, Int, String, String, String?)] = [
            ("requestProjectTags", 998, "GET", API.list, nil), ("changeProjectTags", 1001, "POST", API.change, merge),
        ]
        for (name, id, method, path, body) in sent {
            #expect(BridgeMessage.parse(try sample("webToShell", name)) == .request(id: id, method: method, path: path, body: body), "\(name)")
        }
        #expect(try WindowAPI.decoder.decode(API.Change.self, from: Data(merge.utf8)) == API.Change(.merge, names: ["台灯", "夜灯"], to: "灯具"))
        #expect(API.paths == [API.list, API.change] && API.paths.isSubset(of: WindowAPI.forwarded), "防：后台加了路，外框没放行")
    }
}
