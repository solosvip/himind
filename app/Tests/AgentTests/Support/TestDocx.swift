import Foundation

/// 检查里现造压缩包（docx 就是一个 zip）和 docx：能照实造，也能撒谎（声明的大小、加密记号）
enum TestZip {
    struct Item {
        var name: String
        var data: Data
        var deflate = true
        /// 撒谎用：压缩包里写的解开后多大
        var declaredSize: Int? = nil
        var flags: UInt16 = 0
    }

    static func make(_ items: [Item]) -> Data {
        var out = Data(), central = Data()
        for item in items {
            let name = Data(item.name.utf8)
            let body = item.deflate && !item.data.isEmpty ? (try! (item.data as NSData).compressed(using: .zlib) as Data) : item.data
            let method: UInt16 = item.deflate && !item.data.isEmpty ? 8 : 0
            let size = UInt32(item.declaredSize ?? item.data.count)
            let offset = UInt32(out.count)
            out.le(0x04034b50 as UInt32); out.le(20 as UInt16); out.le(item.flags); out.le(method)
            out.le(0 as UInt32); out.le(0 as UInt32); out.le(UInt32(body.count)); out.le(size)
            out.le(UInt16(name.count)); out.le(0 as UInt16); out.append(name); out.append(body)
            central.le(0x02014b50 as UInt32); central.le(20 as UInt16); central.le(20 as UInt16); central.le(item.flags); central.le(method)
            central.le(0 as UInt32); central.le(0 as UInt32); central.le(UInt32(body.count)); central.le(size)
            central.le(UInt16(name.count)); central.le(0 as UInt16); central.le(0 as UInt16); central.le(0 as UInt16)
            central.le(0 as UInt16); central.le(0 as UInt32); central.le(offset); central.append(name)
        }
        let start = UInt32(out.count)
        out.append(central)
        out.le(0x06054b50 as UInt32); out.le(0 as UInt16); out.le(0 as UInt16)
        out.le(UInt16(items.count)); out.le(UInt16(items.count)); out.le(UInt32(central.count)); out.le(start); out.le(0 as UInt16)
        return out
    }
}

private extension Data {
    mutating func le<T: FixedWidthInteger>(_ value: T) { Swift.withUnsafeBytes(of: value.littleEndian) { append(contentsOf: $0) } }
}

enum TestDocx {
    static let namespaces = "xmlns:w=\"http://schemas.openxmlformats.org/wordprocessingml/2006/main\" "
        + "xmlns:r=\"http://schemas.openxmlformats.org/officeDocument/2006/relationships\" "
        + "xmlns:a=\"http://schemas.openxmlformats.org/drawingml/2006/main\" "
        + "xmlns:wp=\"http://schemas.openxmlformats.org/drawingml/2006/wordprocessingDrawing\" "
        + "xmlns:wps=\"http://schemas.microsoft.com/office/word/2010/wordprocessingShape\" "
        + "xmlns:mc=\"http://schemas.openxmlformats.org/markup-compatibility/2006\" xmlns:v=\"urn:schemas-microsoft-com:vml\""
    private static let office = "http://schemas.openxmlformats.org/officeDocument/2006/relationships"

    /// 一段：样式名、编号、级别、里面已经写好的几段 run
    static func p(_ text: String, style: String? = nil, num: Int? = nil, level: Int = 0, extra: String = "") -> String {
        var properties = ""
        if let style { properties += "<w:pStyle w:val=\"\(style)\"/>" }
        if let num { properties += "<w:numPr><w:ilvl w:val=\"\(level)\"/><w:numId w:val=\"\(num)\"/></w:numPr>" }
        return "<w:p><w:pPr>\(properties)\(extra)</w:pPr>\(text.isEmpty ? "" : run(text))</w:p>"
    }

