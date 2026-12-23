import Foundation
import Shared

// 公众号的小绿书单独成一类（公众号这条线第 19 张，2026-12-15 用户定）：以前存在公众号里的小绿书，后台打开时挪到「小绿书」来源——
// 文件夹从 收藏/公众号/@公众号名/… 挪到 收藏/小绿书/@公众号名/…（同名加「 2」），核心库改来源和文件夹，头像照搬一份；
// 设置「下载媒体」里公众号的图片勾着的，小绿书跟着勾一回。都挪成了记一笔，以后不再一条条看；挪完收拾内容.md 的来源、空文件夹（Library+WechatNotesTidy）；
// 哪条没挪成（原始数据读不出、文件夹挪不动）照旧留在公众号里、记日志，下次开后台再试。原始数据里的 source 不改（没有地方照它分来源）。
// 备份不用管：旧文件夹在备份里没了，核心库里没有它、也没有彻底删除的记录，比差异时不算（BackupCompare.judge），照常过期。
extension Library {
    static let wechatNotesMovedKey = "wechat_notes_moved"
    static let wechatNotesMediaKey = "wechat_notes_media"

    static func moveWechatNotes(_ database: CoreDatabase, root: URL, sources: [Source], log: @escaping (String) -> Void = AgentLog.write) {
        guard sources.contains(.wechat), sources.contains(.wechatNote) else { return }
        do {
            if try database.setting(wechatNotesMediaKey) != "yes" {
                try inheritWechatNoteMedia(database)
                try database.setSetting(wechatNotesMediaKey, "yes")
            }
            if try database.setting(wechatNotesMovedKey) != "yes" {
                var failed = false
                for item in try database.moves.items(source: Source.wechat.id) {
                    do {
                        guard try isWechatNote(root.appending(path: item.folder)) else { continue }
                        try moveWechatNote(item, database: database, root: root)
                    } catch {
                        failed = true
                        log("第 \(item.id) 条小绿书没挪到「小绿书」，照旧在公众号里，下次开后台再试：\(error)")
                    }
                }
                if !failed { try database.setSetting(wechatNotesMovedKey, "yes") }
            }
            // 都挪完了再收拾：内容.md 的「来源」那一行、挪空的公众号作者文件夹（Library+WechatNotesTidy）
            if try database.setting(wechatNotesMovedKey) == "yes", try database.setting(wechatNotesTidiedKey) != "yes" {
                try tidyWechatNotes(database, root: root, log: log)
            }
        } catch {
            log("小绿书从公众号里挪出来没做完，下次开后台再试：\(error)")
        }
    }

    /// 这个文件夹里存的是小绿书：照原始数据里文章的种类认。文件夹已经没了的不算；原始数据在、读不出来的报错（下次开后台再看）
    private static func isWechatNote(_ folder: URL) throws -> Bool {
        let file = folder.appending(path: rawDataFile)
        guard FileManager.default.fileExists(atPath: file.path) else { return false }
        return try WechatArticle(JSONValue.parse(Data(contentsOf: file))["article"]).isPictures
    }

    /// 先挪文件夹，再改核心库；核心库没改成就把文件夹挪回去。头像文件照搬一份（公众号里这个公众号的文章还用着原来那份）
    private static func moveWechatNote(_ item: ItemMoves.Item, database: CoreDatabase, root: URL) throws {
        let fileManager = FileManager.default
        let parent = [Area.items.rawValue, Source.wechatNote.folder, FolderName.author(item.authorHandle)].joined(separator: "/")
        let name = try FolderName.unique(URL(filePath: item.folder).lastPathComponent) { name in
            let path = parent + "/" + name
            return try database.folderIsTaken(path) || fileManager.fileExists(atPath: root.appending(path: path).path)
        }
        let folder = parent + "/" + name
        try fileManager.createDirectory(at: root.appending(path: parent), withIntermediateDirectories: true)
        try fileManager.moveItem(at: root.appending(path: item.folder), to: root.appending(path: folder))
        do {
            try database.moves.move(item, from: Source.wechat.id, to: Source.wechatNote.id, folder: folder)
        } catch {
            try? fileManager.moveItem(at: root.appending(path: folder), to: root.appending(path: item.folder))
            throw error
        }
        let avatars = { (source: Source) in root.appending(path: Area.items.rawValue).appending(path: source.folder).appending(path: avatarsFolder) }
        let avatar = item.authorId + ".webp"
        let from = avatars(.wechat).appending(path: avatar), to = avatars(.wechatNote).appending(path: avatar)
        if fileManager.fileExists(atPath: from.path), !fileManager.fileExists(atPath: to.path) {
            try? fileManager.createDirectory(at: avatars(.wechatNote), withIntermediateDirectories: true)
            try? fileManager.copyItem(at: from, to: to)
        }
    }
}
