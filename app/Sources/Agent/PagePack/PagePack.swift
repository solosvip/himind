import CryptoKit
import Foundation

/// 普通网页的原版（网页这条线第 03 张，docs/adr/0019）：把 Chrome 的整页打包拆成 原版.html 加 原版/ 一个文件夹。
///   - 地址换成本地那一份；包里没有的（字体、还没滚到的图）先写好名字、列进 missing，由后台照原地址补下；
///   - 脚本、事件、外部的框、表单提交、自动刷新、音频视频的片源都不要，himind 自己的小圆钮去掉；
///   - 跟屏幕高度走的尺寸照存的那一刻定死（PageStyle）。
/// 清理哪里漏了也不怕：原版自带的规定不许跑程序、只许从本地拿东西（policy）。
struct PagePack {
    struct Missing: Codable, Sendable, Equatable {
        enum Kind: String, Codable, Sendable { case picture, font }
        let name: String
        let url: String
        let kind: Kind
    }

    /// 原版为什么没存成：插件说的（太大、Chrome 没打成包），或者后台拆不开
    enum Problem: String, Sendable, CaseIterable {
        case tooBig = "too_big"
        case notPacked = "not_packed"
        case unreadable
    }

    static let folder = "原版"
    /// 写在 <html> 上：认得出是 himind 拆的原版，值是存的那一刻屏幕多高（框里那一小段照它定第一屏）
    static let mark = "data-himind-original"
    static let mostFonts = 60
    static let mostPictures = 400

    /// 存的是哪一页
    let location: String
    private(set) var html = ""
    /// 文件夹里的：名字 → 内容
    private(set) var files: [String: Data] = [:]
    private(set) var missing: [Missing] = []

    static let policy = "default-src 'none'; img-src 'self' data: file:; style-src 'self' 'unsafe-inline' file:; font-src 'self' data: file:; "
        + "frame-src 'self' file:; base-uri 'none'; form-action 'none'"

    init(_ data: Data, screen: PageStyle.Screen) throws(MHTML.Unreadable) {
        let pack = try MHTML(data)
        location = pack.location
        let builder = Builder(pack, screen: screen)
        html = builder.page(0)
        files = builder.files
        missing = builder.missing
    }

    // MARK: - 换

    private final class Builder {
        let parts: [MHTML.Part]
        let screen: PageStyle.Screen
        var files: [String: Data] = [:]
        var missing: [Missing] = []
        /// 地址、cid: → 第几份
        private var known: [String: Int] = [:]
        private var names: [Int: String] = [:]
        private var wanted: [String: String] = [:]
        private var building: Set<Int> = []
        private lazy var shown: Set<UInt32> = Set(texts.flatMap { $0.unicodeScalars.map(\.value) })
        private let texts: [String]

        init(_ pack: MHTML, screen: PageStyle.Screen) {
            parts = pack.parts
            self.screen = screen
            texts = pack.parts.map { ["text/html", "application/xhtml+xml"].contains($0.type) ? PagePack.text($0) : "" }
            for (index, part) in pack.parts.enumerated().dropFirst() {
                if let id = part.id { known["cid:" + id] = known["cid:" + id] ?? index }
                if !part.location.isEmpty { known[part.location] = known[part.location] ?? index }
            }
        }

        /// 第几份在文件夹里叫什么；内容一样的是同一个名字，重新抓取时没变的不动
        func name(_ index: Int) -> String? {
            if let name = names[index] { return name }
            let part = parts[index]
            let data: Data
            switch part.type {
            case "text/css": data = Data(style(part.location, prefix: "").sheet(PagePack.text(part)).utf8)
            case "text/html", "application/xhtml+xml":
                // 框里又套着自己的：不往下套
                guard building.insert(index).inserted else { return nil }
                defer { building.remove(index) }
                data = Data(page(index).utf8)
            case _ where part.type.hasPrefix("image/") || part.type.hasPrefix("font/"): data = part.data
            default: return nil
            }
            let name = PagePack.hash(data) + PagePack.ending(part.type)
            names[index] = name
            files[name] = data
            return name
        }

