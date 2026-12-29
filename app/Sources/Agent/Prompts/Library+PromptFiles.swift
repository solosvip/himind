import Foundation
import Shared

// 一条提示词在资料库里的文件夹：提示词/<发布日期 题目>/，里面是它的图、视频（另拷一份，同一块盘上不另占地方）和读得懂的 提示词.md。
// 名字定了就不改：以后改题目、换分类，交给过 AI 的路径照样有效。
extension Library {
    static let promptFile = "提示词.md"

    func promptFolder(_ name: String) -> URL { folder(.prompts).appending(path: name, directoryHint: .isDirectory) }

    func newPromptFolder(_ title: String, _ published: Date?) throws -> String {
        let name = FolderName.title(published: published ?? now(), text: title, fallback: "提示词", timeZone: timeZone)
        return try FolderName.unique(name) { name in
            if FileManager.default.fileExists(atPath: promptFolder(name).path) { return true }
            return try database.prompts.folderTaken(name)
        }
    }

    /// 这条收藏刚圈出来的：建好文件夹，图和视频在的都拷进来
    func fillPrompts(of item: Int64) async { await fillPrompts((try? database.prompts.rows(of: item).map(\.id)) ?? []) }
    func fillPrompts(_ ids: [Int64]) async {
        var places = Places()
        for id in ids { await fill(id, &places) }
    }

    /// 后来才下好的、上回拷到一半停了的，补上，跟窗口说一声
    func fillArrivedPrompts() async {
        var places = Places()
        for id in (try? database.prompts.arrived()) ?? [] where await fill(id, &places) { changes.recordPrompts([id]) }
    }

    /// 每条收藏的文件各在哪。一篇里有几十上百条的，只找一回：找一回要把整篇原文读一遍
    private typealias Places = [Int64: [String: URL]]

    /// 回有没有补上文件。没拷成的下回开后台再来
    @discardableResult
    private func fill(_ id: Int64, _ places: inout Places) async -> Bool {
        do { return try await fillPrompt(id, &places) } catch {
            AgentLog.write("提示词：第 \(id) 条的文件没放好：\(error)")
            return false
        }
    }

    private func fillPrompt(_ id: Int64, _ places: inout Places) async throws -> Bool {
        guard let row = try database.prompts.row(id) else { return false }
        let folder = promptFolder(row.folder)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let media = try database.prompts.media(of: id)
        var placed = false
        if let item = row.item, media.contains(where: { $0.file == nil }) {
            let here = try places[item] ?? promptFiles(of: item)
            places[item] = here
            for medium in media where medium.file == nil {
                guard let file = here[medium.url], FileManager.default.fileExists(atPath: file.path) else { continue }
                // 先拷成临时的名字：切、量的这会儿，用户可能又换了一张
                let copy = folder.appending(path: ".拷贝中-\(UUID().uuidString).\(medium.tile == nil ? file.pathExtension : "webp")")
                defer { try? FileManager.default.removeItem(at: copy) }
                if let tile = medium.tile { try await Self.cut(tile, of: file, to: copy) } else { try FileManager.default.copyItem(at: file, to: copy) }
                if try keepCopy(copy, await Self.measured(copy, medium), of: id, in: folder) { placed = true }
            }
        }
        try writePromptFile(id)
        return placed
    }

    /// 拷好、量好的一份：照现在的名单起名字、记进库里，中间不停。这会儿已经不要它了（又换了一张、整条删了）的回 false
    private func keepCopy(_ copy: URL, _ medium: PromptRecords.Medium, of id: Int64, in folder: URL) throws -> Bool {
        let media = try database.prompts.media(of: id)
        guard let at = media.firstIndex(where: { $0.key == medium.key && $0.role == medium.role && $0.file == nil }) else { return false }
        var one = medium
        one.file = Self.mediaName(media[...at].count { $0.role == one.role }, one.role, copy.pathExtension, not: Set(media.compactMap(\.file)))
        try Self.place(copy, at: folder.appending(path: one.file!), moving: true)
        try database.prompts.setFile(one, of: id)
        return true
    }

    /// 拿掉了的一条：它的文件夹和缓存里的小图
    func removePromptFiles(_ row: PromptRecords.Row) {
        for folder in [promptFolder(row.folder), promptPictures(row.id)] { try? FileManager.default.removeItem(at: folder) }
    }

    /// 换下来的几样：文件夹里的，和缓存里它们的小图、画面。还用着的不动
    func dropPromptFiles(_ had: [PromptRecords.Medium], of id: Int64) {
        guard !had.isEmpty, let row = try? database.prompts.row(id), let now = try? database.prompts.media(of: id) else { return }
        let used = Set(now.compactMap(\.file)), versions = Set(now.map(\.version)), cache = promptPictures(id)
        for file in Set(had.compactMap(\.file)).subtracting(used) { try? FileManager.default.removeItem(at: promptFolder(row.folder).appending(path: file)) }
        for name in (try? FileManager.default.contentsOfDirectory(atPath: cache.path)) ?? [] where !versions.contains(where: name.hasPrefix) {
            try? FileManager.default.removeItem(at: cache.appending(path: name))
        }
    }

