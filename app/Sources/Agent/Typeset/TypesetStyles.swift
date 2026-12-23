import Foundation
import Shared

// 排版样式（公众号这条线第 10 张，Shared 的 TypesetStyleAPI）：资料库「排版样式」文件夹里一种样式一份 md，文件名就是样式名。
// 列出、新建（写起步模板、用默认的编辑器打开）、导入（拷一份进来）、打开、改名、删除（进废纸篓）、设默认。
// 每回都现看文件夹，不另记名单：用户在访达里加的、删的、改了名的，下回就照新的；默认的那份不在了，看到时就把默认清掉。
// 名字照 Mac 的磁盘认：大小写不同、同一个字的不同写法算同一个（StyleName.same）。
// 写错了回 Rejection：名字不合规 400、没有这一种 404、重名 409，原话说清楚。
actor TypesetStyles {
    typealias API = TypesetStyleAPI
    private let library: Library
    private let finder: FinderActions
    private let folder: URL
    private let files = FileManager.default

    init(library: Library, finder: FinderActions) {
        self.library = library
        self.finder = finder
        folder = library.folder(.styles)
    }

    func list() async throws -> API.Styles {
        try await present(imported: nil)
    }

    func create(_ typed: String) async throws -> API.Styles {
        let name = try StyleName.checked(typed)
        try requireFree(name)
        finder.open(try write(Data(StyleTemplate.text.utf8), as: name))
        return try await list()
    }

    /// 导入用户选的 md：拷一份进来，原文件不动
    func importFile(_ path: String) async throws -> API.Styles {
        let data = try Self.readImport(path)
        let name = try FolderName.unique(StyleName.fromFile(URL(filePath: path))) { try file(named: $0) != nil }
        _ = try write(data, as: name)
        return try await present(imported: name)
    }

    func open(_ name: String) async throws -> API.Styles {
        finder.open(try existing(name))
        return try await list()
    }

    /// 默认的那种改了名照样是默认
    func rename(_ name: String, to typed: String) async throws -> API.Styles {
        let source = try existing(name)
        let current = StyleName.of(source)
        let target = try StyleName.checked(typed)
        guard target != current else { return try await list() }
        if StyleName.same(target, current) {
            // 只改了大小写：磁盘当它们是同一个名字，直接挪会说已经有了，先挪到一边再挪回来；挪不回来就放回原处，不让它藏在一边的名字下
            let aside = folder.appending(path: ".改名-\(UUID().uuidString).md")
            try files.moveItem(at: source, to: aside)
            do {
                try files.moveItem(at: aside, to: url(for: target))
            } catch {
                try? files.moveItem(at: aside, to: source)
                throw error
            }
        } else {
            try requireFree(target)
            try files.moveItem(at: source, to: url(for: target))
        }
        if try await isDefault(current) { try await library.setDefaultStyleName(target) }
        return try await list()
    }

    /// 放进系统的废纸篓；删的是默认的就当没设
    func remove(_ name: String) async throws -> API.Styles {
        let url = try existing(name)
        do {
            try finder.trash(url)
        } catch {
            AgentLog.write("排版样式 \(url.lastPathComponent) 放不进废纸篓：\(error)")
            throw Rejection(status: 500, message: "「\(StyleName.of(url))」放不进废纸篓：\(error.localizedDescription)")
        }
        if try await isDefault(StyleName.of(url)) { try await library.setDefaultStyleName(nil) }
        return try await list()
    }

    /// nil 是不设
    func setDefault(_ name: String?) async throws -> API.Styles {
        let chosen = try name.map { StyleName.of(try existing($0)) }
        try await library.setDefaultStyleName(chosen)
        return try await list()
    }

    // MARK: - 文件夹

    private func present(imported: String?) async throws -> API.Styles {
        let styles = try entries().map { API.Style(name: StyleName.of($0), summary: StyleSummary.of(file: $0)) }
        let stored = try await library.defaultStyleName()
        let chosen = stored.flatMap { stored in styles.first { StyleName.same($0.name, stored) }?.name }
        // 默认的那份在访达里删了、改了名：当没设，清掉记的名字（不然以后再建一份同名的，它又悄悄成了默认）
        if stored != nil, chosen == nil { try await library.setDefaultStyleName(nil) }
        return API.Styles(styles: styles, defaultStyle: chosen, imported: imported)
    }

    private func isDefault(_ name: String) async throws -> Bool {
        guard let stored = try await library.defaultStyleName() else { return false }
        return StyleName.same(stored, name)
    }

    /// 文件夹里的 md（藏起来的、文件夹不算），按名字排，和访达一样（「样式 2」在「样式 10」前面）；整个文件夹没了当一种也没有
    private func entries() throws -> [URL] {
        guard files.fileExists(atPath: folder.path) else { return [] }
        let all = try files.contentsOfDirectory(at: folder, includingPropertiesForKeys: [.isRegularFileKey], options: [.skipsHiddenFiles])
        return all.filter { $0.pathExtension.lowercased() == "md" && (try? $0.resourceValues(forKeys: [.isRegularFileKey]).isRegularFile) == true }
            .sorted { StyleName.of($0).localizedStandardCompare(StyleName.of($1)) == .orderedAscending }
    }

    /// 文件夹读不出来照实报（不当成没有这一种）
    private func file(named name: String) throws -> URL? {
        try entries().first { StyleName.same(StyleName.of($0), name) }
    }

    private func existing(_ name: String) throws -> URL {
        guard let url = try file(named: name) else { throw Rejection(status: 404, message: "没有叫「\(name)」的排版样式，可能在访达里改了名或删掉了") }
        return url
    }

    private func requireFree(_ name: String) throws {
        if try file(named: name) != nil { throw Rejection(status: 409, message: "已经有叫「\(name)」的排版样式了") }
    }

    private func url(for name: String) -> URL {
        folder.appending(path: name + ".md")
    }

    /// 用户在访达里把整个文件夹删了也照样建得出来；同名的已经在了不盖掉
    private func write(_ data: Data, as name: String) throws -> URL {
        try files.createDirectory(at: folder, withIntermediateDirectories: true)
        let url = url(for: name)
        try data.write(to: url, options: .withoutOverwriting)
        return url
    }

    /// 导入的文件：要写完整的路径，是 md、不太大、是 UTF-8 的字
    private static func readImport(_ path: String) throws(Rejection) -> Data {
        guard path.hasPrefix("/") else { throw .badRequest("path 要写完整的路径") }
        let url = URL(filePath: path)
        let shown = url.lastPathComponent
        guard ["md", "markdown"].contains(url.pathExtension.lowercased()) else { throw .badRequest("只能导入 md 文件，「\(shown)」不是") }
        let values = try? url.resourceValues(forKeys: [.isRegularFileKey, .fileSizeKey])
        guard values?.isRegularFile == true else { throw Rejection(status: 404, message: "找不到「\(shown)」，可能挪走或删掉了") }
        let megabytes = API.maxBytes / 1_000_000
        guard (values?.fileSize ?? 0) <= API.maxBytes else { throw .badRequest("「\(shown)」超过 \(megabytes) MB，不像一份排版样式") }
        guard let data = try? Data(contentsOf: url) else { throw .badRequest("「\(shown)」读不出来，可能没有权限") }
        guard String(data: data, encoding: .utf8) != nil else { throw .badRequest("「\(shown)」不是 UTF-8 编码的文字，打不开") }
        return data
    }
}
