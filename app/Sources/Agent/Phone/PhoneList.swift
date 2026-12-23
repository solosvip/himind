import Foundation

// 手机上点「存到 himind」，链接放在哪、后台怎么拿（第 1 段第 25 张工单）。正式的是提醒事项里的「himind」列表（RemindersList）；
// 检查里不碰这台 Mac 的提醒事项，换成一个文件夹，一个小文件是一条。
struct PhoneList: Sendable {
    /// 一条：编号只给 remove 用；text 是标题、备注、网址连在一起
    struct Entry: Sendable, Equatable {
        var id: String
        var text: String
    }

    enum Problem: Error, Equatable {
        /// 系统不让 himind 读提醒事项（拒绝过那个弹窗）
        case denied
        /// 这台 Mac 的 iCloud 没打开提醒事项：手机上记的同步不过来
        case noICloud
    }

    /// 现在列着的；没有列表就先建好，第一次会弹窗问能不能读（等用户点了才回）
    var entries: @Sendable () async throws -> [Entry]
    /// 收下了的删掉；已经不在了的不算错
    var remove: @Sendable ([Entry]) async throws -> Void
    /// 里面有变动就来一下：不用等下一眼
    var changes: @Sendable () -> AsyncStream<Void>

    /// 检查用的：folder 里一个 .txt 是一条
    static func folder(_ folder: URL) -> PhoneList {
        PhoneList(
            entries: {
                try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
                return try FileManager.default.contentsOfDirectory(atPath: folder.path).filter { $0.hasSuffix(".txt") }.sorted().map {
                    Entry(id: $0, text: try String(contentsOf: folder.appending(path: $0), encoding: .utf8))
                }
            },
            remove: { for one in $0 { try FileManager.default.removeItem(at: folder.appending(path: one.id)) } },
            changes: { AsyncStream { $0.finish() } }
        )
    }
}
