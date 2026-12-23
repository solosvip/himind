// YouTube 这条线开工前的验证：himind 的窗口用自己的网址前缀（himind://app/，docs/adr/0007）打开网页，
// 里面嵌 YouTube 官方播放器能不能放。照几种放法各开一个不显示的网页视图，等几秒读播放器那一框里的字（报错还是正常的播放器）。
// 用法：swift 实验/YouTube内嵌播放/试放.swift [视频编号] [本机放「包一层」那一页的端口]；只读，不点播放，结果打在终端。
import AppKit
import WebKit

let video = CommandLine.arguments.dropFirst().first ?? "iG9CE55wbtY"

final class Scheme: NSObject, WKURLSchemeHandler {
    let html: String
    init(_ html: String) { self.html = html }
    func webView(_ webView: WKWebView, start task: WKURLSchemeTask) {
        let data = Data(html.utf8)
        task.didReceive(URLResponse(url: task.request.url!, mimeType: "text/html", expectedContentLength: data.count, textEncodingName: "utf-8"))
        task.didReceive(data)
        task.didFinish()
    }
    func webView(_ webView: WKWebView, stop task: WKURLSchemeTask) {}
}

final class Watcher: NSObject, WKScriptMessageHandler {
    let name: String
    init(_ name: String) { self.name = name }
    func userContentController(_ controller: WKUserContentController, didReceive message: WKScriptMessage) {
        let frame = message.frameInfo.isMainFrame ? "外层" : "播放器那一框 \(message.frameInfo.securityOrigin.host)"
        print("【\(name)】\(frame)：\(message.body)")
    }
}

/// 每一框一开始就记下播放器向 YouTube 要的播放信息（/youtubei/v1/player 回来的 playabilityStatus：能不能放、不能放的原因），
/// 4 秒时静音叫播放器放（movie_player.playVideo，和点播放一样），9 秒后报：地址、要过几回、最后一回说的、有没有 video、页面上有没有报错那一块
let probe = """
window.__asked = [];
const note = (url, text) => {
  if (!String(url).includes('/youtubei/v1/player')) return;
  try { const s = JSON.parse(text).playabilityStatus || {}; window.__asked.push(`${s.status} ${s.reason || ''} ${s.errorScreen ? '有报错屏' : ''}`.trim()); }
  catch { window.__asked.push('读不出'); }
};
const fetch0 = window.fetch;
window.fetch = async function (input, init) {
  const res = await fetch0.call(this, input, init);
  const url = typeof input === 'string' ? input : input?.url;
  if (String(url).includes('/youtubei/v1/player')) res.clone().text().then((t) => note(url, t));
  return res;
};
const open0 = XMLHttpRequest.prototype.open;
XMLHttpRequest.prototype.open = function (m, url, ...rest) {
  this.addEventListener('load', () => note(url, this.responseText || ''));
  return open0.call(this, m, url, ...rest);
};
setTimeout(() => {
  const player = document.getElementById('movie_player');
  if (player?.playVideo) { player.mute?.(); player.playVideo(); }
}, 4000);
const report = (when) => {
  const error = document.querySelector('.ytp-error');
  const shown = error && getComputedStyle(error).display !== 'none' ? (error.textContent || '').replace(/\\s+/g, ' ').trim().slice(0, 100) : '没有';
  const inline = (document.documentElement.innerHTML.match(/"playabilityStatus":\\{"status":"([A-Z_]+)"(?:,"reason":"([^"]*)")?/) || []).slice(1).join(' ');
  const video = document.querySelector('video');
  const played = video ? `放到 ${video.currentTime.toFixed(1)} 秒` : '没有';
  const asked = `要过 ${window.__asked.length} 回：${window.__asked.join(' / ') || '-'}`;
  const where = `${when} ${location.href.slice(0, 60)}`;
  window.webkit.messageHandlers.probe.postMessage(`${where} | 页面里写的：${inline || '没有'} | ${asked} | 报错：${shown} | video：${played}`);
};
setTimeout(() => report('放之前'), 3000);
setTimeout(() => report('放了以后'), 9000);
window.addEventListener('error', (e) => window.webkit.messageHandlers.probe.postMessage(`出错：${String(e.message).slice(0, 100)}`));
"""

