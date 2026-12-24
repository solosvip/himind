import Foundation
import Shared
import Testing
@testable import Shell

// 从 HiGitHub 导入（GitHub这条线第 06 张）的消息样例。和 WindowMessageSamplesTests 同一组、同一份样例，单放一个文件（那个文件快 500 行了）。
extension WindowMessageSamplesTests {
    @Test("从 HiGitHub 导入：看一眼、导到哪了，后台写出来的和样例一样，没有的不写；网页选文件、问、看、开始、暂停补说明书，外框读得懂、转得过去")
    func higithub() throws {
        typealias API = HiGitHubAPI
        let path = "/Users/someone/Downloads/higithub-export-2026-11-19.json"
        let look = API.Look(path: path, exportedAt: Date(timeIntervalSince1970: 1_795_053_600), active: .init(total: 357, had: 12, intros: 355, covers: 340),
                            archived: .init(total: 8, had: 0, intros: 8, covers: 2), matched: 11, fresh: ["台灯", "床头的"], unreadable: 1)
        #expect(try written(look) == json(sample("higithubLook")))
        let state = API.State(phase: .done, total: 357, done: 357, added: 345, had: 12, unreadable: 1, left: 118, missing: 3,
                              held: "GitHub 限制了访问频率", until: Date(timeIntervalSince1970: 1_795_058_400))
        #expect(try written(state) == json(sample("higithubImport")))
        let nothing: [String: Any] = ["phase": "idle", "total": 0, "done": 0, "added": 0, "had": 0, "unreadable": 0, "left": 0, "missing": 0, "paused": false]
        #expect(try written(API.State()) == json(nothing))

        #expect(BridgeMessage.parse(try sample("webToShell", "pickHiGitHub")) == .pick(id: 970, what: .higithubExport))
        let sent: [(String, Int, String, String, String?)] = [
            ("requestHiGitHub", 971, "GET", API.state, nil), ("lookHiGitHub", 972, "POST", API.look, #"{"path":"\#(path)"}"#),
            ("startHiGitHub", 973, "POST", API.start, #"{"path":"\#(path)","archived":false}"#),
            ("pauseReadmes", 974, "POST", API.readmes, #"{"action":"pause"}"#),
        ]
        for (name, id, method, path, body) in sent {
            #expect(BridgeMessage.parse(try sample("webToShell", name)) == .request(id: id, method: method, path: path, body: body), "\(name)")
        }
        #expect(API.paths == Set(sent.map(\.3)) && API.paths.isSubset(of: WindowAPI.forwarded), "防：后台加了路，外框没放行")
    }
}
