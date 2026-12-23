import AppKit
import WebKit

/// 从访达（别的程序）拖文件进窗口（电脑上的文件，第 01 张）：拖着的时候网页照常蒙一层（web 的 drop），
/// 松手时外框接走文件的路径自己收——网页里拿不到路径，也不该把几个 G 读进网页里。页面里自己拖起来的东西照旧交给网页。
final class DropWebView: WKWebView {
    /// 松手给的那几个文件；没设（还没连后台的窗口）就照网页引擎原来的办
    var onFiles: (@MainActor ([URL]) -> Void)?

    override func performDragOperation(_ sender: any NSDraggingInfo) -> Bool {
        if sender.draggingSource == nil, let onFiles, case let files = Self.files(on: sender.draggingPasteboard), !files.isEmpty {
            super.draggingExited(sender)  // 网页那层蒙层收起
            onFiles(files)
            return true
        }
        return super.performDragOperation(sender)
    }

    static func files(on pasteboard: NSPasteboard) -> [URL] {
        (pasteboard.readObjects(forClasses: [NSURL.self], options: [.urlReadingFileURLsOnly: true]) as? [URL]) ?? []
    }
}
