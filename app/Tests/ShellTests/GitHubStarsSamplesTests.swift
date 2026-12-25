import Foundation
import Shared
import Testing
@testable import Shell

// 跟着 GitHub 星标（GitHub这条线第 07 张）的消息样例：后台回的现在怎样、网页发的八条。和 WindowMessageSamplesTests 同一组，单放一个文件（那个文件快 500 行了）。
extension WindowMessageSamplesTests {
    @Test("GitHub 星标：后台写出来的和样例一样，没有的不写；网页要现在怎样、开关、填用户名、选收哪些、现在看一次、填钥匙、移除、看同步记录，外框读得懂、转得过去")
    func gitHubStars() throws {
        typealias API = GitHubStarsAPI
        let later = Date(timeIntervalSince1970: 1_795_058_400)
        let status = API.Status(stage: .following, on: true, user: "made-up-reader", hasKey: true, total: 128, kept: 5, left: 118, got: 12,
                                lookedAt: Date(timeIntervalSince1970: 1_795_053_600), trouble: .tooFast, until: later,
                                paused: "GitHub 限制了访问频率", pausedUntil: later)
        #expect(try written(status) == json(sample("githubStars")))
        #expect(try written(API.Status()) == json(["stage": "off", "on": false, "has_key": false, "left": 0, "skipped": 0, "got": 0, "looking": false]))
        let looked = Date(timeIntervalSince1970: 1_795_053_600)
        #expect(try written(API.Log(entries: [
            .init(kind: .failed, name: "made-up/lamp-9", at: later, problem: "项目已删除或转为私有"),
            .init(kind: .saved, name: "made-up/lamp", at: looked), .init(kind: .archived, name: "made-up/kettle", at: looked),
        ])) == json(sample("githubStarLog")))
        let sent: [(String, Int, String, String, String?)] = [
            ("requestStars", 963, "GET", API.stars, nil), ("turnStars", 964, "PUT", API.stars, #"{"on":false}"#),
            ("followStars", 965, "POST", API.user, #"{"user":"made-up-reader"}"#), ("startStars", 966, "POST", API.start, #"{"all":true}"#),
            ("lookStars", 967, "POST", API.look, "{}"), ("setStarsKey", 968, "POST", API.key, #"{"key":"made_up_read_only_key_0001"}"#),
            ("removeStars", 969, "POST", API.remove, "{}"), ("requestStarLog", 1012, "GET", API.log, nil),
        ]
        for (name, id, method, path, body) in sent {
            #expect(BridgeMessage.parse(try sample("webToShell", name)) == .request(id: id, method: method, path: path, body: body), "\(name)")
        }
        #expect(BridgeMessage.parse(try sample("webToShell", "openStarsKey")) == .open(URL(string: API.newKey)!))
        #expect(BridgeMessage.parse(try sample("webToShell", "openGitHubProfile")) == .open(URL(string: API.profileSettings)!))
        #expect(API.paths == Set(sent.map(\.3)) && API.paths.isSubset(of: WindowAPI.forwarded), "防：后台加了路，外框没放行")
    }
}
