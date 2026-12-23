import Foundation

// 读插件交来的文章正文（浏览器序列化出来的 XHTML）：转 内容.md（HTMLToMarkdown）、写原版（CleanHTML）都从这里读，读法一样，
// 认网址、认样式里的图也是同一套（两边编的图号才对得上）。
// 系统的 XML 工具不管怎么设都会把标签之间单独的空白吞掉（`<b>Hello</b> <i>world</i>` 读出来两个词粘在一起），
// 所以读之前在这种空白前面垫一个记号（文章里不会有的非字符 U+FDD0），读完从每段字里去掉，空白就原样留下了。
enum XHTML {
    /// 正文读不懂（不是完整的 XHTML、带文档类型声明、空的）
    struct Unreadable: Error, CustomStringConvertible {
        let description: String
    }

    /// 读不懂的抛 Unreadable
    static func root(_ xhtml: String) throws -> XMLElement {
        // 文档类型声明、实体定义一概不收：浏览器序列化一段正文不会带，带了的可能是想让解析器去读别的文件
        guard xhtml.range(of: "<!DOCTYPE", options: .caseInsensitive) == nil, xhtml.range(of: "<!ENTITY", options: .caseInsensitive) == nil else {
            throw Unreadable(description: "正文里有文档类型声明")
        }
        // XMLSerializer 把不换行空格写成 &nbsp;，XML 不认这个名字
        let prepared = xhtml.replacingOccurrences(of: mark, with: "").replacingOccurrences(of: "&nbsp;", with: "&#160;")
            .replacing(/>(\s+)</) { ">" + mark + $0.output.1 + "<" }
        #if os(Linux)
        try check(prepared)
        #endif
        let document: XMLDocument
        do {
            document = try XMLDocument(xmlString: prepared, options: [.nodePreserveWhitespace, .nodeLoadExternalEntitiesNever])
        } catch {
            throw Unreadable(description: "正文不是完整的 XHTML：\(error.localizedDescription)")
        }
        guard let root = document.rootElement() else { throw Unreadable(description: "正文是空的") }
        unmark(root)
        return root
    }

    /// root 里头一个 id 是这个的元素（自己也算），照出现先后找；卡片的隐藏层（template）里的不找
    static func element(id: String, in root: XMLElement) -> XMLElement? {
        if root.attribute(forName: "id")?.stringValue == id { return root }
        for case let child as XMLElement in root.children ?? [] where child.localName?.lowercased() != "template" {
            if let found = element(id: id, in: child) { return found }
        }
        return nil
    }

    /// 网上的地址（http、https）
    static func isWeb(_ url: String) -> Bool {
        let url = url.trimmingCharacters(in: .whitespaces)
        return url.hasPrefix("https://") || url.hasPrefix("http://")
    }

    /// 样式里写的 url(...)（背景图这些），按出现顺序；大小写都认（URL( 也是）
    static func urls(inStyle style: String) -> [String] {
        style.contains("(") ? style.matches(of: styleURL).map { address($0.output) } : []
    }

    /// 样式里的 url(...)：带双引号、单引号、不带引号三种写法
    static var styleURL: Regex<(Substring, Substring?, Substring?, Substring?)> { /(?i)url\(\s*(?:"([^"]*)"|'([^']*)'|([^)'"]*))\s*\)/ }

    /// styleURL 认出的那一个地址（去掉两头空白）
    static func address(_ output: (Substring, Substring?, Substring?, Substring?)) -> String {
        String(output.1 ?? output.2 ?? output.3 ?? "").trimmingCharacters(in: .whitespaces)
    }

    /// 垫在标签之间空白前面的记号
    private static let mark = String(Unicode.Scalar(0xFDD0)!)  // 非字符写不进字符串字面量

    private static func unmark(_ node: XMLNode) {
        if node.kind == .text, let text = node.stringValue, text.contains(mark) {
            node.stringValue = text.replacingOccurrences(of: mark, with: "")
        }
        for child in node.children ?? [] { unmark(child) }
    }
}
