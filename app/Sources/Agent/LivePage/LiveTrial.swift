import Foundation
import Shared
import WebKit

/// 断网试放（网页这条线第 09 张）：在看不见的窗口里照窗口里那样放几秒，隔一会儿拍一张，量它放得好不好（LiveVerdict）
@MainActor
final class LiveTrial: NSObject, WKURLSchemeHandler {
    /// 第几秒看：头几秒留给网页自己准备，看过前三回就下结论。还没放好可是在动的接着看（一步步讲的、一个字一个字打出来的），最多一分钟（LiveVerdict.waits）
    private static let seconds = [4, 5, 7] + stride(from: 11, through: 59, by: 4)
    private static let enough = 3
    /// 数网页自己画了几帧：从第一张拍完数到量的时候，约三秒
    private static let count = """
        (() => { let frames = 0; const go = () => { window.__himindFrames = ++frames; requestAnimationFrame(go); }; go(); return ""; })()
        """
    private static let measure = """
        (() => {
          const words = (document.body?.innerText || "").replace(/\\s+/g, " ").trim().length;
          const seen = (one) => { const at = one.getBoundingClientRect();
            return Math.max(0, Math.min(at.right, innerWidth) - Math.max(at.left, 0)) * Math.max(0, Math.min(at.bottom, innerHeight) - Math.max(at.top, 0)); };
          // 画布可能藏在网页自己做的零件里（shadow DOM），一层层找进去
          const canvases = (root) => [...root.querySelectorAll("*")].flatMap((one) =>
            [...(one.localName === "canvas" ? [one] : []), ...(one.shadowRoot ? canvases(one.shadowRoot) : [])]);
          const canvas = Math.max(0, ...canvases(document).map(seen)) / (innerWidth * innerHeight) * 100;
          return JSON.stringify({ words, canvas, frames: window.__himindFrames ?? 0 });
        })()
        """

    private struct Measured: Decodable {
        let words: Int
        let canvas: Double
        let frames: Int
    }

    private let shelf: LiveShelf
    private let item: Int64
    private var running: [ObjectIdentifier: Task<Void, Never>] = [:]

    private init(shelf: LiveShelf, item: Int64) {
        self.shelf = shelf
        self.item = item
    }

    /// 没放起来（网页卡死、拍不成）的是 nil，当放不好
    static func run(_ shelf: LiveShelf, item: Int64) async -> LiveVerdict? {
        let trial = LiveTrial(shelf: shelf, item: item)
        guard let url = LiveAddress(item: item, place: shelf.catalog.at).url else { return nil }
        let page = HiddenPage { $0.setURLSchemeHandler(trial, forURLScheme: LiveAddress.scheme) }
        defer { page.close() }
        page.view.load(URLRequest(url: url))
        let began = ContinuousClock.now
        var frames: [LiveFrame] = [], words: [Int] = []
        var verdict: LiveVerdict?
        for second in seconds {
            try? await Task.sleep(until: began + .seconds(second), clock: .continuous)
            guard let image = await page.shot(), let frame = LiveFrame(image) else { return verdict }
            if frames.isEmpty { _ = await page.ask(count) }
            guard let said = await page.ask(measure), let now = try? JSONDecoder().decode(Measured.self, from: Data(said.utf8)) else { return verdict }
            frames.append(frame)
            words.append(now.words)
            guard frames.count >= enough, let most = words.max(), let least = words.min() else { continue }
            let moved = zip(frames, frames.dropFirst()).map { $0.difference($1) }.max() ?? 0
            let seen = LiveVerdict(words: shelf.catalog.words, shown: most, changed: most - least, moved: moved,
                                   drawn: frame.drawn, canvas: now.canvas, frames: verdict?.frames ?? now.frames)
            guard seen.waits(at: second) else { return seen }
            verdict = seen
        }
        return verdict
    }

    func webView(_ webView: WKWebView, start task: any WKURLSchemeTask) {
        let id = ObjectIdentifier(task), shelf = shelf, item = item
        running[id] = Task {
            defer { running[id] = nil }
            guard let url = task.request.url, let address = LiveAddress(url: url), address.item == item else {
                return task.didFailWithError(URLError(.unsupportedURL))
            }
            let found = await Task.detached { try? shelf.open(address.place, item: item) }.value
            // 网页已经不要的不能再回，回了会抛异常
            guard !Task.isCancelled else { return }
            guard let found else { return task.didFailWithError(URLError(.fileDoesNotExist)) }
            let headers = address.headers(type: found.type, size: found.body.count)
            task.didReceive(HTTPURLResponse(url: url, statusCode: 200, httpVersion: "HTTP/1.1", headerFields: headers)!)
            task.didReceive(found.body)
            task.didFinish()
        }
    }

    func webView(_ webView: WKWebView, stop task: any WKURLSchemeTask) {
        running.removeValue(forKey: ObjectIdentifier(task))?.cancel()
    }
}