    /// 一段里放几段现成的 run
    static func paragraph(_ inner: String, style: String? = nil) -> String {
        "<w:p><w:pPr>\(style.map { "<w:pStyle w:val=\"\($0)\"/>" } ?? "")</w:pPr>\(inner)</w:p>"
    }

    static func run(_ text: String, _ properties: String = "") -> String {
        "<w:r><w:rPr>\(properties)</w:rPr><w:t xml:space=\"preserve\">\(escape(text))</w:t></w:r>"
    }

    static func cell(_ text: String, _ properties: String = "") -> String { "<w:tc><w:tcPr>\(properties)</w:tcPr>\(p(text))</w:tc>" }
    static func row(_ cells: String...) -> String { "<w:tr>\(cells.joined())</w:tr>" }
    static func table(_ rows: String...) -> String { "<w:tbl><w:tblPr/>\(rows.joined())</w:tbl>" }

    static func style(_ id: String, _ name: String, _ inner: String = "") -> String {
        "<w:style w:type=\"paragraph\" w:styleId=\"\(id)\"><w:name w:val=\"\(name)\"/>\(inner)</w:style>"
    }

    static func level(_ index: Int, _ format: String, _ text: String, start: Int = 1, extra: String = "") -> String {
        "<w:lvl w:ilvl=\"\(index)\"><w:start w:val=\"\(start)\"/><w:numFmt w:val=\"\(format)\"/><w:lvlText w:val=\"\(text)\"/>\(extra)</w:lvl>"
    }

    /// abstracts：几套编号；nums：[numId: (abstractId, 覆盖写法)]
    static func numbering(_ abstracts: [String], _ nums: [(Int, Int, String)]) -> String {
        abstracts.enumerated().map { "<w:abstractNum w:abstractNumId=\"\($0.offset)\">\($0.element)</w:abstractNum>" }.joined()
            + nums.map { "<w:num w:numId=\"\($0.0)\"><w:abstractNumId w:val=\"\($0.1)\"/>\($0.2)</w:num>" }.joined()
    }

    private static func escape(_ text: String) -> String {
        text.replacingOccurrences(of: "&", with: "&amp;").replacingOccurrences(of: "<", with: "&lt;")
    }

    /// 一份 docx 里的几份东西；links：rId → 网址
    static func items(body: String, styles: String? = nil, numbering: String? = nil, footnotes: String? = nil,
                      links: [String: String] = [:]) -> [TestZip.Item] {
        func part(_ name: String, _ text: String) -> TestZip.Item {
            TestZip.Item(name: name, data: Data(("<?xml version=\"1.0\" encoding=\"UTF-8\" standalone=\"yes\"?>" + text).utf8))
        }
        func relation(_ id: String, _ type: String, _ target: String, external: Bool = false) -> String {
            "<Relationship Id=\"\(id)\" Type=\"\(office)/\(type)\" Target=\"\(target)\"\(external ? " TargetMode=\"External\"" : "")/>"
        }
        func relations(_ inner: String) -> String {
            "<Relationships xmlns=\"http://schemas.openxmlformats.org/package/2006/relationships\">\(inner)</Relationships>"
        }
        var items = [
            part("_rels/.rels", relations(relation("rId1", "officeDocument", "word/document.xml"))),
            part("word/document.xml", "<w:document \(namespaces)><w:body>\(body)</w:body></w:document>"),
        ]
        var related = links.map { relation($0.key, "hyperlink", $0.value, external: true) }.joined()
        if let styles {
            items.append(part("word/styles.xml", "<w:styles \(namespaces)>\(styles)</w:styles>"))
            related += relation("rIdStyles", "styles", "styles.xml")
        }
        if let numbering {
            items.append(part("word/numbering.xml", "<w:numbering \(namespaces)>\(numbering)</w:numbering>"))
            related += relation("rIdNumbering", "numbering", "numbering.xml")
        }
        if let footnotes {
            items.append(part("word/footnotes.xml", "<w:footnotes \(namespaces)>\(footnotes)</w:footnotes>"))
            related += relation("rIdFootnotes", "footnotes", "footnotes.xml")
        }
        items.append(part("word/_rels/document.xml.rels", relations(related)))
        return items
    }

    static func write(_ data: Data) throws -> URL {
        let file = TestTemp.root.appending(path: "himind-word-\(UUID().uuidString).docx")
        try data.write(to: file)
        return file
    }
}
