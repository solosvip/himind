// 定了「在 himind 里登录一次 YouTube」。这一份给用户自己登：
// 开一个窗口（不抢焦点，点进去才到前面），里面是 Google 真的登录页，用户登 YouTube。
// - Google 说「此浏览器或应用可能不安全」：自己换成 Safari 的浏览器身份，请用户再登一次。
// - 登上以后：同一份登录，照四种放法各放一个公开视频（静音自己放），记下放没放起来：
//   甲 单独一块网页视图直接打开播放器（YouTube 的网页是「自己家」的，登录带得上）；
//   乙 https 来源的网页里嵌播放器（YouTube 那一框算「别人家」，WebKit 默认不带别人家的登录）；
//   丙 himind 自己的网址前缀（himind://app）里嵌，和现在窗口里一样；
//   丁 himind 前缀的页里嵌本机 http 地址的中转页，中转页再嵌播放器（YouTube 看得到来源）。
// 什么都不存：登录放在用完就丢的临时存储里，关掉窗口就没了。登录页上不注入任何脚本、不读用户打的字，
// 只看地址和页面上有没有「不安全」那几个字，记的结果里没有邮箱、没有登录信息，只有放没放起来。
// 用法：swift 实验/YouTube内嵌播放/登录后试放.swift <结果写到哪个文件> [视频编号]
import AppKit
import WebKit

let resultFile = URL(fileURLWithPath: CommandLine.arguments.dropFirst().first ?? "试登录结果.txt")
let video = CommandLine.arguments.dropFirst(2).first ?? "iG9CE55wbtY"
let safari = "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/27.0 Safari/605.1.15"
let start = URL(string: "https://accounts.google.com/ServiceLogin?service=youtube&continue=https%3A%2F%2Fwww.youtube.com%2F")!
let embed = "https://www.youtube.com/embed/\(video)"
// 丁用的本机中转页端口：HIMIND_YT_RELAY_PORT，实验里用 python3 -m http.server 开着中转页
let relayPort = ProcessInfo.processInfo.environment["HIMIND_YT_RELAY_PORT"] ?? "17990"

var lines: [String] = []
func note(_ line: String) {
    let stamp = DateFormatter.localizedString(from: Date(), dateStyle: .none, timeStyle: .medium)
    lines.append("\(stamp) \(line)")
    print(line)
    try? (lines.joined(separator: "\n") + "\n").write(to: resultFile, atomically: true, encoding: .utf8)
}

let store = WKWebsiteDataStore.nonPersistent()
let app = NSApplication.shared
app.setActivationPolicy(.accessory)
let window = NSWindow(contentRect: NSRect(x: 80, y: 80, width: 1120, height: 780),
                      styleMask: [.titled, .closable, .miniaturizable], backing: .buffered, defer: false)
window.title = "himind 试登录 YouTube（试验：关掉窗口登录就清掉）"
window.isReleasedWhenClosed = false
let status = NSTextField(labelWithString: "")
status.frame = NSRect(x: 16, y: 744, width: 1088, height: 24)
status.font = .systemFont(ofSize: 14, weight: .medium)
window.contentView?.addSubview(status)
func say(_ text: String) { status.stringValue = text }

// ── 登录那一块
var login: WKWebView!
var safariTried = false
var playersStarted = false

final class LoginWatch: NSObject, WKNavigationDelegate {
    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
        let path = webView.url.map { "\($0.host ?? "")\($0.path)" } ?? ""
        webView.evaluateJavaScript("/可能不安全|may not be secure|无法登录|Couldn.t sign you in/.test(document.body?.innerText || '')") { blocked, _ in
            if blocked as? Bool == true {
                note("登录页：Google 拦了（\(safariTried ? "Safari 身份" : "网页视图自带的身份")），停在 \(path)")
                if !safariTried {
                    safariTried = true
                    say("Google 拦了这种身份。已经换成 Safari 的身份，请再登一次。")
                    webView.customUserAgent = safari
                    webView.load(URLRequest(url: start))
                } else {
                    say("两种身份 Google 都拦了：在 himind 里登录不了。结果已记下，可以关掉窗口。")
                }
                return
            }
            store.httpCookieStore.getAllCookies { cookies in
                let signedIn = cookies.contains { $0.domain.hasSuffix("youtube.com") && ["LOGIN_INFO", "SAPISID", "__Secure-3PAPISID"].contains($0.name) }
                guard signedIn, !playersStarted else { return }
                playersStarted = true
                note("登录页：登上了（\(safariTried ? "Safari 身份" : "网页视图自带的身份")）")
                startPlayers()
            }
        }
    }
}
let loginWatch = LoginWatch()

