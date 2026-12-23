import Foundation
import Shared

/// 存下的一份源代码（网页这条线第 09 张）：收藏文件夹里的 源代码/，目录.json 写着每个文件原来在哪、什么类型，文件按先后叫 0、1、2……
/// 文件原样存着，拿去放的时候才换网址（LiveText）：里面不写收藏编号，资料库搬家、并到别的 Mac 上照样能放。
struct LiveShelf: Sendable {
    struct Entry: Codable, Sendable {
        let place: String
        let type: String
    }

    struct Catalog: Codable, Sendable {
        /// 网页自己在哪
        let at: String
        /// 保存时看得见几个字
        let words: Int
        let files: [Entry]
    }

    static let folder = "源代码"
    /// 还没试放过的先放这里，放得好才改名成上面那个
    static let trialFolder = ".源代码待试放"
    static let catalogFile = "目录.json"

    let folder: URL
    let catalog: Catalog
    private let places: [String: Int]
    /// 不看问号后面的：有的网页每回打开都换一个（?t=时间），对不上全的就照这个找
    private let bare: [String: Int]
    private let sites: Set<String>

    init?(folder: URL) {
        guard let data = try? Data(contentsOf: folder.appending(path: Self.catalogFile)),
              let catalog = try? JSONDecoder().decode(Catalog.self, from: data) else { return nil }
        self.folder = folder
        self.catalog = catalog
        let numbered = catalog.files.enumerated().map { ($1.place, $0) }
        places = Dictionary(numbered) { first, _ in first }
        bare = Dictionary(numbered.map { (Self.path($0.0), $0.1) }) { first, _ in first }
        sites = Set(catalog.files.map { String($0.place.prefix { $0 != "/" }) })
    }

    static func write(_ pack: LivePack, to folder: URL) throws {
        let files = FileManager.default
        try? files.removeItem(at: folder)
        try files.createDirectory(at: folder, withIntermediateDirectories: true)
        var entries: [Entry] = []
        for (file, body) in zip(pack.head.files, pack.bodies) {
            guard let place = LiveAddress.place(of: file.url) else { continue }
            try body.write(to: folder.appending(path: "\(entries.count)"))
            entries.append(Entry(place: place, type: file.type))
        }
        let catalog = Catalog(at: LiveAddress.place(of: pack.head.at) ?? "", words: pack.head.words, files: entries)
        // 目录最后写：有目录的才算完整的一份
        try JSONEncoder().encode(catalog).write(to: folder.appending(path: catalogFile), options: .atomic)
    }

    /// 拿一样东西去放：网页、脚本、样式里的网址换成本地的。没存的是 nil
    func open(_ place: String, item: Int64) throws -> (type: String, body: Data)? {
        guard let number = places[place] ?? bare[Self.path(place)] else { return nil }
        let type = catalog.files[number].type, body = try Data(contentsOf: folder.appending(path: "\(number)"))
        // 不是 UTF-8 的（老网站）原样给，换了会成乱码
        guard LiveText.rewrites(type), let text = String(data: body, encoding: .utf8) else { return (type, body) }
        let local = LiveText(item: item, sites: sites).local(text, html: type.lowercased().contains("html"))
        return (type.lowercased().contains("charset") ? type : type + "; charset=utf-8", Data(local.utf8))
    }

    private static func path(_ place: String) -> String { String(place.prefix { $0 != "?" }) }
}
