import Foundation
import Shared

/// 普通网页的原版怎么放（网页这条线第 03 张）：原版.html 旁边一个 原版/ 文件夹，里面是它要的样式、图、字体、页内的框。
/// 还没补下的列在 原版/.待补.json（PageParts 照它下，下完删掉；后台中途关了，下次开起来接着下）。
extension Library {
    static let pendingFile = ".待补.json"
    /// 这一条的原版上回为什么没存成（PagePack.Problem）；存成了就删掉
    static let problemFile = ".原版没存成"

    /// 收下一页的原版。这一条不在了、包里的网页不是这一条的，抛 Rejection。
    /// 先把样式、图放好，再换 原版.html，最后清掉用不着的：中途断了，看到的总是完整的一份
    func storePage(_ pack: PagePack, item: Int64) throws {
        guard let found = try database.detailItem(item), found.source == Source.web.id, let folder = try database.folder(of: item) else {
            throw Rejection(status: 404, message: "himind 中没有这个网页")
        }
        guard WebLink(pack.location)?.key == WebLink(found.url)?.key else { throw Rejection(status: 409, message: "页面已切换") }
        let base = root.appending(path: folder, directoryHint: .isDirectory)
        let parts = base.appending(path: PagePack.folder, directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: parts, withIntermediateDirectories: true)
        let had = Set(try FileManager.default.contentsOfDirectory(atPath: parts.path))
        for (name, data) in pack.files where !had.contains(name) { try data.write(to: parts.appending(path: name), options: .atomic) }
        try notePending(pack.missing.filter { !had.contains($0.name) }, in: parts)
        try Data(pack.html.utf8).write(to: base.appending(path: Self.originalFile), options: .atomic)
        try? FileManager.default.removeItem(at: base.appending(path: Self.problemFile))
        let kept = Set(pack.files.keys).union(pack.missing.map(\.name)).union([Self.pendingFile])
        for name in had.subtracting(kept) { try? FileManager.default.removeItem(at: parts.appending(path: name)) }
        changes.record([item])
    }

    /// 原版里会写着别的文件名的那几样字：原版.html、页内的框、样式表。备份比差异用，看原版现在还照不照丢的那一样
    /// （名字是照内容算的 16 位记号，字里撞不上）
    static func pageTexts(folder: URL) -> [Data] {
        let parts = folder.appending(path: PagePack.folder, directoryHint: .isDirectory)
        let all = (try? FileManager.default.contentsOfDirectory(at: parts, includingPropertiesForKeys: nil)) ?? []
        let inner = all.filter { ["css", "html"].contains($0.pathExtension) }
        return ([folder.appending(path: originalFile)] + inner).compactMap { try? Data(contentsOf: $0) }
    }

    /// 原版没存成：记下为什么，详情里照它说。以前存成过的那一份照样留着，不记
    func notePageProblem(_ problem: PagePack.Problem, item: Int64) throws {
        guard let found = try database.detailItem(item), found.source == Source.web.id, let folder = try database.folder(of: item) else { return }
        guard try originalPage(item: item) == nil else { return }
        try Data(problem.rawValue.utf8).write(to: root.appending(path: folder).appending(path: Self.problemFile), options: .atomic)
        changes.record([item])
    }

    func pageProblem(folder: String) -> PagePack.Problem? {
        (try? String(contentsOf: root.appending(path: folder).appending(path: Self.problemFile), encoding: .utf8)).flatMap(PagePack.Problem.init(rawValue:))
    }

    /// 原版还有东西等着补的那几条（后台开起来接着补）
    func pagesWithPending() throws -> [Int64] {
        try database.moves.items(source: Source.web.id).map(\.id).filter { try !pendingParts(item: $0).isEmpty }
    }

    /// 还等着补下的；都下完了删掉那份名单
    func notePending(_ missing: [PagePack.Missing], item: Int64) throws {
        guard let folder = try pageFolder(item) else { return }
        try notePending(missing, in: folder)
    }

    private func notePending(_ missing: [PagePack.Missing], in folder: URL) throws {
        let file = folder.appending(path: Self.pendingFile)
        if missing.isEmpty { try? FileManager.default.removeItem(at: file) } else { try JSONEncoder().encode(missing).write(to: file, options: .atomic) }
    }

    func pendingParts(item: Int64) throws -> [PagePack.Missing] {
        guard let file = try pageFolder(item)?.appending(path: Self.pendingFile), let data = try? Data(contentsOf: file) else { return [] }
        return (try? JSONDecoder().decode([PagePack.Missing].self, from: data)) ?? []
    }

    /// 补下来的一样：这一条还在才写
    func storePart(_ data: Data, name: String, item: Int64) throws {
        guard let folder = try pageFolder(item), PagePack.isName(name) else { return }
        try data.write(to: folder.appending(path: name), options: .atomic)
    }

    /// 原版要的一样东西（样式、图、字体、页内的框）；没有是 nil。只认 PagePack 起的那种名字，跳不出这个文件夹
    func pagePart(_ name: String, item: Int64) throws -> Data? {
        guard PagePack.isName(name), let folder = try pageFolder(item) else { return nil }
        return try? Data(contentsOf: folder.appending(path: name))
    }

    private func pageFolder(_ item: Int64) throws -> URL? {
        guard let folder = try database.folder(of: item) else { return nil }
        let base = root.resolvingSymlinksInPath().standardizedFileURL
        let parts = base.appending(path: folder).appending(path: PagePack.folder, directoryHint: .isDirectory).resolvingSymlinksInPath().standardizedFileURL
        return parts.path.hasPrefix(base.path + "/") && FileManager.default.fileExists(atPath: parts.path) ? parts : nil
    }
}
