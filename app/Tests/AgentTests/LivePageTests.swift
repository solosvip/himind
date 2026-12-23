import Foundation
import Shared
import Testing
@testable import Agent

/// 会动的网页（网页这条线第 09 张）：地址怎么换、插件交来的包怎么拆、怎么判断断网放得好不好
@Suite struct LivePageTests {
    @Test("地址来回换，编号、网站、端口、问号后面的都不丢，# 后面的不算") func address() throws {
        let url = try #require(URL(string: "himind-live://cdn.example.com.i273:8443/a/b.js?v=2#top"))
        let address = try #require(LiveAddress(url: url))
        #expect(address == LiveAddress(item: 273, place: "cdn.example.com:8443/a/b.js?v=2"))
        #expect(address.url?.absoluteString == "himind-live://cdn.example.com.i273:8443/a/b.js?v=2")
        #expect(LiveAddress.place(of: "https://example.com#x") == "example.com/")
        #expect(LiveAddress.place(of: "http://example.com/a?b") == "example.com/a?b")
    }

    @Test("不是这个来源、编号不对、没写网站的都不认", arguments: [
        "himind://example.com.i273/", "himind-live://example.com.273/", "himind-live://example.com.i0/", "himind-live://example.com.i-1/",
        "himind-live://example.com.i007/", "himind-live://i273/", "himind-live://.i273/a", "himind-live://example.com/i273",
    ]) func badAddress(text: String) throws {
        #expect(LiveAddress(url: try #require(URL(string: text))) == nil)
    }

