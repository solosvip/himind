import Foundation
import Shared
import UniformTypeIdentifiers

// 电脑上的文件收进资料库（第 01 张）：外框已经把它拷到暂存处（缓存/添加中/<一个文件一个的文件夹>/<原名>），这里认重复、
// 挪进 收藏/视频｜图片｜文件/<日期 文件名>/、写 内容.md、记进核心库。原来那份一个字不动（这里碰不到它）。
// 建到一半后台没了（断电、重启）：建文件夹以前先记下在建哪个，记进核心库的同一次写里抹掉；下次开后台还记着的就删掉，不留半截。
extension Library {
    static let stagingFolder = "添加中"
    private static let unfinishedKey = "local_file_adding"

    /// 暂存处：在「缓存」里（时间机器不备份），和「收藏」同一块盘，挪过去只是改个名字
    nonisolated var staging: URL { folder(.cache).appending(path: Self.stagingFolder, directoryHint: .isDirectory) }

    /// 一样大的那几份（认重复：一样大的才算校验值）
    func localFiles(sized bytes: Int64) throws -> [LocalFileRecords.Row] { try database.localFiles.sameSize(bytes) }

    nonisolated func url(of row: LocalFileRecords.Row) -> URL { root.appending(path: row.folder).appending(path: row.name) }

    /// 这一条是电脑上的文件时，收进来的那份原件在哪（列表小图、「用默认程序打开」）
    func localOriginal(_ item: Int64) throws -> URL? {
        try database.localFiles.path(of: item).map { root.appending(path: $0.folder).appending(path: $0.name) }
    }

    func setLocalHash(_ sha256: String, item: Int64) throws { try database.localFiles.setHash(sha256, item: item) }

    /// 内容一样的早收过：回原来那一条（在废纸篓里的放回来；原来那份文件丢了的，用这次的补上）。没收过是 nil
    func reuseLocalFile(_ staged: URL, bytes: Int64, sha256: String?) throws -> LocalFilesAPI.Added? {
        guard let sha256, let row = try database.localFiles.sameSize(bytes).first(where: { $0.sha256 == sha256 }) else { return nil }
        let stored = url(of: row)
        if !FileManager.default.fileExists(atPath: stored.path) {
            try FileManager.default.createDirectory(at: stored.deletingLastPathComponent(), withIntermediateDirectories: true)
            try FileManager.default.moveItem(at: staged, to: stored)
        }
        if row.trashed { _ = try database.trash.move([row.item], to: .here, at: now()) }
        changes.record([row.item], content: false)
        return LocalFilesAPI.Added(id: row.item, source: row.source, existed: true)
    }

    /// 收下一份新的：staged 挪进它那一条的文件夹
    func addLocalFile(_ staged: URL, record: LocalFileRecord, source: Source, sha256: String?) throws -> LocalFilesAPI.Added {
        // 算校验值、读内容的工夫里可能刚收过同一份
        if let found = try reuseLocalFile(staged, bytes: record.bytes, sha256: sha256) { return found }
        let saved = now()
        let relative = try newLocalFolder(source, title: record.title, saved: saved)
        let folder = root.appending(path: relative, directoryHint: .isDirectory)
        try database.setSetting(Self.unfinishedKey, relative)
        let id: Int64
        do {
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            try FileManager.default.moveItem(at: staged, to: folder.appending(path: record.file))
            let raw = try record.json()
            let contents = LocalContents.render(record, saved: saved, timeZone: timeZone)
            try raw.encoded().write(to: folder.appending(path: Self.rawDataFile), options: .atomic)
            _ = try writeLinked(contents, remote: [:], in: folder)
            let capture = Capture(source: source, sourceId: record.id, action: .save, url: record.address,
                                  authorId: "", authorHandle: "", published: saved, lead: record.title, leadFallback: source.folder,
                                  memberIds: [record.id], rawData: { _ in raw },
                                  contents: { _, saved, timeZone, _ in LocalContents.render(record, saved: saved, timeZone: timeZone) })
            id = try database.insert(capture, folder: relative, contents: contents, rule: DownloadRecords.Rule(download: []), at: saved) { item in
                try database.localFiles.insert(item: item, name: record.file, bytes: record.bytes, sha256: sha256, pages: record.reading.pages)
                try database.setSetting(Self.unfinishedKey, "")
            }
        } catch {
            try? FileManager.default.removeItem(at: folder)
            try? database.setSetting(Self.unfinishedKey, "")
            throw error
        }
        changes.record([id])
        queueSemantic([id])
        startCategories(for: source.id)
        queuePictures(id)
        queueFiling([id])
        settleBell.ring()
        // 设置选了下好就自动转的，拖进来的视频存好就排上，和网站下下来的一个样（用户定）；排不上不挡着收
        do { try transcribeAfterDownload(item: id, video: record.address) } catch { AgentLog.write("第 \(id) 条没排上转写：\(error)") }
        return LocalFilesAPI.Added(id: id, source: source.id, existed: false)
    }

    /// 上回建到一半的文件夹：核心库里没记上的删掉（里面是拷进来的那份，原件在原处没动）
    static func clearUnfinishedFile(_ database: CoreDatabase, root: URL) {
        guard let relative = try? database.setting(unfinishedKey), relative.hasPrefix(Area.items.rawValue + "/") else { return }
        if (try? database.folderIsTaken(relative)) == false { try? FileManager.default.removeItem(at: root.appending(path: relative)) }
        try? database.setSetting(unfinishedKey, "")
    }

    /// 原文件叫 内容.md、原版.html 或点开头（访达里看不见）的，换个名字放，免得撞上 himind 自己写的那几份
    static func storedName(_ name: String) -> String {
        let taken = [contentsFile, originalFile, rawDataFile].map { $0.lowercased() }
        guard taken.contains(name.lowercased()) || name.hasPrefix(".") else { return name }
        return "原件 " + name.drop { $0 == "." }
    }

    /// 打开那一条的原文件和它是哪种（照后缀认）；不是电脑上的文件、文件没了是 nil
    func openLocalFile(_ item: Int64) throws -> (file: FileHandle, type: String)? {
        guard let found = try database.localFiles.path(of: item) else { return nil }
        let folder = root.resolvingSymlinksInPath().appending(path: found.folder).standardizedFileURL
        let file = folder.appending(path: found.name).resolvingSymlinksInPath().standardizedFileURL
        guard file.path.hasPrefix(folder.path + "/"), (try? file.resourceValues(forKeys: [.isRegularFileKey]).isRegularFile) == true else { return nil }
        let type = UTType(filenameExtension: file.pathExtension)?.preferredMIMEType ?? "application/octet-stream"
        return (try FileHandle(forReadingFrom: file), type)
    }

    /// 收藏/<视频｜图片｜文件>/<日期 文件名>，同名的加「 2」「 3」
    private func newLocalFolder(_ source: Source, title: String, saved: Date) throws -> String {
        let parent = [Area.items.rawValue, source.folder].joined(separator: "/")
        let name = FolderName.title(published: saved, text: title, fallback: source.folder, timeZone: timeZone)
        return try freeLocalFolder(parent + "/" + name)
    }
}
