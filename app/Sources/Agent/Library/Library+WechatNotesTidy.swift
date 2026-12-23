import Foundation
import Shared

// 小绿书挪完以后收拾（公众号这条线第 19 张）：v0.4.533 挪的时候漏了两样——
// 内容.md 开头还写「来源: 公众号」，改成「来源: 小绿书」（只改开头那一段里的这一行，正文不动）；
// 公众号里那个作者的文件夹挪空了还留着：空的（只剩访达自己的 .DS_Store 也算空）删掉，里面还有别的文章的不动。
// 已经挪过的（装 v0.4.533 时挪的）开后台时补一回，以后新挪的挪完也走这一步（Library+WechatNotes）。都收拾好记一笔，不再看。
extension Library {
    static let wechatNotesTidiedKey = "wechat_notes_tidied"

    static func tidyWechatNotes(_ database: CoreDatabase, root: URL, log: (String) -> Void) throws {
        var failed = false
        let wechatFolder = root.appending(path: Area.items.rawValue).appending(path: Source.wechat.folder)
        for item in try database.moves.items(source: Source.wechatNote.id) {
            do {
                try retitleSource(root.appending(path: item.folder).appending(path: contentsFile))
                try removeIfEmpty(wechatFolder.appending(path: FolderName.author(item.authorHandle)))
            } catch {
                failed = true
                log("第 \(item.id) 条小绿书挪过去以后没收拾好，下次开后台再试：\(error)")
            }
        }
        if !failed { try database.setSetting(wechatNotesTidiedKey, "yes") }
    }

    /// 内容.md 开头那一段（两行 --- 之间）里的「来源: 公众号」改成「来源: 小绿书」；没有这个文件、已经改过的不动
    private static func retitleSource(_ file: URL) throws {
        guard FileManager.default.fileExists(atPath: file.path),
              let text = FrontMatter.replacing("来源: " + Source.wechat.folder, with: "来源: " + Source.wechatNote.folder,
                                               in: try String(contentsOf: file, encoding: .utf8)) else { return }
        try Data(text.utf8).write(to: file, options: .atomic)
    }

    /// 文件夹空了（只剩访达的 .DS_Store 也算）就删掉；不在的、还有别的东西的不动
    private static func removeIfEmpty(_ folder: URL) throws {
        guard let names = try? FileManager.default.contentsOfDirectory(atPath: folder.path),
              names.allSatisfy({ $0 == ".DS_Store" }) else { return }
        try FileManager.default.removeItem(at: folder)
    }
}
