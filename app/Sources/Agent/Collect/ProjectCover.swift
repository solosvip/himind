import Foundation
import Shared

/// 另外给一个 GitHub 项目换上的封面（GitHub这条线第 06 张：从 HiGitHub 搬来的；第 09 张：自己选的、重做的）：图在收藏文件夹隐藏的 .封面/ 里，
/// 用哪张写在 .封面/现用，跟着文件夹走，重新抓取、翻译时都不丢（Annotations）。比项目自己传的、说明书里的都先用（GitHubContents）。
/// 在资料库里记成一件要下载的图，地址是 scheme 开头的：下载队伍拿到这种地址不上网，照 .封面/ 里那张存（MediaFetcher），缩略图、备份都和别的图一样。
/// 项目自己没有封面、去仓库里找来的那张（第 18 张，ShotFinder）只记网址和哪天找的，写在 .封面/仓库里的，算项目原来的封面。
/// 换过的都留着，能来回换。头一回换走以前，把项目原来的那张也留一份（original）：换走以后 图片/ 里那张就删了，换回来时不用再下，原网址没了也不怕。
enum ProjectCover {
    static let scheme = "himind-cover:"
    /// files 表里记着的这种图（SQL 条件）。它不是下载来的，网上没有：删掉已下载的、不再下载时都不动它，不然墙上只剩星图
    static let isOwnRow = "url LIKE '\(scheme)%'"
    static let folder = ".封面"
    /// 项目原来的那张；换成它就是不另外用一张
    static let original = "original"
    /// 从 HiGitHub 搬来的那张：同一个项目再导一次还是这个名字，不重复存
    static let moved = "HiGitHub"
    /// 自己放进来的最宽留多少点：详情里 720 宽，照两倍
    static let widest = 1440
    private static let chosen = "现用"
    private static let originalAddress = "原来的网址"
    private static let looked = "仓库里的"
    private static let ownPrefix = "own-"
    private static let drawnPrefix = "drawn-"

    /// 现在用着哪张，写成地址；没有另外换过的、图不在了的是 nil
    static func address(in folder: URL) -> String? {
        guard let name = text(chosen, in: folder), file(scheme + name, in: folder).map({ FileManager.default.fileExists(atPath: $0.path) }) == true
        else { return nil }
        return scheme + name
    }

    static func isOwn(_ address: String) -> Bool { address.hasPrefix(scheme) }

    /// 地址指的那张图在哪；不是这种地址、写着别处的（带斜杠）是 nil
    static func file(_ address: String, in folder: URL) -> URL? {
        let name = String(address.dropFirst(scheme.count))
        guard isOwn(address), !name.isEmpty, !name.contains("/"), name != "..", name != "." else { return nil }
        return home(folder).appending(path: name)
    }

    /// 放进一张，从现在起用它
    static func put(_ picture: Data, named name: String, in folder: URL) throws {
        try keep(picture, named: name, in: folder)
        try wear(name, in: folder)
    }

    /// 从现在起用哪张；nil 是用项目原来的
    static func wear(_ name: String?, in folder: URL) throws {
        let note = home(folder).appending(path: chosen)
        if let name { return try Data(name.utf8).write(to: note, options: .atomic) }
        if FileManager.default.fileExists(atPath: note.path) { try FileManager.default.removeItem(at: note) }
    }

    /// 自己选的、重做的（drawn）放进来，先不换上；回它的名字
    static func add(_ picture: Data, drawn: Bool = false, at time: Date, in folder: URL) throws -> String {
        let prefix = drawn ? drawnPrefix : ownPrefix
        var second = Int(time.timeIntervalSince1970)
        while FileManager.default.fileExists(atPath: home(folder).appending(path: prefix + "\(second)").path) { second += 1 }
        let name = prefix + "\(second)"
        try keep(picture, named: name, in: folder)
        return name
    }

    /// 留一份项目原来的，记着它是哪个网址的：项目换了封面，留的那份就不算了
    static func keepOriginal(_ picture: Data, address: String, in folder: URL) throws {
        try keep(picture, named: original, in: folder)
        try Data(address.utf8).write(to: home(folder).appending(path: originalAddress), options: .atomic)
    }

    /// 留着的那份是不是这个网址的
    static func hasOriginal(_ address: String?, in folder: URL) -> Bool {
        guard let address, text(originalAddress, in: folder) == address else { return false }
        return FileManager.default.fileExists(atPath: home(folder).appending(path: original).path)
    }

    /// 去仓库里找过一回：哪天找的、找到的在哪个网址；没找到能用的是 nil
    struct Look: Equatable {
        var at: Date
        var found: String?
    }

    static func look(in folder: URL) -> Look? {
        let lines = (text(looked, in: folder) ?? "").split(separator: "\n").map(String.init)
        guard let at = lines.first.flatMap(CoreDatabase.date(from:)) else { return nil }
        return Look(at: at, found: lines.count > 1 ? lines[1] : nil)
    }

    static func note(_ look: Look, in folder: URL) throws {
        let lines = [CoreDatabase.timestamp(look.at), look.found].compactMap { $0 }
        try keep(Data(lines.joined(separator: "\n").utf8), named: looked, in: folder)
    }

    struct Kept: Equatable {
        var name: String
        var kind: ProjectCoverAPI.Choice.Kind
        var at: Date?
    }

    /// 除了原来的，还有哪几张：搬来的在前，自己选的、重做的照先后
    static func kept(in folder: URL) -> [Kept] {
        let names = (try? FileManager.default.contentsOfDirectory(atPath: home(folder).path)) ?? []
        let dated = { (prefix: String, kind: ProjectCoverAPI.Choice.Kind) -> [Kept] in
            names.compactMap { name -> Kept? in
                guard name.hasPrefix(prefix), let second = Int(name.dropFirst(prefix.count)) else { return nil }
                return Kept(name: name, kind: kind, at: Date(timeIntervalSince1970: TimeInterval(second)))
            }
        }
        let own = dated(ownPrefix, .own) + dated(drawnPrefix, .drawn)
        return (names.contains(moved) ? [Kept(name: moved, kind: .moved)] : [])
            + own.sorted { ($0.at ?? .distantPast, $0.name) < ($1.at ?? .distantPast, $1.name) }
    }

    private static func home(_ folder: URL) -> URL { folder.appending(path: Self.folder, directoryHint: .isDirectory) }

    private static func text(_ name: String, in folder: URL) -> String? {
        (try? String(contentsOf: home(folder).appending(path: name), encoding: .utf8)).flatMap { $0.isEmpty ? nil : $0 }
    }

    private static func keep(_ picture: Data, named name: String, in folder: URL) throws {
        try FileManager.default.createDirectory(at: home(folder), withIntermediateDirectories: true)
        try picture.write(to: home(folder).appending(path: name), options: .atomic)
    }
}
