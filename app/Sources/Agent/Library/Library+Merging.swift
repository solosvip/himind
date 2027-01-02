import Foundation
import Shared

// 一条链接暂时认不出它属于哪段对话，可能先成为单独收藏。认出以后合成最早的那一条；
// 原目录和用户放进去的文件都不删，旧 内容.md 留一条去完整内容的相对链接，交给 AI 的路径仍能用。
extension Library {
    /// later：按意思搜的不马上算，排到夜里（一大批以前的）
    func update(_ item: CoreDatabase.Item, merging others: [CoreDatabase.Item], with capture: Capture, later: Bool = false) throws -> PluginProtocol.Status {
        let items = [item] + others
        var originals: [Int64: JSONValue] = [:]
        var copies: [(file: DownloadRecords.StoredFile, quality: Int?)] = []
        for current in items {
            let folder = root.appending(path: current.folder)
            guard FileManager.default.fileExists(atPath: folder.path) else {
                throw Rejection(status: 409, message: "此收藏的文件夹不在原位置（\(current.folder)），请放回原处后重新抓取")
            }
            originals[current.id] = try existingRawData(in: folder)
            if current.id != item.id { copies += try database.downloads.completed(of: current.id) }
        }
        let existing = items.compactMap { originals[$0.id] }
        let folder = root.appending(path: item.folder)
        // 别的那几条里已经存好的图拷过来用：关着下载也照样排上、马上拷（防：合并以后本地明明有，却指向原网站）
        let rule = DownloadRecords.Rule(download: try downloadsMedia(capture.source), copies: Set(copies.map(\.file.url)),
                                        singles: try database.singles.urls(of: others.map(\.id)))
        let contents = try write(capture, capture.rawData(existing), saved: item.savedAt, to: folder, item: item.id, rule: rule)
        let plan = try database.refresh(item, with: capture, contents: contents, rule: rule, at: now(), merging: others)
        rename(plan, item: item.id, in: folder)
        if !others.isEmpty { try dropSamePrompts(of: item.id) }
        noteLostVideos(item.id, capture.source)
        do { try bringPromptFilms(of: item.id) } catch { AgentLog.write("第 \(item.id) 条收藏重新抓到的视频，没换到提示词上：\(error)") }
        var uncopied = false
        for copy in copies {
            guard let original = others.first(where: { $0.id == copy.file.item }) else { continue }
            let file = Self.mediaFile(copy.file.name, kind: copy.file.kind, in: root.appending(path: original.folder))
            let job = DownloadRecords.Job(target: .file(item: item.id, url: copy.file.url), url: copy.file.url, kind: copy.file.kind, listed: false)
            do {
                if try !database.downloads.waiting(job).isEmpty {
                    try store(job, file: Data(contentsOf: file), thumbnail: nil, quality: copy.quality)
                }
            } catch {
                guard !rule.download.contains(copy.file.kind) else { AgentLog.write("合并收藏时复用图片没成功，交下载队列再试：\(error)"); continue }
                // 关着下载：拷不成就只记原地址，不去网上下
                AgentLog.write("合并收藏时复用图片没成功，关着下载，只记原地址：\(error)")
                try? database.downloads.leaveRemote(job, at: now())
                uncopied = true
            }
        }
        if uncopied { relinkContents(item: item.id) }
        for other in others {
            // 最早的收藏留下，指引始终指向更早的收藏，不会形成循环。中文和空格写成合法的链接。
            let relative = Array(repeating: "..", count: other.folder.split(separator: "/").count).joined(separator: "/") + "/" + item.folder + "/" + Self.contentsFile
            let target = relative.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed)!
            let pointer = "# 已并入同一段对话\n\n[打开完整内容](<\(target)>)\n"
            let old = root.appending(path: other.folder)
            do {
                try Data(pointer.utf8).write(to: old.appending(path: Self.contentsFile), options: .atomic)
                let raw = (originals[other.id] ?? .object([:])).merged(with: .object([
                    "merged_into": .string(item.folder), "needs_completion": .bool(false),
                ]))
                try raw.encoded().write(to: old.appending(path: Self.rawDataFile), options: .atomic)
            } catch { AgentLog.write("收藏已合并，旧目录的指引没写成（\(other.folder)）：\(error)") }
        }
        changes.record(items.map(\.id))
        removeSemantic(others.map(\.id))
        queueSemantic([item.id], later: later ? [item.id: CoreDatabase.timestamp(item.savedAt)] : nil)
        if !later { queueIntro(item.id, source: capture.source) }
        if capture.source == .github { shotBell.ring() }
        if !later { queuePictures(refreshed: item.id, wasLink: item.needsCompletion) }
        queueFiling([item.id], changed: true)
        if !later { queueTranslation(item.id) }
        try queueCaptions(item: item.id)
        return .updated
    }
}