        /// 一个地址在本地叫什么。包里没有的照 kind 记下来补（不补的给 nil）
        func local(_ address: String, base: String, missing kind: Missing.Kind?) -> String? {
            let address = address.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !address.isEmpty, !address.hasPrefix("#"), !address.lowercased().hasPrefix("data:") else { return nil }
            let full = address.hasPrefix("cid:") ? address : PagePack.resolved(address, base)
            guard let full else { return nil }
            let (page, anchor) = PagePack.split(full)
            if let index = known[full] ?? known[page] { return name(index).map { $0 + anchor } }
            guard let kind, XHTML.isWeb(page) else { return nil }
            if let name = wanted[page] { return name + anchor }
            guard missing.count(where: { $0.kind == kind }) < (kind == .font ? PagePack.mostFonts : PagePack.mostPictures) else { return nil }
            let name = PagePack.hash(Data(page.utf8)) + PagePack.ending(address: page, kind)
            wanted[page] = name
            missing.append(Missing(name: name, url: page, kind: kind))
            return name + anchor
        }

        func has(_ address: String, base: String) -> Bool {
            guard let full = PagePack.resolved(address, base) else { return false }
            return known[full] != nil || known[PagePack.split(full).0] != nil
        }

        /// base：样式里的地址照谁算；prefix：从写它的那份文件到文件夹怎么走
        func style(_ base: String, prefix: String) -> PageStyle {
            PageStyle(screen: screen, swap: { [unowned self] address, use in
                // 样式里写着、包里没有的图：当时没显示出来（要显示的浏览器已经下了），不补
                local(address, base: base, missing: use == .font ? .font : nil).map { prefix + $0 }
            }, shows: { [unowned self] ranges in
                ranges.contains { range in range.count > shown.count ? shown.contains { range.contains($0) } : range.contains { shown.contains($0) } }
            })
        }

        /// 第几份网页（0 是最外面那一张，写成 原版.html；别的是页内的框，和图放在一起）
        func page(_ index: Int) -> String {
            let part = parts[index]
            var writer = PageWriter(builder: self, base: part.location, prefix: index == 0 ? PagePack.folder + "/" : "", screen: screen)
            return writer.write(texts[index])
        }
    }

    /// 清一遍、换好地址，照原样写出来
    private struct PageWriter {
        let builder: Builder
        var base: String
        let prefix: String
        let screen: PageStyle.Screen
        private var out: [UInt8] = []
        private var headed = false
        /// 正在一个 <picture> 里：前面几个 <source> 写的地址
        private var sources: [String] = []

        init(builder: Builder, base: String, prefix: String, screen: PageStyle.Screen) {
            self.builder = builder
            self.base = base
            self.prefix = prefix
            self.screen = screen
        }

        /// 整个不要的（连里面的）
        private static let dropped: Set<String> = ["script", "noscript", "object", "applet", "portal", "title", PagePack.dot]
        /// 没有里面的、不要的
        private static let droppedVoid: Set<String> = ["base", "embed", "track", "param"]
        private static let droppedAttributes: Set<String> = [
            "integrity", "crossorigin", "nonce", "ping", "srcdoc", "action", "formaction", "target", "autofocus", "autoplay", "http-equiv", "srcset", "sizes",
            "imagesrcset", "imagesizes", "loading", "decoding", "fetchpriority", "referrerpolicy", "contenteditable", "allow", "sandbox", "download",
        ]
        private static let lazy = ["data-src", "data-original", "data-lazy-src", "data-actualsrc", "data-echo"]
        static let void: Set<String> = ["area", "base", "br", "col", "embed", "hr", "img", "input", "link", "meta", "param", "source", "track", "wbr"]

