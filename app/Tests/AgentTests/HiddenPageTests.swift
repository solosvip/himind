import Testing
@testable import Agent

/// 看不见的网页（网页这条线第 09、10 张共用）：真开一个窗口拍两张
@MainActor
@Suite struct HiddenPageTests {
    #if os(macOS)
    // 只在 Mac 上：真开网页窗口
    /// 铺满的画布，隔一会儿换一回深浅
    private static let blinking = """
        <body style="margin:0"><canvas width="1280" height="900"></canvas><script>
        const pen = document.querySelector("canvas").getContext("2d"), start = performance.now();
        const go = (now) => { pen.fillStyle = (now - start) % 1000 < 500 ? "#000" : "#fff"; pen.fillRect(0, 0, 1280, 900); requestAnimationFrame(go) };
        requestAnimationFrame(go)</script>
        """

    @Test("窗口在屏幕外面，照样拍得成、画布照动（防：系统当它看不见就停画，会动的网页都当成不会动的，封面也拍不出）")
    func drawsOffScreen() async throws {
        let page = HiddenPage { _ in }
        defer { page.close() }
        page.view.loadHTMLString(Self.blinking, baseURL: nil)
        // 系统过一会儿才通知窗口「看不见了」
        try await Task.sleep(for: .seconds(2))
        var frames: [LiveFrame] = []
        for _ in 0..<6 {
            frames.append(try #require(await page.shot().flatMap(LiveFrame.init), "没拍成"))
            try await Task.sleep(for: .milliseconds(180))
        }
        #expect(zip(frames, frames.dropFirst()).contains { $0.difference($1) > 90 }, "画布没动")
    }
    #endif
}
