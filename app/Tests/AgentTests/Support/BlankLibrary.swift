import Foundation
@testable import Agent

/// 一份空的核心库：八十几步升级都走完了，别的什么都没有。检查新开资料库以前先抄一份过去，不用各自从头升级一遍
/// （从头走要 120 毫秒，两千多条检查加起来四五分钟；抄一份 2 毫秒。2026-12-30 在 GitHub 的机器上量的）。
/// 升级本身另有检查从头走：CoreDatabaseTests、KnowledgeUpgradeTests 这些不用它。
enum BlankLibrary {
    private static let made = Result {
        let folder = TestTemp.root.appending(path: "空的核心库", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let file = folder.appending(path: CoreDatabase.fileName)
        // 开了就关：没写进文件的那几样（-wal、-shm）关的时候收回去，只剩一个文件可抄
        _ = try CoreDatabase(path: file.path)
        return file
    }

    /// 放进一个还没有核心库的资料库文件夹
    static func place(in library: URL) throws {
        let folder = library.appending(path: Library.Area.database.rawValue, directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try FileManager.default.copyItem(at: made.get(), to: folder.appending(path: CoreDatabase.fileName))
    }
}
