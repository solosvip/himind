import Foundation

// 排版样式（公众号这条线第 10 张工单，规格「排版样式」）：资料库「排版样式」文件夹里一种样式一份 md，文件名就是样式名，
// 用户在自己常用的编辑器里写；重新排版时 AI 照它排（第 11 张）。不只给公众号用，Reddit、网页文章接上重新排版也用这一份。
// 每回都现读文件夹和文件，在编辑器里改了、在访达里加了删了，下回就是新的。默认用哪种记在资料库的设置里；
// 默认的那份不在了（在 himind 里删了，或者在访达里删了、改了名）就当没设。
// 网页经外框转过来（docs/adr/0007），后台只收不带 Origin 的。样例在 app/Tests/Samples/WindowMessages.json。
public enum TypesetStyleAPI {
    /// GET 所有样式，回 Styles；POST 新建一种：正文 {"name"}，从起步模板写一份、用默认的编辑器打开，回 Styles
    public static let styles = "/v1/typeset/styles"
    /// POST 导入：正文 {"path"}（外框的选文件面板选的 md），拷一份进来（原文件不动），名字照文件名、重名的后面加「 2」，
    /// 回 Styles（imported 是导进来以后叫什么）
    public static let importing = "/v1/typeset/styles/import"
    /// POST 用默认的编辑器打开：正文 {"name"}，回 Styles
    public static let open = "/v1/typeset/styles/open"
    /// POST 改名：正文 {"name", "to"}；默认的那种改了名照样是默认，回 Styles
    public static let rename = "/v1/typeset/styles/rename"
    /// POST 删掉（放进系统的废纸篓，想要回来去废纸篓里拖回来）：正文 {"name"}；删的是默认的就当没设，回 Styles
    public static let remove = "/v1/typeset/styles/delete"
    /// POST 设默认：正文 {"name"}，写 null 是不设，回 Styles
    public static let makeDefault = "/v1/typeset/styles/default"

    public static let paths: Set<String> = [styles, importing, open, rename, remove, makeDefault]
    /// 名字最多几个字
    public static let maxName = 40
    /// 说明最多几个字（列表里一行放不下的由网页截）
    public static let maxSummary = 80
    /// 导入的文件最大多少字节：一份排版规则写不到这么长，拦住选错的大文件
    public static let maxBytes = 1_000_000

    public struct Style: Codable, Sendable, Equatable {
        /// 文件名去掉 .md
        public var name: String
        /// 文件开头那句说明（StyleSummary）；一句也没写是空的
        public var summary: String
        public init(name: String, summary: String) {
            self.name = name
            self.summary = summary
        }
    }

    public struct Styles: Codable, Sendable, Equatable {
        /// 按名字排，和访达一样（「样式 2」排在「样式 10」前面）
        public var styles: [Style]
        /// 默认的那种；没设、设的那份不在了不写
        public var defaultStyle: String?
        /// 刚导入的那份叫什么（只有导入回它）
        public var imported: String?
        public init(styles: [Style], defaultStyle: String?, imported: String? = nil) {
            self.styles = styles
            self.defaultStyle = defaultStyle
            self.imported = imported
        }
    }
}
