import Foundation

// 把插件交来的整页（剥掉外层的公众号文章页，浏览器序列化的 XHTML）清干净、照网页的规矩写出来，就是原版.html（公众号这条线第 03 张）。
// 原版要原样（2026-12-03 和用户定：整页留下、只剥外层，不照着样子重画）：元素、id、class、data-…、样式都留着，
// 卡片的隐藏层（<template shadowrootmode>）留着，微信的样式表（只认微信放样式的网站）远程加载；但只显示、不跑程序：
//   - 整个去掉：脚本、外部框（iframe、object…）、音频、视频的片源、表单、<meta> 和 <title>（原版自己写）、指向别处的 <link>、普通的 <template>；
//   - 去掉的属性：事件（on…）、多尺寸图（srcset）、来源网址的设置、会去连外部的几样；视频去掉地址，只显示封面；SVG 里改链接的动画整个去掉；
//   - 链接只留 http(s)、mailto 和页内锚点；图（img、视频封面、SVG 的 image、样式里的背景图）换成 图片/ 里的名字，地址怎么认和 内容.md
//     一样（XHTML：懒加载的先看 data-src），同一张图同一个号；样式属性和别的属性里的 url(...) 只留页内的（#…）和写在网页里的小图，别的换成 none；
//     <style> 里的字原样写（里面引的图、字体，原版自带的规定只许从微信的网站拿）；
//   - 正文区藏正文的那两句样式（visibility、opacity）去掉。
// 名字一律不分大小写地认（浏览器读网页不分，<SCRIPT> 也是脚本）。清理哪里漏了也不怕：原版自带的规定只许从这篇文章的图所在的
// 那几个网站和微信放样式的网站拿东西（WechatOriginal），连不到别处。
// 写的时候照网页（不是 XML）：<br>、<img> 这些不写结束标签（写成 <br></br> 浏览器读成两次换行），<style> 里的字不转义（网页里 style 不认转义），
// 别的空元素照样写结束标签，SVG 里的空元素写成 <x/>。不在本地的图由资料库换回原地址（linking），和 内容.md 一样。
enum CleanHTML {
    /// 整页写成网页（root 是 <html>）。image：一张图的地址 → 写进网页的路径（图片/<文件名>）；styleSites：指向这几个网站的样式表留着；
    /// head 在全写完以后调，回的那段写在 <head> 最前面（原版的规定要等图都认完，才知道放行哪些网站）
    static func document(_ root: XMLElement, styleSites: [String], image: @escaping (String) -> String, head: () -> String) -> String {
        let writer = Writer(image: image, styleSites: styleSites)
        writer.element(root, foreign: false)
        var out = writer.out
        out.insert(contentsOf: head(), at: out.utf8.index(out.utf8.startIndex, offsetBy: writer.headAt ?? 0))
        return out
    }

    /// 网页里指向 图片/<文件名>、视频/<文件名> 的，换成原地址（remote：文件名 → 原地址；资料库照下载状态给）
    static func linking(_ page: String, remote: [String: String]) -> String {
        var page = page
        for (name, url) in remote.sorted(by: { $0.key < $1.key }) {
            for folder in Contents.File.Kind.folders {
                page = page.replacingOccurrences(of: "=\"\(folder)/\(name)\"", with: "=\"\(escape(url, quote: true))\"")
                page = page.replacingOccurrences(of: "url(\(folder)/\(name))", with: "url(\(escape(inStyle(url), quote: true)))")
            }
        }
        return page
    }

    /// 照网页的写法转义：字里的 & < >，属性值里再加引号
    static func escape(_ text: String, quote: Bool = false) -> String {
        var result = text.replacingOccurrences(of: "&", with: "&amp;").replacingOccurrences(of: "<", with: "&lt;").replacingOccurrences(of: ">", with: "&gt;")
        if quote { result = result.replacingOccurrences(of: "\"", with: "&quot;") }
        return result
    }

    /// 放进样式 url(...) 里不加引号也不会断开：空白、括号、引号、反斜杠换成编码
    private static func inStyle(_ url: String) -> String {
        var result = ""
        for scalar in url.unicodeScalars {
            if CharacterSet.whitespacesAndNewlines.contains(scalar) || "()\"'\\".unicodeScalars.contains(scalar) {
                result += String(format: "%%%02X", scalar.value)
            } else {
                result.unicodeScalars.append(scalar)
            }
        }
        return result
    }

    // MARK: - 规矩（名字都是小写，比的时候先转小写）

