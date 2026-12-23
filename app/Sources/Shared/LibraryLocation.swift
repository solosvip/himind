import Foundation

// 资料库放在哪（第 1 段第 36 张，推特这条线第 22 张定的样子）：第一次打开 himind 时第一屏问，默认「文稿」里的 himind资料库，
// 选到网盘同步的文件夹时劝阻（数据库被同步时容易坏，「优化存储」还会把图片挪到云上、本机只留占位）。
// 选好记进家目录下的一个文本文件（record），一行路径；在家目录里的写成 ~/ 开头，换了用户名、用迁移助理搬到新 Mac 也找得到。
// 外框记下以后才登记后台开机启动；后台不写 --library 时照它找资料库。这一版以前装的没有记录：后台照默认的「文稿」里那个开，开好了补记一笔。
public enum LibraryLocation {
    /// 资料库文件夹默认叫什么
    public static let folderName = "himind资料库"
    /// 记位置的文件（从家目录算起）；用户也能自己打开看、改
    public static let record = "Library/Application Support/himind/资料库位置.txt"
    /// 资料库里一定有的文件（从资料库算起）：选的文件夹里有它，就是选了一个现成的资料库（重装、换了位置以后再选回来）
    public static let marker = "数据库/核心库.sqlite"

    /// 默认放哪：「文稿」里
    public static func suggested(home: URL) -> URL {
        home.appending(path: "Documents/\(folderName)", directoryHint: .isDirectory)
    }

    /// 记着的位置；没记过、读不懂（不是 / 或 ~/ 开头）是 nil
    public static func saved(home: URL) -> URL? {
        guard let data = try? Data(contentsOf: home.appending(path: record)), let text = String(data: data, encoding: .utf8) else { return nil }
        let line = text.split(whereSeparator: \.isNewline).first.map(String.init)?.trimmingCharacters(in: .whitespaces) ?? ""
        if line.hasPrefix("~/"), line.count > 2 { return home.appending(path: String(line.dropFirst(2)), directoryHint: .isDirectory) }
        guard line.hasPrefix("/"), line.count > 1 else { return nil }
        return URL(filePath: line, directoryHint: .isDirectory)
    }

    /// 记下位置（换掉原来记的）
    public static func save(_ library: URL, home: URL) throws {
        let file = home.appending(path: record)
        try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data((written(library, home: home) + "\n").utf8).write(to: file, options: .atomic)
    }

    /// 用户在面板里选了一个文件夹：它本身就是资料库（叫 himind资料库，或者里面有核心库）就用它，不然在它里面放一个 himind资料库
    public static func library(choosing folder: URL) -> URL {
        let standard = folder.standardizedFileURL
        if standard.lastPathComponent == folderName || FileManager.default.fileExists(atPath: standard.appending(path: marker).path) {
            return URL(filePath: path(standard), directoryHint: .isDirectory)
        }
        return standard.appending(path: folderName, directoryHint: .isDirectory)
    }

    /// 在不在网盘同步的文件夹里：在就回网盘叫什么（劝阻时说），不在回 nil。
    /// synced：这个文件夹是不是 iCloud 同步着的（「桌面与文稿」打开了 iCloud 同步时，「文稿」就是），检查里换掉。
    /// 只问放资料库的那个文件夹（还没建的问外面最近的、已经在的那个），不碰资料库本身：
    /// 默认的在「文稿」里，碰了系统会在用户还没选时就弹「访问文稿」的权限窗
    public static func cloud(_ library: URL, home: URL, synced: (URL) -> Bool = isUbiquitous) -> String? {
        let parts = below(home, library) ?? []
        if parts.starts(with: ["Library", "Mobile Documents"]) { return "iCloud 云盘" }
        if parts.starts(with: ["Library", "CloudStorage"]) {
            // 系统的「文件提供程序」放网盘的地方：文件夹叫「Dropbox」「OneDrive-个人」「GoogleDrive-邮箱」……
            let provider = parts.count > 2 ? parts[2] : ""
            let names = [("Dropbox", "Dropbox"), ("OneDrive", "OneDrive"), ("GoogleDrive", "Google 云端硬盘"), ("Box", "Box")]
            return names.first { provider.hasPrefix($0.0) }?.1 ?? "网盘"
        }
        if parts.first == "Dropbox" { return "Dropbox" }
        var folder = library.standardizedFileURL.deletingLastPathComponent()
        while !FileManager.default.fileExists(atPath: folder.path), path(folder) != "/" { folder.deleteLastPathComponent() }
        let found = path(folder)
        return found != path(home.standardizedFileURL) && found != "/" && synced(folder) ? "iCloud 云盘" : nil
    }

    /// 系统说这个文件夹是不是 iCloud 同步着的（只读它自己的属性，不读里面的东西）
    public static func isUbiquitous(_ folder: URL) -> Bool {
        (try? folder.resourceValues(forKeys: [.isUbiquitousItemKey]).isUbiquitousItem) == true
    }

    /// 给人看的写法：家目录里的从「文稿」「桌面」「下载」「iCloud 云盘」、网盘的文件夹写起，用 › 隔开；家目录外的照完整路径写
    public static func shown(_ library: URL, home: URL) -> String {
        guard var parts = below(home, library) else { return path(library.standardizedFileURL) }
        // 访达里叫的名字：iCloud 云盘、网盘那一层前面的 Library/… 不给人看
        if parts.starts(with: ["Library", "Mobile Documents", "com~apple~CloudDocs"]) {
            parts = ["iCloud 云盘"] + parts.dropFirst(3)
        } else if parts.starts(with: ["Library", "CloudStorage"]), parts.count > 2 {
            parts.removeFirst(2)
        }
        let named = ["Documents": "文稿", "Desktop": "桌面", "Downloads": "下载"]
        if let first = parts.first { parts[0] = named[first] ?? first }
        return parts.joined(separator: " › ")
    }

    /// 完整路径，不带最后那个 /（给网页看的、网页回过来比的都是这样）
    public static func path(_ url: URL) -> String {
        let path = url.path(percentEncoded: false)
        return path.count > 1 && path.hasSuffix("/") ? String(path.dropLast()) : path
    }

    /// 记进文件里的写法：家目录里的写成 ~/ 开头
    static func written(_ library: URL, home: URL) -> String {
        below(home, library).map { "~/" + $0.joined(separator: "/") } ?? path(library.standardizedFileURL)
    }

    /// 在家目录里：从家目录往下的一层层；不在（或者就是家目录）是 nil
    private static func below(_ home: URL, _ url: URL) -> [String]? {
        let full = path(url.standardizedFileURL)
        let base = path(home.standardizedFileURL)
        guard full.hasPrefix(base + "/") else { return nil }
        return full.dropFirst(base.count + 1).split(separator: "/").map(String.init)
    }
}
