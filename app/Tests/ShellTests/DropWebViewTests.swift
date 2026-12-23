import AppKit
import Testing
import WebKit
@testable import Shell

// 从访达拖文件进窗口（DropWebView）：真的拖要动鼠标，这里造一个拖动，照系统的次序喂给真的网页引擎。
// 网页那边的蒙层由网页检查看（web/checks/media.sh）；这里看引擎接不接、松手时文件交没交给外框。
@MainActor
@Suite(.serialized)
struct DropWebViewTests {
    /// 和 web/src/drop 一样的应法：有文件进来就接，说是拷贝
    private static let page = """
    <!doctype html><body style="margin:0;height:100vh"><script>
    window.heard = [];
    for (const name of ['dragenter', 'dragover', 'dragleave', 'drop']) addEventListener(name, (event) => {
      if (heard.at(-1) !== name) heard.push(name);
      if (!event.dataTransfer.types.includes('Files')) return;
      event.preventDefault();
      if (name === 'dragover') event.dataTransfer.dropEffect = 'copy';
    });
    </script>
    """

    @Test("从访达拖一个 PDF 进窗口：网页接得住；松手时外框拿到它的路径，网页收到「拖走了」、收不到松手")
    func dropsFile() async throws {
        let file = FileManager.default.temporaryDirectory.appending(path: "拖进来-\(UUID().uuidString).pdf")
        try Data("%PDF-1.4\n%%EOF\n".utf8).write(to: file)
        defer { try? FileManager.default.removeItem(at: file) }
        let (window, view) = try await Self.open()
        defer { window.close() }
        var taken: [URL] = []
        view.onFiles = { taken = $0 }

        let drag = FakeDrag([file], in: window)
        defer { drag.draggingPasteboard.releaseGlobally() }
        try await Self.hover(view, drag)
        #expect(view.prepareForDragOperation(drag))
        #expect(view.performDragOperation(drag))
        #expect(taken.map(\.standardizedFileURL) == [file.standardizedFileURL], "防：松手以后文件没交给外框，拖了没反应")
        try await Self.until("网页收到拖走了") { try await Self.heard(view).last == "dragleave" }
        #expect(try await Self.heard(view).contains("drop") == false, "防：网页也收一遍，几个 G 读进网页里")
    }

    /// 窗口放在屏幕外面：不上屏的窗口，引擎一直回「不接」
    private static func open() async throws -> (NSWindow, DropWebView) {
        let config = WKWebViewConfiguration()
        config.websiteDataStore = .nonPersistent()
        let view = DropWebView(frame: NSRect(x: 0, y: 0, width: 600, height: 400), configuration: config)
        let window = NSWindow(contentRect: view.frame, styleMask: [.titled], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.contentView = view
        window.setFrameOrigin(NSPoint(x: -20000, y: -20000))
        window.orderBack(nil)
        view.loadHTMLString(page, baseURL: nil)
        try await until("网页开好") { try await view.evaluateJavaScript("Array.isArray(window.heard)") as? Bool == true }
        return (window, view)
    }

    /// 拖进来、在里面挪，挪到网页说接（真的拖也是这样：系统隔一会儿问一回接不接）
    private static func hover(_ view: DropWebView, _ drag: FakeDrag) async throws {
        _ = view.draggingEntered(drag)
        try await until("网页说接") {
            drag.draggingLocation.x = drag.draggingLocation.x > 400 ? 200 : drag.draggingLocation.x + 5
            return view.draggingUpdated(drag) == .copy
        }
    }

    private static func heard(_ view: WKWebView) async throws -> [String] { try await view.evaluateJavaScript("window.heard") as? [String] ?? [] }

    private static func until(_ what: String, _ met: () async throws -> Bool) async throws {
        for _ in Patience() {
            if (try? await met()) == true { return }
            try await Task.sleep(for: .milliseconds(50))
        }
        Issue.record("\(Patience.ranOut)：\(what)")
        throw CancellationError()
    }
}

/// 从别的程序拖来的几个文件（draggingSource 是空的），放在自己的剪贴板里，不碰系统正在用的那个
@MainActor
private final class FakeDrag: NSObject, @MainActor NSDraggingInfo {
    let draggingPasteboard = NSPasteboard.withUniqueName()
    weak var draggingDestinationWindow: NSWindow?
    var draggingLocation = NSPoint(x: 200, y: 200)

    init(_ files: [URL], in window: NSWindow) {
        draggingDestinationWindow = window
        draggingPasteboard.clearContents()
        draggingPasteboard.writeObjects(files as [NSURL])
    }

    var draggingSourceOperationMask: NSDragOperation { [.copy, .link, .generic] }
    var draggedImageLocation: NSPoint { draggingLocation }
    var draggedImage: NSImage? { nil }
    var draggingSource: Any? { nil }
    var draggingSequenceNumber: Int { 1 }
    var draggingFormation = NSDraggingFormation.default
    var animatesToDestination = false
    var numberOfValidItemsForDrop = 1
    var springLoadingHighlight: NSSpringLoadingHighlight { .none }
    func slideDraggedImage(to screenPoint: NSPoint) {}
    func resetSpringLoading() {}
    func enumerateDraggingItems(options: NSDraggingItemEnumerationOptions, for view: NSView?, classes: [AnyClass],
                                searchOptions: [NSPasteboard.ReadingOptionKey: Any],
                                using block: @escaping (NSDraggingItem, Int, UnsafeMutablePointer<ObjCBool>) -> Void) {}
}
