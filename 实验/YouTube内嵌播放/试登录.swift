// 定了「在 himind 里登录一次 YouTube」，先试 Google 让不让在 himind 这种应用自带的网页视图里登录。
// 这一步 AI 自己试：屏幕外开一个网页视图打开 Google 登录页，填一个编出来的邮箱（不是用户的）点「下一步」，读它回什么：
// 「此浏览器或应用可能不安全」就是拦了；「找不到您的 Google 账号」就是没拦、照常往下走。
// 用法：swift 实验/YouTube内嵌播放/试登录.swift <默认|Safari>；只读页面上的字，什么都不存（数据放在用完就丢的临时存储里）。
import AppKit
import WebKit

let mode = CommandLine.arguments.dropFirst().first ?? "默认"
let safari = "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/27.0 Safari/605.1.15"
let fakeEmail = "nobody@example.com"
let start = URL(string: "https://accounts.google.com/ServiceLogin?service=youtube&continue=https%3A%2F%2Fwww.youtube.com%2F")!

let app = NSApplication.shared
app.setActivationPolicy(.prohibited)
let window = NSWindow(contentRect: NSRect(x: -4000, y: -4000, width: 1000, height: 800), styleMask: [.borderless], backing: .buffered, defer: false)
let config = WKWebViewConfiguration()
config.websiteDataStore = .nonPersistent()
let view = WKWebView(frame: NSRect(x: 0, y: 0, width: 1000, height: 800), configuration: config)
if mode == "Safari" { view.customUserAgent = safari }
window.contentView?.addSubview(view)

func run(_ script: String, _ done: @escaping (String) -> Void) {
    view.evaluateJavaScript(script) { result, error in done(error.map { "出错：\($0.localizedDescription)" } ?? "\(result ?? "")") }
}

func read(_ when: String, then next: (() -> Void)? = nil) {
    let script = "location.href.slice(0, 90) + ' ｜ ' + (document.body ? document.body.innerText.replace(/\\s+/g, ' ').slice(0, 260) : '')"
    run(script) { text in
        print("【\(mode)】\(when)：\(text)")
        next?()
    }
}

final class Loaded: NSObject, WKNavigationDelegate {
    var first = true
    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
        guard first else { return }
        first = false
        DispatchQueue.main.asyncAfter(deadline: .now() + 3) {
            read("打开登录页") {
                // 像人一样：点进输入框、打字（insertText 会走页面自己的输入事件），停一下再点「下一步」
                let fill = """
                (() => { const box = document.querySelector('#identifierId, input[name=identifier], input[type=email]'); if (!box) return '没有邮箱框';
                  box.focus(); document.execCommand('insertText', false, '\(fakeEmail)'); return '填好了'; })()
                """
                run(fill) { said in
                    print("【\(mode)】\(said)")
                    DispatchQueue.main.asyncAfter(deadline: .now() + 2) {
                        let next = "(() => { const b = document.querySelector('#identifierNext button, #identifierNext');"
                            + " if (!b) return '没有下一步'; b.click(); return '点了下一步'; })()"
                        run(next) { said in
                            print("【\(mode)】\(said)")
                            DispatchQueue.main.asyncAfter(deadline: .now() + 6) { read("点了下一步 6 秒后") { exit(0) } }
                        }
                    }
                }
            }
        }
    }
}

let loaded = Loaded()
view.navigationDelegate = loaded
print("【\(mode)】浏览器身份：\(mode == "Safari" ? safari : "网页视图自带的")")
view.load(URLRequest(url: start))
DispatchQueue.main.asyncAfter(deadline: .now() + 40) { print("【\(mode)】40 秒没结果，停"); exit(1) }
app.run()
