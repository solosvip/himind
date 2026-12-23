import Foundation
import Shared
import Testing
@testable import Shell

// 插件提示里的「在 himind 里看」（公众号这条线第 05 张）：himind://open?source=…&item=… 外框读成要打开的那一条（ShowLink），
// 叫网页到那个来源、打开它（show）；网页还没准备好（刚打开 himind、正在重新加载）先记着，网页说 ready 以后再说。
@MainActor
@Suite struct ShowItemTests {
    @Test("链接读得懂：来源、编号都对才算；只写 himind://open 的（「打开 himind」）不算；外面来的乱写的不认")
    func parses() {
        let link = ShowLink(URL(string: "himind://open?source=wechat&item=42")!)
        #expect(link == ShowLink(URL(string: "himind://open?item=42&source=wechat")!))
        #expect(link?.source == "wechat" && link?.item == 42)
        for bad in ["himind://open", "himind://open?source=wechat", "himind://open?item=42", "himind://open?source=wechat&item=0",
                    "himind://open?source=wechat&item=-3", "himind://open?source=wechat&item=4x", "himind://open?source=WeChat&item=42",
                    "himind://open?source=../settings&item=42", "himind://app/index.html?source=wechat&item=42", "https://open?source=wechat&item=42"] {
            #expect(ShowLink(URL(string: bad)!) == nil, "\(bad)")
        }
    }

    @Test("网页准备好了：马上叫它打开；没准备好：先记着，网页说 ready 时排在窗口、后台那两句后面说，只说一回")
    func waitsForReady() throws {
        var sent: [[String: Any]] = []
        let bridge = Bridge(client: AgentClient(port: 1, configuration: .ephemeral)) { sent.append($0) }
        let link = try #require(ShowLink(URL(string: "himind://open?source=wechat&item=42")!))
        bridge.showItem(link)
        #expect(sent.isEmpty, "防：himind 刚打开、网页还没开好就说，网页收不到，点了「在 himind 里看」只打开了 himind")

        bridge.receive(.ready)
        #expect(sent.compactMap { $0["type"] as? String } == ["active", "show"])
        let samples = WindowMessageSamplesTests()
        #expect(try samples.json(try #require(sent.last)) == samples.json(samples.sample("shellToWeb", "show")), "防：外框写的和网页认的格式对不上")

        bridge.reset()
        bridge.receive(.ready)
        #expect(sent.filter { $0["type"] as? String == "show" }.count == 1, "防：网页重新加载一回又跳回那一条")

        bridge.showItem(try #require(ShowLink(URL(string: "himind://open?source=x&item=7")!)))
        #expect(sent.last?["source"] as? String == "x" && sent.last?["item"] as? Int64 == 7)
    }
}
