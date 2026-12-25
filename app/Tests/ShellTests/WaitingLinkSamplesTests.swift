import Foundation
import Shared
import Testing
@testable import Shell

// 收件箱那一页（公众号这条线第 09 张）的消息样例：手机发来还没存的链接（第 17 张起还有 himind 拿不全的推文）、移出去和撤销、在 Chrome 里打开。
// 和 WindowMessageSamplesTests 同一组、同一份样例，单放一个文件（那个文件快 500 行了）。
extension WindowMessageSamplesTests {
    @Test("收件箱那一页（公众号这条线第 09 张）：后台写出来的名单和样例一样；网页要名单、移出去、撤销、重试这几条外框读得懂、转得过去") func waiting() throws {
        let short = "https://mp.weixin.qq.com/s/AbCdEf_GhIjKlMnOpQrStU"
        let long = "https://mp.weixin.qq.com/s?__biz=MzkxMjM0NTY3OA%3D%3D&mid=2650000001&idx=1&sn=0123456789abcdef0123456789abcdef"
        let waiting = PhoneAPI.Waiting(links: [
            .init(source: "wechat", url: short, receivedAt: Date(timeIntervalSince1970: 1_795_053_600), via: .telegram),
            .init(source: "wechat", url: long, receivedAt: Date(timeIntervalSince1970: 1_794_967_200), via: .inbox),
            .init(source: "x", url: "https://x.com/tool_amu/status/1880000000000000001",
                  receivedAt: Date(timeIntervalSince1970: 1_794_880_800), via: .telegram),
            .init(source: "web", url: "https://s.example.com/t/abc", receivedAt: Date(timeIntervalSince1970: 1_794_794_400), via: .inbox,
                  site: "blog.example.com"),
            .init(source: "github", url: "https://github.com/made-up-author/tiny-lamp", receivedAt: Date(timeIntervalSince1970: 1_794_708_000),
                  via: .telegram, fetch: .init(state: .failed, why: "项目不存在，或已设为私密", canRetry: true)),
            .init(source: "github", url: "https://github.com/made-up-author/second-lamp", receivedAt: Date(timeIntervalSince1970: 1_794_621_600),
                  via: .inbox, fetch: .init(state: .paused, why: "GitHub 限制了访问频率", until: Date(timeIntervalSince1970: 1_795_058_400))),
            .init(source: "github", url: "https://github.com/made-up-author/third-lamp", receivedAt: Date(timeIntervalSince1970: 1_794_535_200),
                  via: .stars, fetch: .init(state: .failed, why: "项目不存在，或已设为私密", canRetry: true)),
            .init(source: "github", url: "https://github.com/made-up-author/fourth-lamp", receivedAt: Date(timeIntervalSince1970: 1_794_448_800),
                  via: .window, fetch: .init(state: .queued)),
        ])
        #expect(try written(waiting) == json(sample("waiting")))
        #expect(BridgeMessage.parse(try sample("webToShell", "requestWaiting")) == .request(id: 134, method: "GET", path: PhoneAPI.waiting, body: nil))
        let body = #"{"url":"\#(short)"}"#
        #expect(BridgeMessage.parse(try sample("webToShell", "removeWaiting")) == .request(id: 161, method: "POST", path: PhoneAPI.removeWaiting, body: body))
        #expect(BridgeMessage.parse(try sample("webToShell", "restoreWaiting")) == .request(id: 162, method: "POST", path: PhoneAPI.restoreWaiting, body: body))
        #expect(BridgeMessage.parse(try sample("webToShell", "retryWaiting")) == .request(id: 962, method: "POST", path: PhoneAPI.retryWaiting, body: body))
        let pasted = #"{"url":"https://github.com/made-up-author/fourth-lamp"}"#
        #expect(BridgeMessage.parse(try sample("webToShell", "addWaiting")) == .request(id: 995, method: "POST", path: PhoneAPI.addWaiting, body: pasted))
        #expect(WindowAPI.forwarded.isSuperset(of: PhoneAPI.paths), "防：后台加了路，外框没放行")
    }

    @Test("在 Chrome 里打开（公众号这条线第 09 张）：网页那一条外框读得懂；没装 Chrome 时外框回的和样例一样") func openInChrome() async throws {
        let link = URL(string: "https://mp.weixin.qq.com/s/AbCdEf_GhIjKlMnOpQrStU")!
        #expect(BridgeMessage.parse(try sample("webToShell", "openInChrome")) == .chrome(id: 135, url: link))
        var replies: [[String: Any]] = []
        let bridge = Bridge(client: AgentClient(port: 1, configuration: .ephemeral), chrome: { _ in ChromeOpener.missing }) { replies.append($0) }
        bridge.receive(.chrome(id: 135, url: link))
        for _ in Patience() { guard replies.isEmpty else { break }; try await Task.sleep(for: .milliseconds(10)) }
        #expect(try json(try #require(replies.first)) == json(sample("shellToWeb", "chromeMissing")))
    }
}