    /// 整个去掉（连里面的字）；<template>、<link>、<style> 另判
    private static let dropped: Set<String> = ["script", "noscript", "meta", "base", "title", "iframe", "frame", "frameset", "object", "embed",
                                               "applet", "portal", "audio", "source", "track", "form", "xmp", "plaintext", "noembed", "noframes"]
    /// 去掉的属性（on… 另判；视频的封面 poster 当图留着）
    private static let droppedAttributes: Set<String> = ["srcset", "sizes", "imagesrcset", "imagesizes", "srcdoc", "xml:base", "formaction",
                                                         "action", "ping", "background", "poster", "lowsrc", "dynsrc", "data", "codebase",
                                                         "autofocus", "http-equiv", "nonce", "referrerpolicy"]
    /// 网页里不写结束标签的
    private static let void: Set<String> = ["area", "br", "col", "hr", "img", "input", "link", "wbr"]
    /// SVG 的动画：改的是链接的整个去掉
    private static let animations: Set<String> = ["set", "animate", "animatetransform", "animatemotion"]
    /// 开头的一个换行浏览器会吞掉的
    private static let eatsNewline: Set<String> = ["pre", "listing"]

    // MARK: - 写

    private final class Writer {
        let image: (String) -> String
        let styleSites: [String]
        var out = ""
        /// <head> 的开头写完时 out 有多少字节：原版自己的几行插在这里
        var headAt: Int?

        init(image: @escaping (String) -> String, styleSites: [String]) {
            self.image = image
            self.styleSites = styleSites
        }

        func node(_ node: XMLNode, foreign: Bool) {
            switch node.kind {
            case .element: if let element = node as? XMLElement { self.element(element, foreign: foreign) }
            case .text: out += CleanHTML.escape(node.stringValue ?? "")
            default: break  // 注释、处理指令不要
            }
        }

        func element(_ element: XMLElement, foreign outer: Bool) {
            let name = element.name ?? ""
            let key = (element.localName ?? name).lowercased()
            guard kept(element, key: key) else { return }
            if CleanHTML.animations.contains(key), let target = value(element, "attributename"), target.lowercased().hasSuffix("href") { return }
            let foreign = outer || key == "svg" || key == "math"
            out += "<" + name + attributes(element, key: key).map { " " + $0 }.joined()
            let children = element.children ?? []
            if !foreign, CleanHTML.void.contains(key) { out += ">"; return }
            if foreign, children.isEmpty { out += "/>"; return }
            out += ">"
            if key == "head" { headAt = out.utf8.count }
            if key == "html", !children.contains(where: { ($0 as? XMLElement)?.localName?.lowercased() == "head" }) {
                out += "<head>"
                headAt = out.utf8.count
                out += "</head>"
            }
            if CleanHTML.eatsNewline.contains(key), children.first?.kind == .text, children.first?.stringValue?.hasPrefix("\n") == true { out += "\n" }
            if key == "style", !foreign {
                out += element.stringValue ?? ""  // 网页里 <style> 的字不认转义，照原样写（带 </style 的整个不要，见 kept）
            } else {
                // foreignObject 里面又是网页
                let inner = foreign && key != "foreignobject"
                for child in children { node(child, foreign: inner) }
            }
            out += "</" + name + ">"
        }

        /// 整个去掉的回 false：在去掉的名单里的、不是隐藏层的 <template>、不指向微信放样式的网站的 <link>、借 </style 跳出来的 <style>
        private func kept(_ element: XMLElement, key: String) -> Bool {
            switch key {
            case _ where CleanHTML.dropped.contains(key): false
            case "template": ["open", "closed"].contains(value(element, "shadowrootmode")?.lowercased() ?? "")
            case "link": sheet(element) != nil
            case "style": (element.stringValue ?? "").range(of: "</style", options: .caseInsensitive) == nil
            default: true
            }
        }

        /// 属性值，名字不分大小写
        private func value(_ element: XMLElement, _ lowercased: String) -> String? {
            element.attributes?.first { $0.name?.lowercased() == lowercased }?.stringValue
        }

        /// 指向微信放样式的网站的样式表地址；别的 <link> 是 nil
        private func sheet(_ element: XMLElement) -> String? {
            let rel = (value(element, "rel") ?? "").lowercased().split(whereSeparator: \.isWhitespace)
            let href = (value(element, "href") ?? "").trimmingCharacters(in: .whitespaces)
            guard rel.contains("stylesheet"), styleSites.contains(where: { href.lowercased().hasPrefix($0 + "/") }) else { return nil }
            return href
        }