        mutating func write(_ text: String) -> String {
            var markup = PageMarkup(text)
            var inStyle = false
            while let token = markup.next() {
                switch token {
                case .text(let bytes):
                    out += inStyle ? ArraySlice(builder.style(base, prefix: prefix).sheet(String(decoding: bytes, as: UTF8.self)).utf8) : bytes
                case .doctype(let bytes): out += bytes
                case .close(let name):
                    if name.lowercased() == "style" { inStyle = false }
                    if name.lowercased() == "picture" { sources = [] }
                    add("</\(name)>")
                case .open(let tag):
                    let key = tag.key
                    if key == "base", let href = tag["href"], let full = PagePack.resolved(href, base) { base = full }
                    if Self.droppedVoid.contains(key) { continue }
                    if Self.dropped.contains(key) || (key == "template" && tag["shadowmode"] == nil && tag["shadowrootmode"] == nil) {
                        if !tag.closed { Self.skip(key, &markup) }
                        continue
                    }
                    guard let written = rewritten(tag) else { continue }
                    if key == "style" { inStyle = !tag.closed }
                    if key != "html", !headed { head(before: key) }
                    add("<" + written.name)
                    for (name, value) in written.attributes { add(" \(name)=\"\(CleanHTML.escape(value, quote: true))\"") }
                    add(tag.closed ? "/>" : ">")
                    if key == "head" { add(Self.opening) }
                }
            }
            return String(decoding: out, as: UTF8.self)
        }

        private static let opening = "<meta charset=\"utf-8\"><meta http-equiv=\"Content-Security-Policy\" content=\"\(PagePack.policy)\">"
            + "<meta name=\"referrer\" content=\"no-referrer\">"

        /// 规定要写在最前面：没有 <head> 的自己补一个
        private mutating func head(before key: String) {
            headed = true
            if key != "head" { add("<head>\(Self.opening)</head>") }
        }

        private mutating func add(_ text: String) { out += text.utf8 }

        /// 跳到这个标签收尾：里面又有同名的一层层数
        private static func skip(_ key: String, _ markup: inout PageMarkup) {
            var depth = 1
            while depth > 0, let token = markup.next() {
                if case .open(let tag) = token, tag.key == key, !tag.closed { depth += 1 }
                if case .close(let name) = token, name.lowercased() == key { depth -= 1 }
            }
        }

        /// 换好的标签；nil 是这个标签不要（不带里面的：都是没有里面的那几种）
        private mutating func rewritten(_ tag: PageMarkup.Tag) -> PageMarkup.Tag? {
            let key = tag.key
            var kept: [(name: String, value: String)] = []
            switch key {
            case "meta":
                // 深色浅色照网页自己说的画；别的（自动刷新、网页自己的规定）不要
                guard let name = tag["name"]?.lowercased(), ["color-scheme", "viewport"].contains(name) else { return nil }
            case "link":
                guard (tag["rel"] ?? "").lowercased().split(whereSeparator: \.isWhitespace).contains("stylesheet"),
                      let sheet = builder.local(tag["href"] ?? "", base: base, missing: nil) else { return nil }
                kept.append(("rel", "stylesheet"))
                kept.append(("href", prefix + sheet))
                kept += tag.attributes.filter { ["media", "disabled"].contains($0.name.lowercased()) }
                return PageMarkup.Tag(name: tag.name, attributes: kept, closed: tag.closed)
            case "source":
                sources += Self.addresses(tag["srcset"])
                return nil
            case "html":
                // 只写在最外面那一张上：页内的框照样式排，不用框里那一段管
                if !prefix.isEmpty { kept.append((PagePack.mark, String(format: "%g", screen.height))) }
            case "img":
                if let picture = picture(tag) { kept.append(("src", picture)) }
            default: break
            }
            for (name, value) in tag.attributes {
                let lower = name.lowercased()
                if lower.hasPrefix("on") || Self.droppedAttributes.contains(lower) || lower == PagePack.mark { continue }
                if let value = attribute(lower, value, on: key) { kept.append((lower == "shadowmode" ? "shadowrootmode" : name, value)) }
            }
            return PageMarkup.Tag(name: tag.name, attributes: kept, closed: tag.closed)
        }