    @Test("只有 http 和 https 的网址存得下来", arguments: ["data:text/plain,a", "blob:https://a.com/1", "/a", "https:///a", ""])
    func notStored(text: String) { #expect(LiveAddress.place(of: text) == nil) }

    @Test("网页、脚本里的网址换成本地的，没存的网站和长得像的不换") func rewrite() {
        let text = LiveText(item: 5, sites: ["a.com", "a.com.cn", "cdn.b.net:81"])
        #expect(text.local(#"<script src="https://a.com/x.js"></script><img src='//a.com.cn/1.png'>"#, html: true)
            == #"<script src="himind-live://a.com.i5/x.js"></script><img src='himind-live://a.com.cn.i5/1.png'>"#)
        #expect(text.local(#"{"u":"https:\/\/cdn.b.net:81\/a"}"#, html: false) == #"{"u":"himind-live:\/\/cdn.b.net.i5:81\/a"}"#)
        #expect(text.local("url(//a.com/f.woff2)", html: false) == "url(himind-live://a.com.i5/f.woff2)")
        for same in ["https://c.com/x", "https://a.community/", "https://xa.com/", "// a.com 的说明", "https://cdn.b.net/a"] {
            #expect(text.local(same, html: false) == same)
        }
    }

    @Test("规定只许读这一条收藏自己的（防：一个存下的网页读到别的收藏存下的网页）") func ownOnly() {
        let rule = LiveAddress(item: 5, place: "a.com/").headers(type: "text/html", size: 1)["Content-Security-Policy"]
        #expect(rule?.hasPrefix("default-src himind-live://*.i5 himind-live://*.i5:* data: blob: ") == true)
    }

    @Test("网页里的校验和自带的规定去掉，脚本里的同名字不动") func rules() {
        let text = LiveText(item: 5, sites: ["a.com"])
        #expect(text.local(#"<link integrity="sha384-x" href="/a.css"><meta http-equiv="Content-Security-Policy" content="x">"#, html: true)
            == #"<link href="/a.css"><meta data-was-policy content="x">"#)
        #expect(text.local("if (a.integrity = b) c", html: false) == "if (a.integrity = b) c")
    }

    private func pack(_ head: String, _ bodies: String = "") -> Data {
        let head = Data(head.utf8)
        return Data([24, 16, 8, 0].map { UInt8(head.count >> $0 & 255) }) + head + Data(bodies.utf8)
    }

    @Test("包拆开，每个文件对得上自己的内容") func unpack() throws {
        let page = #"{"url":"https://a.com/","type":"text/html","size":3}"#
        let script = #"{"url":"https://b.com/x.js","type":"text/javascript","size":2}"#
        let data = pack(#"{"at":"https://a.com/#x","words":9,"files":["# + page + "," + script + "]}", "abcde")
        // 从一大块里切出来的一段，开头不是第 0 个字节
        let read = try LivePack((Data([1, 2]) + data).dropFirst(2))
        #expect(read.head.words == 9)
        #expect(read.bodies.map { String(decoding: $0, as: UTF8.self) } == ["abc", "de"])
    }

    @Test("缺一截、多一截、没有网页自己、目录不对的都不收", arguments: [
        (#"{"at":"https://a.com/","words":1,"files":[{"url":"https://a.com/","type":"text/html","size":9}]}"#, "abc"),
        (#"{"at":"https://a.com/","words":1,"files":[{"url":"https://a.com/","type":"text/html","size":1}]}"#, "abc"),
        (#"{"at":"https://a.com/","words":1,"files":[{"url":"https://a.com/","type":"text/html","size":-1}]}"#, ""),
        (#"{"at":"https://a.com/","words":1,"files":[{"url":"https://a.com/b","type":"text/html","size":3}]}"#, "abc"),
        ("不是目录", ""),
    ]) func badPack(head: String, bodies: String) {
        #expect(throws: LivePack.Unreadable.self) { try LivePack(pack(head, bodies)) }
    }

    @Test("目录说的长度超过整个包，不越界") func shortPack() {
        #expect(throws: LivePack.Unreadable.self) { try LivePack(Data([255, 255, 255, 255, 1])) }
        #expect(throws: LivePack.Unreadable.self) { try LivePack(Data([0, 0])) }
    }

    /// 数字照 2026-12-22 断网重放十二个网站量出来的（工单第 09 张）
    @Test("会动的留，普通文章、离不开网站的不留", arguments: [
        ("齿轮文章", 26_634, 26_632, 2.7, 30.0, 0.0, true), ("三维例子没有字", 0, 0, 13.8, 20.0, 100.0, true),
        ("点了才动的小游戏", 21, 21, 0.0, 60.0, 72.0, true), ("普通文章", 66_721, 66_721, 0.0, 20.0, 0.0, false),
        ("只剩载入失败", 5_170, 215, 5.0, 20.0, 0.0, false), ("一片白在闪", 0, 0, 5.0, 0.2, 100.0, false),
    ]) func verdict(name: String, words: Int, shown: Int, moved: Double, drawn: Double, canvas: Double, plays: Bool) {
        #expect(LiveVerdict(words: words, shown: shown, moved: moved, drawn: drawn, canvas: canvas).plays == plays, "\(name)")
    }

    @Test("字自己在变的：够一半就算；少了一大半的、只变一两个字的照旧看九成（防：一步步讲的演示正好放到字少的那一步，被当成放不好）", arguments: [
        ("一步步讲，这一步字少", 844, 520, 30, true), ("一个字一个字打，打到六成", 2_000, 1_200, 700, true),
        ("字在变，可少了一大半", 5_170, 600, 385, false), ("倒数几秒重连，只变一个字", 844, 700, 1, false), ("几个字的小演示", 40, 24, 3, false),
    ]) func telling(name: String, words: Int, shown: Int, changed: Int, plays: Bool) {
        #expect(LiveVerdict(words: words, shown: shown, changed: changed, moved: 5, drawn: 20, canvas: 0).plays == plays, "\(name)")
    }

    @Test("还没放好可是在动、字在变的接着看，一片白的等到第 20 秒；放好了的、不动也不变的不看了（防：字还没打完就下结论；普通文章白看一分钟）", arguments: [
        ("刚打了一成字", 7, 2_000, 200, 150, 5.0, 20.0, true), ("五十秒了字还在出来", 51, 900, 200, 190, 0.0, 20.0, true),
        ("在动，字还没出来", 7, 900, 9, 0, 5.0, 20.0, true), ("放好了", 7, 900, 900, 0, 5.0, 20.0, false),
        ("一片白，开场还没到", 7, 300, 0, 0, 0.0, 0.0, true), ("二十多秒了还是一片白", 23, 300, 0, 0, 0.0, 0.0, false),
        ("普通文章", 7, 66_721, 66_721, 0, 0.0, 20.0, false), ("只剩载入失败", 7, 5_170, 215, 0, 0.0, 2.0, false),
    ]) func waits(name: String, second: Int, words: Int, shown: Int, changed: Int, moved: Double, drawn: Double, goes: Bool) {
        #expect(LiveVerdict(words: words, shown: shown, changed: changed, moved: moved, drawn: drawn, canvas: 0).waits(at: second) == goes, "\(name)")
    }

    @Test("没判成会动、画面又推不动的不算数；画得慢可还是动了的算（防：转文字时存网页，会动的当成不会动的丢掉）") func starved() {
        let still = { LiveVerdict(words: 9, shown: 9, moved: 0, drawn: 20, canvas: 0, frames: $0) }
        #expect(!still(3).counts && still(170).counts)
        #expect(LiveVerdict(words: 9, shown: 9, moved: 5, drawn: 20, canvas: 0, frames: 3).counts)
    }
}
