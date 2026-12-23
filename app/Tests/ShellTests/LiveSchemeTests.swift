import Foundation
import Testing
@testable import Shell

/// 会动的网页在窗口里能去哪（网页这条线第 09 张，LiveScheme.step）
@Suite struct LiveSchemeTests {
    private func step(_ to: String, from: String? = "himind-live://a.com.i7/x", main: Bool = false, clicked: Bool = false) throws -> LiveScheme.Step {
        LiveScheme.step(to: try #require(URL(string: to)), from: from.flatMap(URL.init(string:)), mainFrame: main, clicked: clicked)
    }

    @Test("第一回打开、网页里再嵌的框、点了页内的锚点：在框里开") func stays() throws {
        #expect(try step("himind-live://a.com.i7/x", from: "himind://app/index.html") == .stay)
        #expect(try step("himind-live://b.com.i7/frame") == .stay)
        #expect(try step("himind-live://a.com.i7/x#two", clicked: true) == .stay)
    }

    @Test("点了去别的网页的链接：换回原来的网址交给浏览器") func leaves() throws {
        #expect(try step("himind-live://b.com.i7:81/y?q=1", clicked: true) == .leave(#require(URL(string: "https://b.com:81/y?q=1"))))
        #expect(try step("https://other.com/z", main: true, clicked: true) == .leave(#require(URL(string: "https://other.com/z"))))
    }

    @Test("占掉整个窗口、去外网：都不许（防：网页自己跳走，整个 himind 变成那个网站）") func refuses() throws {
        #expect(try step("himind-live://a.com.i7/x", main: true) == .refuse)
        #expect(try step("https://evil.example.com/?q=1") == .refuse)
        #expect(try step("himind://app/index.html") == .refuse)
        #expect(try step("himind://app/index.html", clicked: true) == .refuse)
    }
}
