import Foundation
import Shared

/// 会动的网页的源代码放在收藏文件夹里（网页这条线第 09 张，LiveShelf）
extension Library {
    /// 收下一份，等着试放。这一条不在了、交来的不是这一条的网页，抛 Rejection
    func keepLive(_ pack: LivePack, item: Int64) throws {
        guard let found = try database.detailItem(item), found.source == Source.web.id, let base = try liveBase(item) else {
            throw Rejection(status: 404, message: "himind 中没有这个网页")
        }
        try LiveShelf.write(pack, to: base.appending(path: LiveShelf.trialFolder, directoryHint: .isDirectory))
        AgentLog.write("收下 \(found.url) 的源代码，等着试放")
    }

    /// 试放完：放得好的换上去，放不好的删掉、照旧用定格的（上回存的那一份也不留，网页已经变了）
    func settleLive(item: Int64, plays: Bool) throws {
        guard let base = try liveBase(item) else { return }
        let files = FileManager.default
        let trial = base.appending(path: LiveShelf.trialFolder, directoryHint: .isDirectory)
        let kept = base.appending(path: LiveShelf.folder, directoryHint: .isDirectory)
        guard files.fileExists(atPath: trial.path) else { return }
        try? files.removeItem(at: kept)
        if plays { try files.moveItem(at: trial, to: kept) } else { try files.removeItem(at: trial) }
        changes.record([item])
    }

    /// trial：要还没试放的那一份
    func liveShelf(item: Int64, trial: Bool = false) throws -> LiveShelf? {
        try liveBase(item).flatMap { LiveShelf(folder: $0.appending(path: trial ? LiveShelf.trialFolder : LiveShelf.folder, directoryHint: .isDirectory)) }
    }

    /// 收下了、还没试放完的（后台中途关了，下次开起来接着试）
    func liveWaiting() throws -> [Int64] {
        try database.items(from: .web).filter { item in
            try liveBase(item).map { FileManager.default.fileExists(atPath: $0.appending(path: LiveShelf.trialFolder).path) } ?? false
        }
    }

    private func liveBase(_ item: Int64) throws -> URL? {
        try database.folder(of: item).map { root.appending(path: $0, directoryHint: .isDirectory) }
    }
}