    /// 拼图里的一格存成单独的一张，原来多清楚就多清楚
    private static func cut(_ tile: PictureTiles.Tile, of file: URL, to target: URL) async throws {
        for part in try PictureTiles.cut([tile], from: file) { try ImageCoder.encode(part, quality: 92).write(to: target, options: .atomic) }
    }

    /// 图 1.webp、视频 1.mp4、封面 1.webp、参考图 1.webp
    private static func mediaName(_ n: Int, _ role: PromptAPI.Medium.Role, _ ending: String, not used: Set<String>) -> String {
        let label = switch role {
        case .image: "图"
        case .video: "视频"
        case .cover: "封面"
        case .reference: "参考图"
        }
        var n = n
        while used.contains("\(label) \(n).\(ending)") { n += 1 }
        return "\(label) \(n).\(ending)"
    }

    /// 这条收藏里已经在电脑上的文件：下载地址 → 在哪
    func promptFiles(of item: Int64) throws -> [String: URL] {
        guard let relative = try database.folder(of: item) else { return [:] }
        let folder = root.appending(path: relative, directoryHint: .isDirectory)
        var files = Dictionary(try database.downloads.completed(of: item).map { ($0.file.url, Self.mediaFile($0.file.name, kind: $0.file.kind, in: folder)) },
                               uniquingKeysWith: { a, _ in a })
        // 拖进来的图、视频没有下载记录，文件就是它自己。只有这种才去读原文：整篇重排一遍很慢
        if try database.detailItem(item).flatMap({ source($0.source) })?.local == true, let own = try? ownFile(original(item)), let path = own.file.path {
            files[own.file.url] = folder.appending(path: path)
        }
        return files
    }

    /// 转正以后的宽高；视频多长；效果图自己带的白边裁掉以后剩哪一块（封面、参考图不裁）。量不出来的空着，不挡着存
    private static func measured(_ file: URL, _ medium: PromptRecords.Medium) async -> PromptRecords.Medium {
        var one = medium
        if medium.role == .video {
            let reading = try? await VideoFileReader().read(file)
            (one.width, one.height, one.seconds) = (reading?.width, reading?.height, reading?.seconds)
        } else {
            let size = try? ImageCoder.uprightSize(ImageCoder.source(file))
            (one.width, one.height) = (size?.width, size?.height)
            if medium.role == .image { one.crop = (try? WhiteMargin.crop(of: file)) ?? nil }
        }
        return one
    }

    // MARK: - 提示词.md

    /// 给人和 AI 读的那份，改了什么照库里的重写
    func writePromptFile(_ id: Int64) throws {
        let prompts = database.prompts
        guard let one = try prompts.list(only: [id]).first,
              let category = try prompts.categories().first(where: { $0.id == one.category }) else { return }
        let page = Self.promptText(one, category: category, steps: try prompts.titles(one.steps ?? []), timeZone: timeZone)
        try Data(page.utf8).write(to: promptFolder(one.folder).appending(path: Self.promptFile), options: .atomic)
    }

    static func promptText(_ one: PromptAPI.Prompt, category: PromptAPI.Category, steps: [String] = [], timeZone: TimeZone) -> String {
        var lines = ["---", "题目: \(FrontMatter.quoted(one.title))", "分类: \(FrontMatter.quoted(one.kind.name + " / " + category.name))"]
        if let model = one.model { lines.append("模型: \(FrontMatter.quoted(model))") }
        if !one.author.isEmpty { lines.append("作者: \(FrontMatter.quoted(one.author + (one.handle.map { "（@\($0)）" } ?? "")))") }
        if one.url.hasPrefix("http") { lines.append("链接: \(one.url)") }
        if let published = one.published { lines.append("发布: \(LocalTime.minute(published, timeZone))") }
        lines += ["保存: \(LocalTime.minute(one.saved, timeZone))", "---", "", "# \(HTMLToMarkdown.escaped(one.title))", ""]
        if let line = one.line { lines += [HTMLToMarkdown.escaped(line), ""] }
        if !steps.isEmpty { lines += ["先做：" + steps.map(HTMLToMarkdown.escaped).joined(separator: "、"), ""] }
        lines += fenced(one.text)
        if let translation = one.chinese?.text ?? one.translation { lines += ["", "## 译文", ""] + fenced(translation) }
        func pictures(_ roles: [PromptAPI.Medium.Role]) -> [String] { one.media.filter { roles.contains($0.role) }.compactMap(\.file).map { "![](<\($0)>)" } }
        let made = pictures([.image, .video, .cover]), inputs = pictures([.reference])
        if !made.isEmpty { lines += ["", "## 效果", ""] + made }
        if !inputs.isEmpty { lines += ["", "## 参考图", ""] + inputs }
        return lines.joined(separator: "\n") + "\n"
    }

    /// 原文放在代码框里，一个记号都不会被排掉；原文自己带着反引号的，框多打几个
    static func fenced(_ text: String) -> [String] {
        let longest = text.matches(of: /`+/).map(\.output.count).max() ?? 0
        let mark = String(repeating: "`", count: max(3, longest + 1))
        return [mark] + text.components(separatedBy: "\n") + [mark]
    }
}

extension PromptAPI.Kind {
    var name: String {
        switch self {
        case .image: "图片"
        case .video: "视频"
        case .web: "前端"
        case .text: "文字"
        }
    }
}
