import Foundation
import Shared

// 给一个 GitHub 项目换封面（GitHub这条线第 09 张）：能换的有哪几张、换上哪张、自己选的放进来。图怎么放见 ProjectCover。
// 换上时图已经在手里（CoverDesk 先备好）：重写 内容.md、改记录、存上新的那张在这一步里一起做完，墙上不会先空一下、画成星图。
extension Library {
    /// 换成这一张要用的图
    enum CoverPicture: Sendable, Equatable {
        case stored(URL)
        /// 只剩原来的网址
        case remote(String)
        /// 项目自己没有封面，画星图
        case chart
    }

    struct CoverPlace {
        let home: URL
        let raw: JSONValue
        let saved: Date
        /// 项目自己的封面：作者传的，没有就是说明书里第一张像样的，再没有是仓库里找来的
        let natural: String?
    }

    func coverPlace(_ item: Int64) throws -> CoverPlace {
        guard let found = try database.detailItem(item), found.source == Source.github.id, !found.needsCompletion else {
            throw Rejection(status: 404, message: "找不到这个项目，可能已被删除")
        }
        let home = root.appending(path: found.folder, directoryHint: .isDirectory)
        guard let raw = try existingRawData(in: home), let page = GitHubAdapter.page(in: raw) else {
            throw Rejection(status: 404, message: "这个项目的文件不完整，无法更换封面")
        }
        return CoverPlace(home: home, raw: raw, saved: found.savedAt, natural: page.cover ?? ProjectCover.look(in: home)?.found)
    }

    /// 能换的几张，原来的排第一。natural：项目自己的封面网址，没有是 nil
    func covers(of item: Int64, in home: URL, natural: String?) -> [ProjectCoverAPI.Choice] {
        let worn = ProjectCover.address(in: home)
        let src = { (name: String) in ListImage.cover(item: item, name: name)?.string }
        let original = ProjectCoverAPI.Choice(name: ProjectCover.original, kind: .original, current: worn == nil,
                                              src: worn == nil ? nil : ProjectCover.hasOriginal(natural, in: home) ? src(ProjectCover.original) : natural)
        return [original] + ProjectCover.kept(in: home).map { one in
            .init(name: one.name, kind: one.kind, at: one.at, current: worn == ProjectCover.scheme + one.name, src: src(one.name))
        }
    }

    func covers(of item: Int64) throws -> ProjectCoverAPI.Choices {
        let place = try coverPlace(item)
        return .init(covers: covers(of: item, in: place.home, natural: place.natural))
    }

    func coverPicture(_ name: String, item: Int64) throws -> CoverPicture {
        let place = try coverPlace(item)
        guard name == ProjectCover.original else {
            guard ProjectCover.kept(in: place.home).contains(where: { $0.name == name }),
                  let file = ProjectCover.file(ProjectCover.scheme + name, in: place.home) else {
                throw Rejection(status: 404, message: "找不到这张封面，可能已被删除")
            }
            return .stored(file)
        }
        guard let natural = place.natural else { return .chart }
        if ProjectCover.hasOriginal(natural, in: place.home), let file = ProjectCover.file(ProjectCover.scheme + name, in: place.home) { return .stored(file) }
        return try storedImage(item: item, url: natural).map { .stored($0) } ?? .remote(natural)
    }

    /// 自己选的、重做的（drawn）放进来，先不换上；回它的名字
    func addCover(_ picture: Data, item: Int64, drawn: Bool = false) throws -> String {
        try ProjectCover.add(picture, drawn: drawn, at: now(), in: try coverPlace(item).home)
    }

    /// 换上。picture：转好的那张和它的缩略图；画星图的是 nil
    func wearCover(_ name: String, item: Int64, picture: ImageCoder.Encoded?, quality: Int) throws {
        let place = try coverPlace(item), own = name != ProjectCover.original
        try keepOriginalCover(item: item, in: place.home, natural: place.natural)
        try ProjectCover.wear(own ? name : nil, in: place.home)
        try putOn(own ? ProjectCover.scheme + name : place.natural, item: item, in: place, picture: picture, quality: quality)
    }

    /// address 从现在起是它的封面：重写、排上、存好一步做完；画星图的 picture 是 nil
    func putOn(_ address: String?, item: Int64, in place: CoverPlace, picture: ImageCoder.Encoded?, quality: Int) throws {
        // 图在手里：不管下不下、原来记成什么，都先排上，下一句就存好
        let ready = picture == nil ? nil : address
        try rebuild(item: item, source: .github, raw: place.raw, saved: place.saved, in: place.home,
                    rule: .init(download: try downloadsMedia(.github), copies: ready.map { [$0] } ?? []))
        guard let picture, let ready else { return }
        let job = DownloadRecords.Job(target: .file(item: item, url: ready), url: ready, kind: .image, listed: true)
        guard try store(job, file: picture.file, thumbnail: picture.thumbnail, quality: quality).isEmpty, let thumbnail = picture.thumbnail else { return }
        // 说明书里的图也下的，那张一直在 图片/ 里：只差列表要的缩略图
        try storeThumbnail(thumbnail, for: .init(item: item, name: "", url: ready, kind: .image))
    }

    /// 要换走项目原来的那张了：下好了的留一份
    func keepOriginalCover(item: Int64, in home: URL, natural: String?) throws {
        guard ProjectCover.address(in: home) == nil, let natural, !ProjectCover.hasOriginal(natural, in: home),
              let stored = try storedImage(item: item, url: natural) else { return }
        try ProjectCover.keepOriginal(try Data(contentsOf: stored), address: natural, in: home)
    }

    /// 窗口要一张封面的小图：只认 .封面/ 里有的那几张
    func openCover(item: Int64, name: String) throws -> FileHandle? {
        guard let folder = try database.folder(of: item) else { return nil }
        let base = root.resolvingSymlinksInPath().standardizedFileURL.appending(path: folder, directoryHint: .isDirectory)
        guard name == ProjectCover.original || ProjectCover.kept(in: base).contains(where: { $0.name == name }),
              let file = ProjectCover.file(ProjectCover.scheme + name, in: base)?.resolvingSymlinksInPath().standardizedFileURL,
              file.path.hasPrefix(base.path + "/") else { return nil }
        return try? FileHandle(forReadingFrom: file)
    }
}
