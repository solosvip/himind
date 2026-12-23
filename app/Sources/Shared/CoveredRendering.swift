import WebKit

public extension WKWebView {
    /// 窗口被别的窗口完全挡住时网页照常排版、跑动画、拍得成。默认挡住就当「看不见」：动画帧停掉，拍一张永远等不到回话。
    /// 用的是 WebKit 没写进文档的开关（实验/外壳验证/外框/网页.swift 里试过）；哪天没有了就和不调一样。
    /// 用在检查版的窗口，和后台看不见的网页（只开几秒）；用户开着的窗口不用，挡住时停下来省电。
    func keepRenderingWhenCovered() {
        guard responds(to: Selector(("_setWindowOcclusionDetectionEnabled:"))) else { return }
        setValue(false, forKey: "windowOcclusionDetectionEnabled")
    }
}
