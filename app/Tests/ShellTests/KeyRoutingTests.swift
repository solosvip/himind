import AppKit
import Testing
import WebKit
@testable import Shell

// 键先给网页、再给菜单栏（待定第 40 张）：设置「快捷键」里等着按键时，连 ⌘Q、⌘W 也由网页接住，不会真的退出、关窗口。
// 系统网页视图的规矩：带 ⌘ 的键先交给网页，网页拦下（preventDefault）就到此为止，没拦才重新发给菜单栏。哪天系统改了这条，这里先知道。
@MainActor @Suite struct KeyRoutingTests {
    @Test("网页拦下的 ⌘Q 到不了菜单栏；没拦的照旧是菜单栏的", .serialized, arguments: [true, false]) func pageFirst(caught: Bool) async throws {
        let app = NSApplication.shared
        let counter = Counter()
        let quit = NSMenuItem(title: "退出", action: #selector(Counter.count), keyEquivalent: "q")
        quit.target = counter
        let menu = NSMenu(), head = NSMenuItem()
        head.submenu = NSMenu()
        head.submenu?.addItem(quit)
        menu.addItem(head)
        let before = app.mainMenu
        app.mainMenu = menu
        defer { app.mainMenu = before }

        let view = WKWebView(frame: NSRect(x: 0, y: 0, width: 300, height: 200))
        let window = NSWindow(contentRect: view.frame, styleMask: [.titled], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.contentView = view
        view.loadHTMLString("<script>window.got = []; addEventListener('keydown', (event) => { got.push(event.code + event.metaKey); \(caught ? "event.preventDefault();" : "") }, true)</script>", baseURL: nil)
        for _ in Patience() {
            if (try? await view.evaluateJavaScript("Array.isArray(window.got)") as? Bool) == true { break }
            try await Task.sleep(for: .milliseconds(20))
        }
        #expect(window.makeFirstResponder(view))

        let event = try #require(NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: .command, timestamp: ProcessInfo.processInfo.systemUptime,
                                                  windowNumber: window.windowNumber, context: nil, characters: "q", charactersIgnoringModifiers: "q", isARepeat: false, keyCode: 12))
        #expect(view.performKeyEquivalent(with: event), "键没先交给网页")
        for _ in Patience() {
            if (try? await view.evaluateJavaScript("got.join()") as? String) == "KeyQtrue" { break }
            try await Task.sleep(for: .milliseconds(20))
        }
        #expect(try await view.evaluateJavaScript("got.join()") as? String == "KeyQtrue")
        if caught {
            try await Task.sleep(for: .milliseconds(500))
        } else {
            for _ in Patience() { guard counter.times == 0 else { break }; try await Task.sleep(for: .milliseconds(20)) }
        }
        #expect(counter.times == (caught ? 0 : 1))
    }

    private final class Counter: NSObject {
        var times = 0
        @objc func count() { times += 1 }
    }
}
