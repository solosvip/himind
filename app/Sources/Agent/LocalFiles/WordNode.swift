import Foundation

/// Word 的 XML 读成一棵小树，名字和属性都按不带前缀（w:、r:）的认：不同软件写的前缀未必一样。
/// 不用 XMLDocument：它连 xml:space="preserve" 的纯空格也丢，单独成一截的空格一丢，英文单词就粘在一起了。
/// 文件是外来的：带 DTD 的（引用外部东西、套娃实体）不读，层数深得不像话的不读
final class WordNode {
    let tag: String
    private let attributes: [String: String]
    private(set) var children: [WordNode] = []
    private(set) var text = ""

    private init(tag: String, attributes: [String: String]) {
        self.tag = tag
        self.attributes = attributes
    }

    func attr(_ name: String) -> String? { attributes[name] }
    func first(_ tag: String) -> WordNode? { children.first { $0.tag == tag } }
    /// 子元素 tag 上写的值
    func val(_ tag: String) -> String? { first(tag)?.attr("val") }
    /// 开关：没写是 nil；写了、没说关的是开
    func toggle(_ tag: String) -> Bool? {
        first(tag).map { !["0", "false", "off", "none"].contains($0.attr("val") ?? "") }
    }

    /// 最外面那个元素；读不了的抛 ZipArchive.Failure.broken
    static func parse(_ data: Data) throws -> WordNode {
        let marks: [String.Encoding] = [.utf8, .utf16LittleEndian, .utf16BigEndian]
        guard marks.allSatisfy({ data.range(of: "<!DOCTYPE".data(using: $0)!) == nil }) else { throw ZipArchive.Failure.broken }
        let builder = Builder()
        let parser = XMLParser(data: data)
        parser.delegate = builder
        guard parser.parse(), let root = builder.root else { throw ZipArchive.Failure.broken }
        #if os(Linux)
        guard parser.parserError == nil else { throw ZipArchive.Failure.broken }  // 标签没关上文件就没了，Linux 也说读成了
        #endif
        return root
    }

    private final class Builder: NSObject, XMLParserDelegate {
        /// Word 套表格、套文字框也就几十层
        private static let deepest = 128
        var root: WordNode?
        private var open: [WordNode] = []

        private static func local(_ name: String) -> String { String(name.split(separator: ":").last ?? "") }

        func parser(_ parser: XMLParser, didStartElement name: String, namespaceURI: String?, qualifiedName: String?,
                    attributes: [String: String]) {
            guard open.count < Self.deepest else { return parser.abortParsing() }
            let node = WordNode(tag: Self.local(name),
                                attributes: Dictionary(attributes.map { (Self.local($0.key), $0.value) }, uniquingKeysWith: { first, _ in first }))
            if let parent = open.last { parent.children.append(node) } else { root = node }
            open.append(node)
        }

        func parser(_ parser: XMLParser, foundCharacters string: String) { open.last?.text += string }

        func parser(_ parser: XMLParser, didEndElement name: String, namespaceURI: String?, qualifiedName: String?) { _ = open.popLast() }
    }
}
