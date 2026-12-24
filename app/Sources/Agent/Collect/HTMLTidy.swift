import Foundation
import libxml2

/// 后台自己取来的网页是普通的 HTML（图不闭合、属性不带引号），himind 读正文只认 XHTML（XHTML.root）：先用系统自带的 libxml2 理一遍。
/// 插件那边由浏览器理（平台/GitHub/项目.js 的 xhtml），理完都是标签闭合、属性带引号的一段，后面走同一份读法。
enum HTMLTidy {
    /// 这一段里头一个元素，理成 XHTML；光有字没有标签的包成一段；空的回空的
    static func xhtml(_ html: String) -> String {
        _ = ready
        // XML 1.0 不许有的控制字符：有一个，后面整篇都读不了
        var clean = html
        clean.unicodeScalars.removeAll { ($0.value < 0x20 && ![0x09, 0x0A, 0x0D].contains($0.value)) || $0.value == 0xFFFE || $0.value == 0xFFFF }
        // 这几样是 HTML5 才有的空标签，libxml2 不认得，会把后面的都当成它里面的：替它闭上
        let closed = clean.replacing(/<((?i:source|track|wbr)\b[^>]*?)\s*\/?>/) { "<\($0.output.1)/>" }
        let options = HTML_PARSE_RECOVER.rawValue | HTML_PARSE_NOERROR.rawValue | HTML_PARSE_NOWARNING.rawValue | HTML_PARSE_NONET.rawValue
        let bytes = Data(closed.utf8)
        let page = bytes.withUnsafeBytes { raw in
            raw.baseAddress.flatMap { htmlReadMemory($0.assumingMemoryBound(to: CChar.self), Int32(bytes.count), nil, "utf-8", Int32(options)) }
        }
        guard let page else { return "" }
        defer { xmlFreeDoc(page) }
        // 单独一段也会被包成 html › body
        guard let body = child(of: xmlDocGetRootElement(page), named: "body"), let first = xmlFirstElementChild(body) else { return "" }
        dropOddAttributes(first)
        return written(first)
    }

    /// 几条线程同时用之前要先准备一回，只准备一回
    private static let ready: Void = xmlInitParser()

    private static func child(of node: xmlNodePtr?, named name: String) -> xmlNodePtr? {
        var next = node.flatMap(xmlFirstElementChild)
        while let one = next {
            if one.pointee.name.map({ String(cString: $0) }) == name { return one }
            next = xmlNextElementSibling(one)
        }
        return nil
    }

    /// 脚本（on 开头的）、名字写进 XML 里读不了的属性去掉
    private static func dropOddAttributes(_ element: xmlNodePtr) {
        var attribute = element.pointee.properties
        while let one = attribute {
            attribute = one.pointee.next
            let name = one.pointee.name.map { String(cString: $0) } ?? ""
            if name.lowercased().hasPrefix("on") || name.wholeMatch(of: /[A-Za-z_][A-Za-z0-9_.\-]*/) == nil { xmlRemoveProp(one) }
        }
        var next = xmlFirstElementChild(element)
        while let one = next {
            dropOddAttributes(one)
            next = xmlNextElementSibling(one)
        }
    }

    /// 照 XML 写出来：都闭合，不带开头那句声明
    private static func written(_ element: xmlNodePtr) -> String {
        guard let buffer = xmlBufferCreate() else { return "" }
        defer { xmlBufferFree(buffer) }
        guard let save = xmlSaveToBuffer(buffer, "utf-8", Int32(XML_SAVE_AS_XML.rawValue | XML_SAVE_NO_DECL.rawValue)) else { return "" }
        xmlSaveTree(save, element)
        xmlSaveClose(save)
        return xmlBufferContent(buffer).map { String(cString: $0) } ?? ""
    }
}
