import Foundation
import Testing
@testable import Shared

// 资料库放在哪（第 1 段第 36 张）：记位置的文件怎么读写、选的文件夹怎么变成资料库、网盘同步的文件夹认不认得出。
// 都在临时的「家目录」里做，不碰用户的。
@Suite struct LibraryLocationTests {
    func home() throws -> URL {
        let home = FileManager.default.temporaryDirectory.appending(path: "himind-location-\(UUID().uuidString)", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: home, withIntermediateDirectories: true)
        return home
    }

    @Test("记下、读回：家目录里的写成 ~/ 开头（换了用户名也找得到），家目录外的写完整路径；没记过、读不懂是 nil") func savesAndReads() throws {
        let home = try home()
        defer { try? FileManager.default.removeItem(at: home) }
        #expect(LibraryLocation.saved(home: home) == nil)

        let inside = home.appending(path: "Documents/himind资料库", directoryHint: .isDirectory)
        try LibraryLocation.save(inside, home: home)
        let text = try String(contentsOf: home.appending(path: LibraryLocation.record), encoding: .utf8)
        #expect(text == "~/Documents/himind资料库\n")
        #expect(LibraryLocation.saved(home: home)?.path == inside.path)
        // 换一个家目录（换了用户名、搬到新 Mac）：~/ 照新的家目录算
        let moved = try self.home()
        defer { try? FileManager.default.removeItem(at: moved) }
        try FileManager.default.createDirectory(at: moved.appending(path: "Library/Application Support/himind"), withIntermediateDirectories: true)
        try FileManager.default.copyItem(at: home.appending(path: LibraryLocation.record), to: moved.appending(path: LibraryLocation.record))
        #expect(LibraryLocation.saved(home: moved)?.path == moved.appending(path: "Documents/himind资料库").path)

        try LibraryLocation.save(URL(filePath: "/Volumes/外接盘/himind资料库/"), home: home)
        #expect(try String(contentsOf: home.appending(path: LibraryLocation.record), encoding: .utf8) == "/Volumes/外接盘/himind资料库\n")
        #expect(LibraryLocation.saved(home: home)?.path == "/Volumes/外接盘/himind资料库")

        for bad in ["", "\n", "Documents/himind资料库", "~/", "/"] {
            try Data(bad.utf8).write(to: home.appending(path: LibraryLocation.record))
            #expect(LibraryLocation.saved(home: home) == nil, "\(bad)")
        }
        // 用户自己改的：前后多了空格、多了一行，照第一行读
        try Data("  ~/Desktop/资料  \n别的\n".utf8).write(to: home.appending(path: LibraryLocation.record))
        #expect(LibraryLocation.saved(home: home)?.path == home.appending(path: "Desktop/资料").path)
    }

    @Test("选的文件夹：叫 himind资料库、或者里面有核心库的就用它；别的在里面放一个 himind资料库") func choosesLibrary() throws {
        let home = try home()
        defer { try? FileManager.default.removeItem(at: home) }
        let plain = home.appending(path: "随便", directoryHint: .isDirectory)
        #expect(LibraryLocation.library(choosing: plain).path == plain.appending(path: "himind资料库").path)
        let named = home.appending(path: "himind资料库", directoryHint: .isDirectory)
        #expect(LibraryLocation.library(choosing: named).path == named.path)
        // 改过名的旧资料库：里面有核心库
        let renamed = home.appending(path: "我的收藏", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: renamed.appending(path: "数据库"), withIntermediateDirectories: true)
        FileManager.default.createFile(atPath: renamed.appending(path: LibraryLocation.marker).path, contents: Data())
        #expect(LibraryLocation.library(choosing: renamed).path == renamed.path)
    }