        /// 一个属性换成什么；nil 是不要
        private func attribute(_ name: String, _ value: String, on key: String) -> String? {
            switch (name, key) {
            case ("style", _): return builder.style(base, prefix: prefix).inline(value)
            case ("src", "img"): return nil  // picture 已经写了
            case ("src", "input"), ("poster", "video"), ("background", _): return local(value)
            case ("src", "iframe"), ("src", "frame"): return builder.local(value, base: base, missing: nil).map { prefix + $0 }
            case ("src", _), ("data", _): return nil
            case ("href", "a"), ("href", "area"), ("xlink:href", "a"): return link(value)
            case ("href", _), ("xlink:href", _): return value.hasPrefix("#") || value.lowercased().hasPrefix("data:image/") ? value : local(value)
            default: return value.range(of: "url(", options: .caseInsensitive) == nil ? value : builder.style(base, prefix: prefix).inline(value)
            }
        }

        private func local(_ address: String) -> String? {
            if address.lowercased().hasPrefix("data:image/") { return address }
            return builder.local(address, base: base, missing: .picture).map { prefix + $0 }
        }

        /// 链接：指这一页里某一段的写成 #…，网上的写全；别的（javascript: 这类）不要
        private func link(_ value: String) -> String? {
            if value.hasPrefix("#") || value.lowercased().hasPrefix("mailto:") { return value }
            guard let full = PagePack.resolved(value, base), XHTML.isWeb(full) else { return nil }
            let (page, anchor) = PagePack.split(full)
            return !anchor.isEmpty && page == PagePack.split(builder.parts[0].location).0 ? anchor : full
        }

        /// 一张图用哪个地址：当时显示的那一张在包里，几处写法里先认包里有的；都没有的（还没滚到）认真地址，懒加载的写在 data-src 这类里
        private func picture(_ tag: PageMarkup.Tag) -> String? {
            let sets = sources + Self.addresses(tag["srcset"])
            let src = tag["src"] ?? ""
            let real = Self.lazy.compactMap { tag[$0] }.filter { !$0.isEmpty && !$0.hasPrefix("data:") }
            if let packed = (sets + [src]).first(where: { builder.has($0, base: base) }), real.isEmpty || !sets.isEmpty { return local(packed) }
            for address in real + [src] + Self.addresses(tag["data-srcset"]) + sets where !address.isEmpty {
                // src 里填的是网页自己的地址、一张空白小图的不算
                if address.hasPrefix("data:"), !real.isEmpty || !sets.isEmpty { continue }
                if PagePack.resolved(address, base) == builder.parts[0].location { continue }
                if let found = local(address) { return found }
            }
            return nil
        }

        /// srcset 里的地址，大的在前
        private static func addresses(_ set: String?) -> [String] {
            guard let set else { return [] }
            return set.split(separator: /,\s+/).compactMap { one -> (String, Double)? in
                let words = one.split(whereSeparator: \.isWhitespace)
                guard let address = words.first else { return nil }
                return (String(address), words.count > 1 ? Double(words[1].dropLast()) ?? 1 : 1)
            }.sorted { $0.1 > $1.1 }.map(\.0)
        }
    }

    // MARK: - 小工具

    /// 小圆钮的标签名（浏览器插件/平台/网页/小圆钮.js）：连同它隔开的那一层整个去掉
    static let dot = "himind-dot"

    static func hash(_ data: Data) -> String { SHA256.hash(data: data).prefix(8).map { String(format: "%02x", $0) }.joined() }

    /// 地址写全；认不出来是 nil
    static func resolved(_ address: String, _ base: String) -> String? {
        let address = address.trimmingCharacters(in: .whitespacesAndNewlines)
        if XHTML.isWeb(address) { return address }
        return URL(string: address, relativeTo: URL(string: base))?.absoluteString
    }