        private func attributes(_ element: XMLElement, key: String) -> [String] {
            if key == "link" {
                let media = value(element, "media").map { [Self.attribute("media", $0)] } ?? []
                return sheet(element).map { [Self.attribute("rel", "stylesheet"), Self.attribute("href", $0)] + media } ?? []
            }
            var kept: [String] = []
            // 图的地址和 内容.md 一样认：懒加载的先看 data-src（只有 data-src 的也算），再看 src
            if key == "img", let source = picture(lazy(element) ?? value(element, "src") ?? "") { kept.append(Self.attribute("src", source)) }
            let body = value(element, "id") == "js_content"
            for attribute in element.attributes ?? [] {
                guard let name = attribute.name else { continue }
                let lower = name.lowercased()
                let value = attribute.stringValue ?? ""
                if lower.hasPrefix("on") { continue }
                let cleaned: String?
                switch lower {
                case "poster" where key == "video": cleaned = picture(value)
                case _ where CleanHTML.droppedAttributes.contains(lower): continue
                case "src" where key == "img" || key == "video": continue
                case "href" where key == "image" || key == "feimage", "xlink:href" where key == "image" || key == "feimage": cleaned = picture(value)
                case "href" where key == "a", "xlink:href" where key == "a": cleaned = link(value)
                case "src", "href", "xlink:href": cleaned = value.hasPrefix("#") ? value : nil
                case "style": cleaned = style(value, body: body)
                default: cleaned = value.range(of: "url(", options: .caseInsensitive) == nil ? value : inner(value)
                }
                guard let cleaned else { continue }
                kept.append(Self.attribute(name, cleaned))
            }
            return kept
        }

        private static func attribute(_ name: String, _ value: String) -> String { name + "=\"" + CleanHTML.escape(value, quote: true) + "\"" }

        /// 懒加载的真实地址（和 HTMLToMarkdown 一样先看 data-src）
        private func lazy(_ element: XMLElement) -> String? {
            let value = value(element, "data-src") ?? ""
            return XHTML.isWeb(value) ? value : nil
        }

        /// 图：网上的换成 图片/ 里的名字，写在网页里的小图（data:image）留着，别的不要
        private func picture(_ value: String) -> String? {
            let url = value.trimmingCharacters(in: .whitespaces)
            if XHTML.isWeb(url) { return image(url) }
            return url.lowercased().hasPrefix("data:image/") ? url : nil
        }

        private func link(_ value: String) -> String? {
            let url = value.trimmingCharacters(in: .whitespaces)
            return XHTML.isWeb(url) || url.lowercased().hasPrefix("mailto:") || url.hasPrefix("#") ? url : nil
        }

        /// 样式里的 url(...)：网上的图换成 图片/ 里的名字，页内的（#…）、写在网页里的小图留着，别的换成 none；正文区（body）去掉藏正文的两句
        private func style(_ value: String, body: Bool) -> String? {
            var style = value.replacing(XHTML.styleURL) { match in
                let url = XHTML.address(match.output)
                if XHTML.isWeb(url) { return "url(\(image(url)))" }
                return Self.local(url) ?? "none"
            }
            if body {
                style = style.replacing(/(?i)(?:^|;)\s*(?:visibility|opacity)\s*:[^;]*/) { _ in "" }
                    .trimmingCharacters(in: CharacterSet.whitespaces.union(CharacterSet(charactersIn: ";")))
                if !style.isEmpty { style += ";" }
            }
            return style.isEmpty ? nil : style
        }

        /// 别的属性里的 url(...)（SVG 的 fill、clip-path、mask、filter 这些）：只留页内的和写在网页里的小图
        private func inner(_ value: String) -> String {
            value.replacing(XHTML.styleURL) { match in Self.local(XHTML.address(match.output)) ?? "none" }
        }

        /// 不出这一页的 url(...)：页内的 #名字、写在网页里的小图（引号、反斜杠编码掉，跳不出引号）；别的是 nil
        private static func local(_ url: String) -> String? {
            if url.wholeMatch(of: /#[A-Za-z0-9_.:-]+/) != nil { return "url(\(url))" }
            guard url.lowercased().hasPrefix("data:image/") else { return nil }
            return "url(\"" + url.replacingOccurrences(of: "\\", with: "%5C").replacingOccurrences(of: "\"", with: "%22")
                .replacingOccurrences(of: "\n", with: "") + "\")"
        }
    }
}
