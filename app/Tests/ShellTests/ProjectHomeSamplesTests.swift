import Foundation
import Shared
import Testing
@testable import Shell

// GitHub 首页要的几样（GitHub这条线第 11 张）的消息样例。和 WindowMessageSamplesTests 同一组、同一份样例。
extension WindowMessageSamplesTests {
    @Test("GitHub 首页：后台写出来的和样例一样，没有的不写；网页要全部、只要几个、说都看过了，外框读得懂、转得过去") func projectHome() throws {
        typealias API = ProjectHomeAPI
        let intro = ProjectIntro(
            line: "在终端里开关台灯的小工具", about: "装好以后打一句命令，桌上的台灯就开了。", abilities: ["一句命令开灯、关灯"],
            scenes: ["半夜写代码，不想起身"], usage: .init(forms: ["命令行"], selfHost: false, needsKey: true), aliases: ["台灯遥控器"],
            tags: ["智能家居"], tech: ["Swift"])
        let reply = API.Reply(projects: [
            .init(id: 8, description: "A lamp for your terminal", topics: ["lamp", "command-line"], license: "MIT", intro: intro),
            .init(id: 7, state: .init(phase: .failed, problem: "密钥不对"), fresh: true),
        ])
        #expect(try written(reply) == json(sample("projectHome")))
        let tags = API.Tags(usage: [.init(name: "智能家居", count: 2), .init(name: "AI 助手", count: 0)], tech: [.init(name: "Swift", count: 1)])
        #expect(try written(tags) == json(sample("projectTags")))

        let sent: [(String, Int, String, String, String?)] = [
            ("requestProjects", 992, "GET", API.projects, nil), ("requestSomeProjects", 993, "GET", "\(API.projects)?ids=7,8", nil),
            ("shelveProjects", 994, "POST", API.shelve, "{}"), ("requestProjectTags", 998, "GET", API.tags, nil),
        ]
        for (name, id, method, path, body) in sent {
            #expect(BridgeMessage.parse(try sample("webToShell", name)) == .request(id: id, method: method, path: path, body: body), "\(name)")
        }
        #expect(API.paths == [API.projects, API.shelve, API.tags] && API.paths.isSubset(of: WindowAPI.forwarded), "防：后台加了路，外框没放行")
    }
}
