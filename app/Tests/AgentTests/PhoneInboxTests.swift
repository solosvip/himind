import CoreImage
import Foundation
import Shared
import Testing
@testable import Agent

// 手机收件箱（第 1 段第 25 张工单）：在临时家目录里摆一个假的 iCloud 云盘，往收件箱里放链接文件，
// 看后台收下 X 的链接、删掉那个文件，别的网站的链接留着不动；关着时一眼都不看。免费接口换成本机的假接口（拿不全的推文不存，进收件箱，公众号这条线第 17 张）。
@Suite struct PhoneInboxTests {
    static func turn(_ agent: TestAgent, _ on: Bool) async throws -> TestAgent.Reply {
        try await agent.send("PUT", PhoneAPI.inbox, body: Data(#"{"on":\#(on)}"#.utf8), origin: nil)
    }

    /// 等到条件成立
    static func waitUntil(_ condition: () async throws -> Bool) async throws {
        for _ in Patience() {
            if try await condition() { return }
            try await Task.sleep(for: .milliseconds(50))
        }
        Issue.record("\(Patience.ranOut)")
    }

    @Test("打开以后：X 的链接收下，没处点保存的悄悄记着，都从列表里删掉；没有网址的是用户自己记的，不碰") func collects() async throws {
        let remote = try FakeXServer.start(), phone = FakePhoneList()
        let agent = try await TestAgent.start(linkEndpoints: remote.endpoints, phoneList: phone.list, phoneEvery: .milliseconds(100))
        defer { agent.stop(); remote.stop() }

        let off = try await agent.get(PhoneAPI.inbox, origin: nil)
        #expect(off.body["on"] == .bool(false) && off.body["state"].string == "off", "一开始关着")
        try await Task.sleep(for: .milliseconds(300))
        #expect(phone.looks == 0, "关着时一眼都不看（不会弹窗问提醒事项的权限）")

        #expect(try await Self.turn(agent, true).body["on"] == .bool(true))
        try await Self.waitUntil { try await agent.get(PhoneAPI.inbox, origin: nil).body["state"].string == "watching" }
        phone.put("看看这个 https://x.com/alice")
        phone.put("记得买菜")
        phone.put("https://x.com/alice/status/100?s=46&t=abc")
        try await Self.waitUntil { phone.texts == ["记得买菜"] }
        #expect(try await agent.get("/v1/items").body["total"].int == 0, "免费接口拿不全：不存")
        let waiting = try await agent.get(PhoneAPI.waiting).body["links"].array ?? []
        #expect(waiting.map { [$0["source"].string, $0["url"].string, $0["via"].string] } == [["x", "https://x.com/alice/status/100", "inbox"]],
                "进收件箱，链接去掉了分享带的尾巴")
        #expect(try await agent.agent.library.keptLinks() == ["https://x.com/alice"], "没处点保存的地址：链接记下了才删，哪天支持了再存")
        let status = try await agent.get(PhoneAPI.inbox, origin: nil)
        #expect(status.body["collected"].int == 1 && status.body["collected_at"].string != nil)
        #expect(status.body["state"].string == "watching")

        // 关掉：再记的不收
        let closed = try await Self.turn(agent, false)
        #expect(closed.body["on"] == .bool(false) && closed.body["state"].string == "off")
        phone.put("https://x.com/bob/status/200")
        try await Task.sleep(for: .milliseconds(400))
        #expect(phone.texts == ["记得买菜", "https://x.com/bob/status/200"])
        #expect(try await agent.get(PhoneAPI.waiting).body["links"].array?.count == 1)
    }

    @Test("系统说列表有变动就马上去看，不等下一眼（防：手机刚记，电脑上要等到点才出来）") func rings() async throws {
        let phone = FakePhoneList()
        let agent = try await TestAgent.start(phoneList: phone.list, phoneEvery: .seconds(3600))
        defer { agent.stop() }
        _ = try await Self.turn(agent, true)
        try await Self.waitUntil { phone.looks >= 1 }
        phone.put("https://x.com/alice/status/100")
        try await Self.waitUntil { phone.texts.isEmpty }
        #expect(try await agent.get(PhoneAPI.waiting).body["links"].array?.count == 1)
    }

    @Test("系统没说有变动，隔一会儿也看一眼（防：漏了一回通知，那一条就一直不收）") func polls() async throws {
        let phone = FakePhoneList()
        let agent = try await TestAgent.start(phoneList: phone.list, phoneEvery: .milliseconds(100))
        defer { agent.stop() }
        _ = try await Self.turn(agent, true)
        try await Self.waitUntil { phone.looks >= 1 }
        phone.put("https://x.com/alice/status/100", ring: false)
        try await Self.waitUntil { phone.texts.isEmpty }
    }

    @Test("开着的记下来：后台重启以后接着看") func resumes() async throws {
        let library = TestTemp.root.appending(path: "himind-agent-test-\(UUID().uuidString)"), phone = FakePhoneList()
        defer { try? FileManager.default.removeItem(at: library) }
        let first = try await TestAgent.start(library: library, phoneList: phone.list, phoneEvery: .milliseconds(100))
        _ = try await Self.turn(first, true)
        first.stop(keepLibrary: true)
        phone.put("https://twitter.com/carol/status/300")
        let remote = try FakeXServer.start()
        let second = try await TestAgent.start(library: library, linkEndpoints: remote.endpoints, phoneList: phone.list, phoneEvery: .milliseconds(100))
        defer { second.stop(); remote.stop() }
        // 接着看是后台起来以后另起的小任务（AgentService 里 inbox.resume()，不挡后台启动）：等它接上，不在刚起来那一下就问
        // （待定第 189 张：CI 挤的那回问早了，问到的还是没开）
        try await Self.waitUntil { try await second.get(PhoneAPI.inbox, origin: nil).body["on"] == .bool(true) }
        try await Self.waitUntil { phone.texts.isEmpty }
        #expect(try await second.get(PhoneAPI.waiting).body["links"].array?.count == 1)
    }

    @Test("系统不让读提醒事项、iCloud 没打开提醒事项：说清楚是哪种；改好以后自己接上", arguments: [(PhoneList.Problem.denied, "denied"), (.noICloud, "no_icloud")])
    func notReady(problem: PhoneList.Problem, wanted: String) async throws {
        let phone = FakePhoneList()
        phone.problem = problem
        let agent = try await TestAgent.start(phoneList: phone.list, phoneEvery: .milliseconds(100))
        defer { agent.stop() }
        _ = try await Self.turn(agent, true)
        try await Self.waitUntil { try await agent.get(PhoneAPI.inbox, origin: nil).body["state"].string == wanted }
        phone.problem = nil
        try await Self.waitUntil { try await agent.get(PhoneAPI.inbox, origin: nil).body["state"].string == "watching" }
    }

    @Test("字里认哪些链接：X 的推文链接（去掉粘在后面的标点，同一个只算一次），别的网址另算") func links() {
        #expect(LinkText.find(in: "看这条：https://x.com/alice/status/100。\nhttps://x.com/alice/status/100").x == ["https://x.com/alice/status/100"])
        #expect(LinkText.find(in: "(https://mobile.twitter.com/bob/status/7) 和 https://x.com/i/web/status/8").x
                == ["https://mobile.twitter.com/bob/status/7", "https://x.com/i/web/status/8"])
        let other = LinkText.find(in: "https://example.com/x.com/alice/status/1。 https://x.com/alice")
        #expect(other.x.isEmpty && other.web.map(\.url) == ["https://example.com/x.com/alice/status/1"] && other.other == ["https://x.com/alice"],
                "别的网站归网页；X 上不是推文的算别的")
    }

    @Test("只给窗口：带 Origin 的不收；正文写错说清楚") func rejects() async throws {
        let agent = try await TestAgent.start()
        defer { agent.stop() }
        #expect(try await agent.get(PhoneAPI.inbox, origin: "chrome-extension://abc").status == 403)
        let wrong = try await agent.send("PUT", PhoneAPI.inbox, body: Data(#"{"on":"yes"}"#.utf8), origin: nil)
        #expect(wrong.status == 400 && wrong.body["error"].string == "on 要写 true 或 false")
        let extra = try await agent.send("PUT", PhoneAPI.inbox, body: Data(#"{"on":true,"folder":"/"}"#.utf8), origin: nil)
        #expect(extra.status == 400 && extra.body["error"].string == "不认识的一项：folder")
        #expect(try await agent.send("POST", PhoneAPI.inbox, body: Data("{}".utf8), origin: nil).status == 405)
    }

    #if os(macOS)
    // 只在 Mac 上：画二维码、认二维码都靠系统的图片框架
    @Test("二维码：相机扫出来就是那个链接，四周留着白边；网页拿得到") func qr() async throws {
        let link = "https://www.icloud.com/shortcuts/0123456789abcdef0123456789abcdef"
        let url = try #require(ShortcutQR.dataURL(link))
        #expect(url.hasPrefix("data:image/png;base64,"))
        let png = try #require(Data(base64Encoded: String(url.dropFirst("data:image/png;base64,".count))))
        let image = try #require(CIImage(data: png))
        let detector = try #require(CIDetector(ofType: CIDetectorTypeQRCode, context: nil, options: [CIDetectorAccuracy: CIDetectorAccuracyHigh]))
        let found = detector.features(in: image).compactMap { ($0 as? CIQRCodeFeature)?.messageString }
        #expect(found == [link])
        #expect(ShortcutQR.dataURL(nil) == nil && ShortcutQR.dataURL("") == nil)
        let agent = try await TestAgent.start()
        defer { agent.stop() }
        let shown = try #require(try await agent.get(PhoneAPI.inbox, origin: nil).body["qr"].string)
        #expect(shown == ShortcutQR.dataURL(PhoneAPI.shortcutLink))
    }
    #endif

    @Test("应用里填的那个链接是 iCloud 的快捷指令，网页拿得到（防：链接贴错、漏填，设置里扫不了）") func link() async throws {
        let link = try #require(PhoneAPI.shortcutLink)
        #expect(link.wholeMatch(of: /https:\/\/www\.icloud\.com\/shortcuts\/[0-9a-f]{32}/) != nil)
        let agent = try await TestAgent.start()
        defer { agent.stop() }
        let inbox = try await agent.get(PhoneAPI.inbox, origin: nil).body
        #expect(inbox["shortcut"].string == link)
    }
}
