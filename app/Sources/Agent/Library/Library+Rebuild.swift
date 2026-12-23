import Foundation
import Shared

// 照原始数据把一条已经存的收藏重写一遍（不去原网站取）：内容.md、列表那一行的样子、文件记录跟着新算的重记，
// 编号挪了的图连缩略图一起改名（不重新下载），不再用的删掉，再告诉窗口这条变了。
// 以前存的收藏补记视频（Library+Video）、小绿书列表那张图换成第一张图（Library+WechatNoteCovers）都走这里。
extension Library {
    func rebuild(item id: Int64, source: Source, raw: JSONValue, saved: Date, in folder: URL, rule: DownloadRecords.Rule) throws {
        let contents = try write(source, raw, saved: saved, to: folder, item: id, rule: rule)
        let plan = try database.rebuilt(item: id, source: source.id, contents: contents, rule: rule, at: now())
        rename(plan, item: id, in: folder)
        changes.record([id])
    }
}