// ── 放的那三块：放之前读 YouTube 回的能不能放，4 秒时静音叫它放，12 秒时报放到第几秒、有没有报错
let probe = """
window.__asked = [];
const keep = (url, text) => {
  if (!String(url).includes('/youtubei/v1/player')) return;
  try { const s = JSON.parse(text).playabilityStatus || {}; window.__asked.push(`${s.status} ${s.reason || ''}`.trim()); } catch { window.__asked.push('读不出'); }
};
const fetch0 = window.fetch;
window.fetch = async function (input, init) {
  const res = await fetch0.call(this, input, init);
  const url = typeof input === 'string' ? input : input?.url;
  if (String(url).includes('/youtubei/v1/player')) res.clone().text().then((t) => keep(url, t));
  return res;
};
setTimeout(() => { const p = document.getElementById('movie_player'); if (p?.playVideo) { p.mute?.(); p.playVideo(); } }, 4000);
setTimeout(() => {
  const error = document.querySelector('.ytp-error');
  const shown = error && getComputedStyle(error).display !== 'none' ? (error.textContent || '').replace(/\\s+/g, ' ').trim().slice(0, 80) : '没有';
  const inline = (document.documentElement.innerHTML.match(/"playabilityStatus":\\{"status":"([A-Z_]+)"/) || [])[1] || '没有';
  const v = document.querySelector('video');
  const played = v ? '放到 ' + v.currentTime.toFixed(1) + ' 秒' : '没有画面';
  const signed = window.ytcfg?.get?.('LOGGED_IN') ?? '不知道';
  window.webkit.messageHandlers.probe.postMessage(`页面里写的 ${inline}｜要过的 ${window.__asked.join(' / ') || '-'}｜报错 ${shown}｜${played}｜带着登录 ${signed}`);
}, 12000);
"""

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

final class Report: NSObject, WKScriptMessageHandler {
    let name: String
    init(_ name: String) { self.name = name }
    func userContentController(_ controller: WKUserContentController, didReceive message: WKScriptMessage) {
        // 甲只认播放器本身那一页；乙、丙只认嵌着的 YouTube 那一框（外层那页和广告框也会报，不算）
        let frame = message.frameInfo
        let youtube = frame.securityOrigin.host.hasSuffix("youtube.com")
        guard name.hasPrefix("甲") ? frame.isMainFrame : (!frame.isMainFrame && youtube) else { return }
        note("\(name)：\(message.body)")
        reported += 1
        if reported == 4 { say("试完了，结果已记下。可以关掉窗口（关掉登录就清掉）。"); if skip { exit(0) } }
    }
}
var reported = 0
let skip = ProcessInfo.processInfo.environment["HIMIND_YT_SKIP_LOGIN"] == "1"
var players: [WKWebView] = []

func page(_ src: String) -> String {
    "<!doctype html><meta charset=utf-8><body style=margin:0><iframe width=256 height=144 src=\"\(src)\" "
        + "allow=\"autoplay; encrypted-media\" allowfullscreen style=border:0></iframe>"
}

func player(_ index: Int, _ name: String, configure: (WKWebViewConfiguration) -> Void, load: (WKWebView) -> Void) {
    let config = WKWebViewConfiguration()
    config.websiteDataStore = store
    config.mediaTypesRequiringUserActionForPlayback = []
    configure(config)
    config.userContentController.add(Report(name), name: "probe")
    config.userContentController.addUserScript(WKUserScript(source: probe, injectionTime: .atDocumentStart, forMainFrameOnly: false))
    let view = WKWebView(frame: NSRect(x: 16 + index * 272, y: 480, width: 256, height: 144), configuration: config)
    if safariTried { view.customUserAgent = safari }
    let label = NSTextField(labelWithString: name)
    label.frame = NSRect(x: 16 + index * 272, y: 684, width: 352, height: 20)
    window.contentView?.addSubview(label)
    window.contentView?.addSubview(view)
    players.append(view)
    load(view)
}

func startPlayers() {
    login.isHidden = true
    say("登上了。下面四块各放一个公开视频（静音），十几秒后记下结果，不用点。")
    player(0, "甲 单独一块网页视图直接打开播放器", configure: { _ in }) {
        var request = URLRequest(url: URL(string: embed + "?origin=https://himind.app")!)
        request.setValue("https://himind.app/", forHTTPHeaderField: "Referer")
        $0.load(request)
    }
    player(1, "乙 https 来源的网页里嵌", configure: { _ in }) { $0.loadHTMLString(page(embed), baseURL: URL(string: "https://himind.app/")) }
    player(2, "丙 himind 自己的网址前缀里嵌", configure: { $0.setURLSchemeHandler(Scheme(page(embed + "?origin=https://himind.app")), forURLScheme: "himind") }) {
        $0.load(URLRequest(url: URL(string: "himind://app/index.html")!))
    }
    let relay = "http://127.0.0.1:\(relayPort)/relay.html?v=\(video)"
    player(3, "丁 himind 前缀里嵌本机中转页", configure: { $0.setURLSchemeHandler(Scheme(page(relay)), forURLScheme: "himind") }) {
        $0.load(URLRequest(url: URL(string: "himind://app/index.html")!))
    }
}

let loginConfig = WKWebViewConfiguration()
loginConfig.websiteDataStore = store
login = WKWebView(frame: NSRect(x: 0, y: 0, width: 1120, height: 736), configuration: loginConfig)
login.navigationDelegate = loginWatch
window.contentView?.addSubview(login)
say("请在下面登录你的 YouTube（Google 账号）。登上以后会自己试放，不用别的操作。")
note("开始：视频 \(video)，先用网页视图自带的浏览器身份")
// 自检用（AI 跑）：HIMIND_YT_SKIP_LOGIN=1 不登录、窗口放屏幕外，只看三块报不报得上来
if ProcessInfo.processInfo.environment["HIMIND_YT_SKIP_LOGIN"] == "1" {
    window.setFrameOrigin(NSPoint(x: -4000, y: -4000))
    playersStarted = true
    startPlayers()
} else {
    login.load(URLRequest(url: start))
}
window.orderFrontRegardless()

final class Closer: NSObject, NSWindowDelegate {
    func windowWillClose(_ notification: Notification) { note("窗口关了"); exit(0) }
}
let closer = Closer()
window.delegate = closer
app.run()
