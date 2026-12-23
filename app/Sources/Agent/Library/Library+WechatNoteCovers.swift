import Foundation
import Shared

// 小绿书列表那张图换成第一张图（公众号这条线第 19 张，2026-12-15 用户验收时看出来的）：v0.4.535 以前存的小绿书拿微信给的方块封面当列表的图，
// 照第一张图的竖格子排就被放大、裁掉一圈。开后台时照原始数据把每条小绿书重写一回（Library+Rebuild）：图的编号往前挪一个、存好的改名不重下，
// 方块封面不再用、连文件一起删掉；新的第一张图的缩略图由接着的那一轮下载补做（AgentService 里先叫这里、再 kick 下载）。
// 都换成了记一笔，以后不再过；没换成的记日志，下次开后台再试。
extension Library {
    static let wechatNoteCoversKey = "wechat_note_covers"

    func redoWechatNoteCovers() {
        guard sources.contains(.wechatNote) else { return }
        do {
            guard try database.setting(Self.wechatNoteCoversKey) == nil else { return }
            var all = true
            for moved in try database.moves.items(source: Source.wechatNote.id) {
                do {
                    guard let item = try database.detailItem(moved.id), !item.needsCompletion else { continue }
                    let folder = root.appending(path: item.folder, directoryHint: .isDirectory)
                    guard let raw = try existingRawData(in: folder) else { continue }
                    let source = Source.wechatNote
                    try rebuild(item: moved.id, source: source, raw: raw, saved: item.savedAt, in: folder,
                                rule: DownloadRecords.Rule(download: try downloadsMedia(source)))
                } catch {
                    all = false
                    AgentLog.write("第 \(moved.id) 条小绿书列表那张图没换成，下次开后台再试：\(error)")
                }
            }
            if all { try database.setSetting(Self.wechatNoteCoversKey, "1") }
        } catch {
            AgentLog.write("小绿书列表那张图没换完，下次开后台再试：\(error)")
        }
    }
}
