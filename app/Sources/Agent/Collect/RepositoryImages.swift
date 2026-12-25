/// 仓库的文件名单里哪几张能当封面、先后怎么排（GitHub这条线第 18 张，规矩照 HiGitHub 的 repository-images.ts）。
/// 只在常放截图的文件夹里找，仓库最外层只认名字带截图、预览、演示意思的；图标、标志、徽章、二维码、赞助商，
/// 源码、测试、依赖里的图都不算，太小的多是图标，太大的下起来慢，也不算。
enum RepositoryImages {
    struct File: Equatable {
        let path: String
        /// 字节
        let size: Int
    }

    static let sizes = 10 * 1024...10 * 1024 * 1024

    /// 名字带截图意思的在前，再照文件夹、离最外层多近、名字先后
    static func ranked(_ files: [File]) -> [String] {
        files.compactMap(rank).sorted { ($0.plain, $0.folder, $0.depth, $0.path) < ($1.plain, $1.folder, $1.depth, $1.path) }.map(\.path)
    }

    private struct Rank {
        /// 0 是名字或文件夹带截图意思的
        let plain: Int
        let folder: Int
        let depth: Int
        let path: String
    }

    private static func rank(_ file: File) -> Rank? {
        let lower = file.path.lowercased()
        guard sizes.contains(file.size), lower.contains(/\.(png|jpe?g|gif|webp|avif)$/), !isMark(lower) else { return nil }
        var folders = lower.split(separator: "/").map(String.init)
        let name = folders.removeLast()
        guard !folders.contains(where: isCode) else { return nil }
        let folder = folders.compactMap(shelf).min()
        let shows = folder == 0 || name.contains(/screen[-_ ]?shots?|screencaps?|preview|demo|showcase|截图|预览|演示/)
        // 最外层的只认名字
        guard let folder = folder ?? (folders.isEmpty && shows ? 3 : nil) else { return nil }
        return Rank(plain: shows ? 0 : 1, folder: folder, depth: folders.count, path: file.path)
    }

    /// 图标、标志、徽章、头像、二维码、赞助商、打赏
    private static func isMark(_ path: String) -> Bool {
        path.contains(/logo|icon|badge|avatar|emoji|android-chrome|apple-touch|mstile|launcher|qrcode|erweima|star-history/)
            || path.contains(/(^|[\/_. -])(sponsors?|partners?|backers?|donate|donation|contributors?|qr|wechat|weixin|wx|alipay|reward|pwa)([\/_. -]|$)/)
    }

    /// 代码要用的素材、测试样本、依赖带进来的
    private static func isCode(_ folder: String) -> Bool {
        [/node_modules|vendor|third[-_]?party|tests?|__tests__|fixtures?|testdata|test[-_]data|__snapshots__|snapshots|\.git|locales?|i18n/,
         /emojis?|sprites?|fonts?|src|js|css|res|mipmap.*|drawable.*|faces?/].contains { folder.wholeMatch(of: $0) != nil }
    }

    /// 放截图的文件夹排第几；别的是 nil
    private static func shelf(_ folder: String) -> Int? {
        [/screen[-_ ]?shots?|screencaps?|previews?|demos?|showcase|gallery|截图|预览|演示/,
         /docs?|documentation|readme|\.github|wiki|website|site/,
         /assets?|images?|imgs?|media|pics?|pictures|static|resources?|public|screens|examples?/].firstIndex { folder.wholeMatch(of: $0) != nil }
    }
}
