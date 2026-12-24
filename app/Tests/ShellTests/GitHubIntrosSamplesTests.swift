import Foundation
import Shared
import Testing
@testable import Shell

// AI 写 GitHub 项目的中文介绍（GitHub这条线第 08 张）的消息样例。和 WindowMessageSamplesTests 同一组、同一份样例，单放一个文件（那个文件快 500 行了）。
extension WindowMessageSamplesTests {
    @Test("AI 写项目介绍：写到哪了，后台写出来的和样例一样，没有的不写；网页问、补写、单写一个，外框读得懂、转得过去") func projectIntros() throws {
        typealias API = ProjectIntroAPI
        let state = API.State(missing: 40, waiting: 12, filling: 11, failed: 3, held: "模型繁忙，稍后自动继续", until: Date(timeIntervalSince1970: 1_795_058_400))
        #expect(try written(state) == json(sample("projectIntros")))
        #expect(try written(API.State()) == json(["missing": 0, "waiting": 0, "filling": 0, "failed": 0] as [String: Any]))

        let sent: [(String, Int, String, String, String?)] = [
            ("requestIntros", 975, "GET", API.intros, nil), ("fillIntros", 976, "POST", API.intros, #"{"action":"fill"}"#),
            ("writeIntro", 977, "POST", API.write, #"{"id":7}"#),
        ]
        for (name, id, method, path, body) in sent {
            #expect(BridgeMessage.parse(try sample("webToShell", name)) == .request(id: id, method: method, path: path, body: body), "\(name)")
        }
        #expect(API.paths == Set(sent.map(\.3)) && API.paths.isSubset(of: WindowAPI.forwarded), "防：后台加了路，外框没放行")
    }
}