    @Test("网盘同步的文件夹：iCloud 云盘、各家网盘（文件提供程序那一层、老的 Dropbox）、iCloud 同步着的「文稿」都认得出；本机的不算") func knowsCloud() throws {
        let home = try home()
        defer { try? FileManager.default.removeItem(at: home) }
        let never: (URL) -> Bool = { _ in false }
        func cloud(_ path: String, synced: @escaping (URL) -> Bool = never) -> String? {
            LibraryLocation.cloud(home.appending(path: path, directoryHint: .isDirectory), home: home, synced: synced)
        }
        #expect(cloud("Library/Mobile Documents/com~apple~CloudDocs/himind资料库") == "iCloud 云盘")
        #expect(cloud("Library/CloudStorage/Dropbox/himind资料库") == "Dropbox")
        #expect(cloud("Library/CloudStorage/OneDrive-个人/资料/himind资料库") == "OneDrive")
        #expect(cloud("Library/CloudStorage/GoogleDrive-me@example.com/我的云端硬盘/himind资料库") == "Google 云端硬盘")
        #expect(cloud("Library/CloudStorage/坚果云/himind资料库") == "网盘")
        #expect(cloud("Dropbox/himind资料库") == "Dropbox")
        #expect(cloud("Documents/himind资料库") == nil)
        #expect(cloud("Library/Mobile Documents") == "iCloud 云盘")

        // iCloud 同步着的「文稿」：资料库还没建，问的是外面那个「文稿」
        try FileManager.default.createDirectory(at: home.appending(path: "Documents"), withIntermediateDirectories: true)
        var asked: [String] = []
        let documents: (URL) -> Bool = { folder in
            asked.append(folder.lastPathComponent)
            return folder.lastPathComponent == "Documents"
        }
        #expect(cloud("Documents/himind资料库", synced: documents) == "iCloud 云盘")
        #expect(asked == ["Documents"])
        // 资料库已经在了（这一版以前装的）也只问外面的「文稿」，不碰资料库本身（防：用户还没选就弹「访问文稿」的权限窗）
        try FileManager.default.createDirectory(at: home.appending(path: "Documents/himind资料库"), withIntermediateDirectories: true)
        asked = []
        #expect(cloud("Documents/himind资料库", synced: documents) == "iCloud 云盘")
        #expect(asked == ["Documents"])
        // 外面一路都没建的问到家目录为止，家目录本身不问
        asked = []
        #expect(cloud("还没有/也没有/himind资料库", synced: documents) == nil)
        #expect(asked.isEmpty)
        // 家目录外面的照样问
        let outside = FileManager.default.temporaryDirectory.appending(path: "himind-out-\(UUID().uuidString)", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: outside, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: outside) }
        #expect(LibraryLocation.cloud(outside.appending(path: "himind资料库"), home: home, synced: { $0.path == outside.path }) == "iCloud 云盘")
    }

    @Test("给人看的写法：「文稿 › himind资料库」「iCloud 云盘 › himind资料库」，家目录外的写完整路径") func shows() {
        let home = URL(filePath: "/Users/me", directoryHint: .isDirectory)
        #expect(LibraryLocation.shown(LibraryLocation.suggested(home: home), home: home) == "文稿 › himind资料库")
        #expect(LibraryLocation.shown(URL(filePath: "/Users/me/Desktop/a/himind资料库/"), home: home) == "桌面 › a › himind资料库")
        #expect(LibraryLocation.shown(URL(filePath: "/Users/me/资料/himind资料库"), home: home) == "资料 › himind资料库")
        #expect(LibraryLocation.shown(URL(filePath: "/Volumes/外接盘/himind资料库"), home: home) == "/Volumes/外接盘/himind资料库")
        // 网盘里的照访达里的叫法写（劝阻时让人认得出是哪）
        #expect(LibraryLocation.shown(URL(filePath: "/Users/me/Library/Mobile Documents/com~apple~CloudDocs/himind资料库"), home: home) == "iCloud 云盘 › himind资料库")
        #expect(LibraryLocation.shown(URL(filePath: "/Users/me/Library/CloudStorage/Dropbox/himind资料库"), home: home) == "Dropbox › himind资料库")
        #expect(LibraryLocation.shown(URL(filePath: "/Users/me/Library/Mobile Documents/iCloud~is~workflow/himind资料库"), home: home)
                == "Library › Mobile Documents › iCloud~is~workflow › himind资料库")
    }
}
