import Foundation
import Shared

/// 把网页、脚本、样式里写的网址换成本地的（网页这条线第 09 张）：断了网，网页的程序要的还是原来那些东西，得让它在本地找得到。
/// 只换存下来的那几个网站：没存的留着原样，要不到就要不到。
struct LiveText {
    private let expression: NSRegularExpression?
    private let item: Int64

    /// sites：存下来的文件都来自哪些网站（带端口）
    init(item: Int64, sites: Set<String>) {
        self.item = item
        // 长的在前：a.com 不能抢了 a.com.cn 的
        let names = sites.sorted { ($0.count, $0) > ($1.count, $1) }.map { site in
            let host = site.prefix { $0 != ":" }
            // 编号要插在网站和端口中间，端口只看不吃掉
            return [host, site.dropFirst(host.count)].map { NSRegularExpression.escapedPattern(for: String($0)) }.joined(separator: "(?=") + #"(?![\w.:-]))"#
        }.joined(separator: "|")
        // https://网站、https:\/\/网站（JSON 里的写法），和引号、括号后面省了 https: 的 //网站
        let pattern = #"(?:https?:(\\?/\\?/)|(?<=["'(=])(//))("# + names + ")"
        expression = sites.isEmpty ? nil : try? NSRegularExpression(pattern: pattern, options: .caseInsensitive)
    }

    /// 要换网址的类型；图、字体、声音原样
    static func rewrites(_ type: String) -> Bool {
        ["html", "javascript", "ecmascript", "css", "json", "xml"].contains { type.lowercased().contains($0) }
    }

    func local(_ text: String, html: Bool) -> String {
        var text = text
        if let expression {
            let whole = NSRange(text.startIndex..., in: text), local = "\(LiveAddress.scheme):$1$2$3.i\(item)"
            text = expression.stringByReplacingMatches(in: text, range: whole, withTemplate: local)
        }
        guard html else { return text }
        // 内容换过了，网页自己写的校验对不上；网页自带的规定只认原来的网站
        text = text.replacing(#/\sintegrity\s*=\s*("[^"]*"|'[^']*'|[^\s>]+)/#.ignoresCase(), with: "")
        return text.replacing(#/http-equiv\s*=\s*["']?Content-Security-Policy["']?/#.ignoresCase(), with: "data-was-policy")
    }
}