func page(_ src: String) -> String {
    "<!doctype html><meta charset=utf-8>"
        + "<iframe width=640 height=360 src=\"\(src)\" allow=\"autoplay; encrypted-media; picture-in-picture\" allowfullscreen></iframe>"
}

var views: [WKWebView] = []
var window: NSWindow?

/// 只试一种：HIMIND_YT_ONLY=<编号>（几个播放器同时放会互相影响，一回只试一种结果才稳）
let only = ProcessInfo.processInfo.environment["HIMIND_YT_ONLY"]

func open(_ name: String, configure: (WKWebViewConfiguration) -> Void, load: (WKWebView) -> Void) {
    if let only, !name.hasPrefix(only + " ") { return }
    let config = WKWebViewConfiguration()
    configure(config)
    config.userContentController.add(Watcher(name), name: "probe")
    config.userContentController.addUserScript(WKUserScript(source: probe, injectionTime: .atDocumentStart, forMainFrameOnly: false))
    let index = views.count
    let view = WKWebView(frame: NSRect(x: (index % 4) * 320, y: (index / 4) * 200, width: 320, height: 200), configuration: config)
    window?.contentView?.addSubview(view)
    views.append(view)
    load(view)
}

let app = NSApplication.shared
// 看得见才放：HIMIND_YT_VISIBLE=1 时窗口放在屏幕左下角、不抢焦点（照样不激活，键盘还在原来的应用）；不设时放在屏幕外，播放器会被系统压着不放
let visible = ProcessInfo.processInfo.environment["HIMIND_YT_VISIBLE"] == "1"
app.setActivationPolicy(visible ? .accessory : .prohibited)
let corner: CGFloat = visible ? 20 : -4000
window = NSWindow(contentRect: NSRect(x: corner, y: corner, width: 1280, height: 400), styleMask: [.borderless], backing: .buffered, defer: false)
if visible { window?.orderFrontRegardless() }

let embed = "https://www.youtube.com/embed/\(video)"
let nocookie = "https://www.youtube-nocookie.com/embed/\(video)"
open("1 自己的前缀里嵌 youtube.com", configure: { $0.setURLSchemeHandler(Scheme(page(embed)), forURLScheme: "himind") }) {
    $0.load(URLRequest(url: URL(string: "himind://app/index.html")!))
}
open("2 自己的前缀里嵌 youtube-nocookie.com", configure: { $0.setURLSchemeHandler(Scheme(page(nocookie)), forURLScheme: "himind") }) {
    $0.load(URLRequest(url: URL(string: "himind://app/index.html")!))
}
open("3 https 来源的网页里嵌", configure: { _ in }) { $0.loadHTMLString(page(embed), baseURL: URL(string: "https://himind.app/")) }
open("4 直接打开播放器、带上来源", configure: { _ in }) {
    var request = URLRequest(url: URL(string: embed)!)
    request.setValue("https://himind.app/", forHTTPHeaderField: "Referer")
    $0.load(request)
}
let withOrigin = embed + "?origin=https://himind.app&widget_referrer=https://himind.app/"
open("5 自己的前缀里嵌、地址带 origin", configure: { $0.setURLSchemeHandler(Scheme(page(withOrigin)), forURLScheme: "himind") }) {
    $0.load(URLRequest(url: URL(string: "himind://app/index.html")!))
}

// 6、7：本机后台那种 http://127.0.0.1 的网页（端口由第二个参数给，那一页 /yt/包一层.html 里嵌播放器）
let local = CommandLine.arguments.dropFirst(2).first.map { "http://127.0.0.1:\($0)/yt/%E5%8C%85%E4%B8%80%E5%B1%82.html" }
if let local {
    open("6 本机 http 网页里嵌", configure: { _ in }) { $0.load(URLRequest(url: URL(string: local)!)) }
    open("7 自己的前缀里嵌本机 http 那一页，那一页再嵌播放器", configure: { $0.setURLSchemeHandler(Scheme(page(local)), forURLScheme: "himind") }) {
        $0.load(URLRequest(url: URL(string: "himind://app/index.html")!))
    }
}

DispatchQueue.main.asyncAfter(deadline: .now() + 20) { exit(0) }
app.run()
