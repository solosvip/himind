import Foundation

/// 另外给一个 GitHub 项目换上的封面（GitHub这条线第 06 张：从 HiGitHub 搬来的；以后重做的、自己选的也放这里）：图在收藏文件夹隐藏的 .封面/ 里，
/// 用哪张写在 .封面/现用，跟着文件夹走，重新抓取、翻译时都不丢（Annotations）。比项目自己传的、说明书里的都先用（GitHubContents）。
/// 在资料库里记成一件要下载的图，地址是 scheme 开头的：下载队伍拿到这种地址不上网，照 .封面/ 里那张存（MediaFetcher），缩略图、备份都和别的图一样。
enum ProjectCover {
    static let scheme = "himind-cover:"
    static let folder = ".封面"
    private static let chosen = "现用"

    /// 现在用着哪张，写成地址；没有另外换过的、图不在了的是 nil
    static func address(in folder: URL) -> String? {
        let home = folder.appending(path: Self.folder, directoryHint: .isDirectory)
        guard let name = try? String(contentsOf: home.appending(path: chosen), encoding: .utf8), !name.isEmpty,
              FileManager.default.fileExists(atPath: home.appending(path: name).path) else { return nil }
        return scheme + name
    }

    static func isOwn(_ address: String) -> Bool { address.hasPrefix(scheme) }

    /// 地址指的那张图在哪；不是这种地址、写着别处的（带斜杠）是 nil
    static func file(_ address: String, in folder: URL) -> URL? {
        let name = String(address.dropFirst(scheme.count))
        guard isOwn(address), !name.isEmpty, !name.contains("/"), name != ".." else { return nil }
        return folder.appending(path: Self.folder, directoryHint: .isDirectory).appending(path: name)
    }

    /// 放进一张，从现在起用它
    static func put(_ picture: Data, named name: String, in folder: URL) throws {
        let home = folder.appending(path: Self.folder, directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: home, withIntermediateDirectories: true)
        try picture.write(to: home.appending(path: name), options: .atomic)
        try Data(name.utf8).write(to: home.appending(path: chosen), options: .atomic)
    }
}
