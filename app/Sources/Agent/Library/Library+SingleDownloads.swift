import Foundation
import Shared

// 单独下载、单独删除（Shared 的 MediaAPI，下载与导出第 02 张）：资料库这边的账。一条的马上下，几条的排进慢慢下。
// 删掉的文件先挪到 缓存/刚删除的媒体/<一串>/，MediaAPI.undoSeconds 以后才真的删，这段时间里能撤销；后台重开时剩下的一起删掉。
extension Library {
    /// 一次单独删除：撤销照它挪回来
    struct MediaRemoval: Sendable, Equatable {
        let held: String
        let files: [SingleDownloads.Former]
    }

    private static let heldFolder = "刚删除的媒体"
    private nonisolated var heldMedia: URL { folder(.cache).appending(path: Self.heldFolder, directoryHint: .isDirectory) }

    func mediaState(_ target: MediaAPI.Target) throws -> MediaAPI.State {
        try known(target)
        return try fullState(target)
    }

    func downloadMedia(_ target: MediaAPI.Target) throws -> MediaAPI.State {
        if let id = target.ids.first, let part = try unfiledBiliPart(item: id, file: target.file) { try file(part, item: id) }
        try known(target)
        let items = try countingBackfill { try database.singles.queue(target, slowly: target.ids.count > 1, at: now()) }
        for item in items { relinkContents(item: item) }
        if !items.isEmpty { changes.record(items) }
        return try fullState(target)
    }

    /// 这几条里视频不下进资料库、导出时才现下的几条（YouTube 的，YouTube这条线第 09 张）
    func onlineVideos(_ ids: [Int64]) throws -> Int {
        try database.singles.count(ids, from: sources.filter(\.playsOnline).map(\.id))
    }

    /// 资料库里记着的，加上导出时才现下的 YouTube 视频（整条的才算，一条里的一个文件不算）
    private func fullState(_ target: MediaAPI.Target) throws -> MediaAPI.State {
        var state = try database.singles.state(target)
        if target.file == nil { state.videos.exportOnly = try onlineVideos(target.ids) }
        return state
    }

    /// 先在核心库改回只记地址，再挪走文件（反过来的话挪到一半出错，核心库会说存好了、文件却没了），重写 内容.md 指向原地址
    func removeMedia(_ target: MediaAPI.Target) throws -> Undoable<MediaAPI.Removed> {
        try known(target)
        let former = try countingBackfill { try database.singles.unload(target, at: now()) }
        guard !former.isEmpty else { return Undoable(MediaAPI.Removed(files: 0, bytes: 0), undo: nil) }
        let removal = MediaRemoval(held: UUID().uuidString, files: former)
        var removed = MediaAPI.Removed(files: 0, bytes: 0)
        var counted: Set<DownloadRecords.Job.Target> = []
        for one in former where one.state == .done {
            if one.file.kind != .video { try? FileManager.default.removeItem(at: thumbnailURL(item: one.file.item, name: one.file.name)) }
            guard let place = try place(of: one.file), FileManager.default.fileExists(atPath: place.path) else { continue }
            removed.bytes += DiskUse.bytes(place)
            if !one.poster, counted.insert(.file(item: one.file.item, url: one.file.url)).inserted { removed.files += 1 }
            hold(place, as: heldFile(one.file, in: removal.held))
        }
        let items = Array(Set(former.map(\.file.item))).sorted()
        if removed.files > 0, try database.singles.count(items, from: sources.filter(\.expires).map(\.id)) > 0 { removed.expires = true }
        for item in items { relinkContents(item: item) }
        changes.record(items)
        // 画面那几段当场不要了（字的照用，不用重算）
        removeMediaSemantic(former.map { ($0.file.item, $0.file.kind.folder + "/" + $0.file.name) })
        queueSemantic(items)
        let undo = undoLog.record(.media(removal))
        Task { [weak self] in
            try? await Task.sleep(for: .seconds(MediaAPI.undoSeconds))
            await self?.forgetMedia(undo, removal)
        }
        return Undoable(removed, undo: undo)
    }

    /// 撤销单独删除：文件挪得回来的改回存好的，原来排着的接着排；中间又下回来、重新抓取换了名字的不动。回哪几条
    func restoreMedia(_ removal: MediaRemoval) throws -> [Int64] {
        var items: Set<Int64> = []
        try countingBackfill {
            for one in removal.files where try database.singles.isUnloaded(one) {
                if one.state == .done {
                    guard let place = try place(of: one.file) else { continue }
                    do {
                        try FileManager.default.createDirectory(at: place.deletingLastPathComponent(), withIntermediateDirectories: true)
                        try FileManager.default.moveItem(at: heldFile(one.file, in: removal.held), to: place)
                    } catch {
                        AgentLog.write("撤销删除时没挪回来（\(place.path)）：\(error)")
                        continue
                    }
                }
                try database.singles.restore(one, at: now())
                items.insert(one.file.item)
            }
        }
        try? FileManager.default.removeItem(at: heldMedia.appending(path: removal.held))
        let restored = items.sorted()
        for item in restored { relinkContents(item: item) }
        changes.record(restored)
        queueSemantic(restored)
        return restored
    }

    /// 过了能撤销的时间：真的删掉
    func forgetMedia(_ undo: Int64, _ removal: MediaRemoval) {
        undoLog.drop(undo)
        try? FileManager.default.removeItem(at: heldMedia.appending(path: removal.held))
    }

    /// 后台启动：上次开着时删掉、还留着等撤销的，撤销记录已经没了，删掉
    nonisolated static func forgetHeldMedia(root: URL) {
        try? FileManager.default.removeItem(at: root.appending(path: Area.cache.rawValue).appending(path: heldFolder))
    }

    private func known(_ target: MediaAPI.Target) throws {
        guard try !database.singles.exists(target) else { return }
        throw Rejection(status: 404, message: target.file == nil ? "此收藏不存在" : "此收藏中没有此文件：\(target.file ?? "")")
    }

    private func place(of file: DownloadRecords.StoredFile) throws -> URL? {
        try database.folder(of: file.item).map { Self.mediaFile(file.name, kind: file.kind, in: root.appending(path: $0, directoryHint: .isDirectory)) }
    }

    private nonisolated func heldFile(_ file: DownloadRecords.StoredFile, in held: String) -> URL {
        heldMedia.appending(path: held).appending(path: String(file.item)).appending(path: file.kind.folder).appending(path: file.name)
    }

    /// 挪过去等撤销；挪不过去就直接删（核心库已经不算它了，不留没人管的文件）
    private func hold(_ file: URL, as target: URL) {
        do {
            try FileManager.default.createDirectory(at: target.deletingLastPathComponent(), withIntermediateDirectories: true)
            try FileManager.default.moveItem(at: file, to: target)
        } catch {
            AgentLog.write("单独删除时没挪走，直接删（\(file.path)）：\(error)")
            try? FileManager.default.removeItem(at: file)
        }
    }
}