    /// 地址和 # 后面那截（带 #）
    static func split(_ address: String) -> (String, String) {
        guard let at = address.firstIndex(of: "#") else { return (address, "") }
        return (String(address[..<at]), String(address[at...]))
    }

    /// 一份网页、样式的字：照它自己说的编码读（老网站有 GBK 的）
    static func text(_ part: MHTML.Part) -> String {
        let start = String(decoding: part.data.prefix(4096), as: UTF8.self)
        let said = part.type == "text/css" ? start.prefixMatch(of: /@charset "([^"]+)"/)?.1 : start.firstMatch(of: /(?i)<meta[^>]*charset="?([\w-]+)/)?.1
        let name = (said ?? "utf-8").lowercased()
        guard name != "utf-8", name != "utf8" else { return String(decoding: part.data, as: UTF8.self) }
        // gb2312、gbk 照网页的规矩都当 GB18030 读
        let known = CFStringConvertIANACharSetNameToEncoding((name.hasPrefix("gb") ? "gb18030" : name) as CFString)
        guard known != kCFStringEncodingInvalidId else { return String(decoding: part.data, as: UTF8.self) }
        let encoding = String.Encoding(rawValue: CFStringConvertEncodingToNSStringEncoding(known))
        return String(data: part.data, encoding: encoding) ?? String(decoding: part.data, as: UTF8.self)
    }

    private static let endings = ["text/html": ".html", "application/xhtml+xml": ".html", "text/css": ".css", "image/svg+xml": ".svg", "image/webp": ".webp",
                                  "image/avif": ".avif", "image/png": ".png", "image/jpeg": ".jpg", "image/gif": ".gif", "image/x-icon": ".ico",
                                  "image/vnd.microsoft.icon": ".ico", "image/bmp": ".bmp", "font/woff2": ".woff2", "font/woff": ".woff"]
    /// 文件夹里认的几种，对应给窗口的类型
    static let types = ["html": "text/html; charset=utf-8", "css": "text/css; charset=utf-8", "svg": "image/svg+xml",
                        "webp": "image/webp", "avif": "image/avif",
                        "png": "image/png", "jpg": "image/jpeg", "gif": "image/gif", "ico": "image/x-icon", "bmp": "image/bmp", "woff2": "font/woff2",
                        "woff": "font/woff", "ttf": "font/ttf", "otf": "font/otf", "img": "application/octet-stream"]

    /// 是不是照这里的规矩起的名字：内容（或地址）的 16 位记号加认得的后缀。别的一律不认，跳不出那个文件夹
    static func isName(_ name: String) -> Bool {
        guard let match = name.wholeMatch(of: /[0-9a-f]{16}\.([a-z0-9]{2,5})/) else { return false }
        return types[String(match.1)] != nil
    }

    /// 给窗口的类型。补下来的图地址里没写后缀的（.img）照内容认：矢量图不说清类型，窗口不画
    static func type(_ name: String, _ data: Data) -> String {
        guard let ending = name.split(separator: ".").last.map(String.init), ending != "img" else {
            return String(decoding: data.prefix(1024), as: UTF8.self).lowercased().contains("<svg") ? "image/svg+xml" : "application/octet-stream"
        }
        return types[ending] ?? "application/octet-stream"
    }

    static func ending(_ type: String) -> String { endings[type] ?? ".img" }

    static func ending(address: String, _ kind: Missing.Kind) -> String {
        let ending = (URL(string: address)?.pathExtension ?? "").lowercased()
        let known = kind == .font ? ["woff2", "woff", "ttf", "otf"] : ["svg", "webp", "avif", "png", "jpg", "gif", "ico", "bmp"]
        if known.contains(ending) { return "." + ending }
        return kind == .font ? ".woff2" : ending == "jpeg" ? ".jpg" : ".img"
    }
}
