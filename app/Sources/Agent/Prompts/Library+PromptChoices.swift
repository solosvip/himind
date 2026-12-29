import Foundation
import Shared
import Synchronization

// 「更换图片」在资料库这一头（提示词第 13 张）：列出一条提示词能换成哪几张，换上其中一张。
// 能换的是它原来那条收藏里、已经在电脑上的：拼图切开的每一格单独列，视频提示词连视频也列。
// 换上的算用户自己定的，重新整理、配图（PromptMatcher）都不再动它。库里怎么换、怎么撤在 PromptChanges，文件怎么拷在 Library+PromptFiles。
extension Library {
    /// 收藏里的一张图、一段视频
    private struct Shot: Sendable {
        /// 换上它要放哪几样；认它照头一样的地址
        let media: [PromptRecords.Medium]
        let film: Bool
        /// 视频没有封面
        let bare: Bool
        /// 拿哪个文件给用户看（视频是封面，没有封面的是它自己），窗口从哪读
        let file: URL
        let src: String

        var url: String { media[0].url }
    }

    /// 长图要整张解开看哪儿是缝，很占内存：同时只看这么几张
    private static let looking = Gate(4)

    func pictureChoices(_ id: Int64) async throws -> PromptAPI.Pictures {
        let (kind, shots, missing) = try promptShots(id), now = Self.leading(try database.prompts.media(of: id), kind)
        let found = await withTaskGroup(of: (Int, [PromptAPI.Choice]).self) { group in
            for (index, shot) in shots.enumerated() {
                group.addTask { (index, await Self.looking.run { await Self.choices(shot, now: now) }) }
            }
            return await group.reduce(into: [Int: [PromptAPI.Choice]]()) { $0[$1.0] = $1.1 }
        }
        return .init(choices: shots.indices.flatMap { found[$0] ?? [] }, missing: missing > 0 ? missing : nil)
    }

    /// 换上一张。拷好了、写好了才回：窗口一听见就能画
    func swapPicture(_ ask: PromptAPI.Swap) async throws -> Undoable<MarkAPI.Marked> {
        guard let shot = try promptShots(ask.id).shots.first(where: { $0.url == ask.url }) else {
            throw Rejection.badRequest("原收藏中没有这张图，或者还没有下载")
        }
        var picked = shot.media
        if let asked = ask.tile {
            guard !shot.film, let tile = await Self.tiles(shot.file).first(where: { PromptAPI.Tile($0) == asked }) else {
                throw Rejection.badRequest("这张图上没有这一格")
            }
            picked.insert(.init(role: .image, url: shot.url, tile: tile), at: 0)
        }
        let step = try database.together { try database.prompts.swap(ask.id, to: picked) }
        guard let step, case .pictured(_, let was, _) = step else { return .init(.init(changed: []), undo: nil) }
        dropPromptFiles(was, of: ask.id)
        await showPictures([ask.id])
        return .init(.init(changed: [ask.id]), undo: undoLog.record(.prompt(step)))
    }

    /// 换了图的几条：文件拷好、提示词.md 写好，再跟窗口说
    func showPictures(_ ids: [Int64]) async {
        await fillPrompts(ids)
        changes.recordPrompts(ids)
    }

    /// 照原文的先后；missing 是另有几张不在电脑上。原来那条收藏彻底删除了的，没有图可以换
    private func promptShots(_ id: Int64) throws -> (kind: PromptAPI.Kind, shots: [Shot], missing: Int) {
        guard let row = try database.prompts.row(id) else { throw Rejection(status: 404, message: "找不到这条提示词，可能已被删除") }
        guard let item = row.item else { throw Rejection(status: 409, message: "原收藏已删除，没有可更换的图片") }
        let files = try promptFiles(of: item)
        let stored = Dictionary(try database.downloads.files(of: item).map { ($0.name, $0.updatedAt) }, uniquingKeysWith: { a, _ in a })
        func shown(_ file: PromptText.Medium.File?) -> (file: URL, src: String)? {
            guard let file, let here = files[file.url], FileManager.default.fileExists(atPath: here.path) else { return nil }
            // 拖进来的那一张没有下载记录
            guard let updated = stored[here.lastPathComponent] else { return (here, ListImage.local(item: item).string) }
            return updated.flatMap { ListImage(path: "/item/\(item)/\(here.lastPathComponent)", version: ItemPreviews.originalVersion($0)) }
                .map { (here, $0.string) }
        }
        var shots: [Shot] = [], missing = 0, known: Set<String> = []
        for medium in try promptSource(item).text.media where medium.kind == .image || row.kind != .image {
            let media = medium.placed
            guard let first = media.first, known.insert(first.url).inserted else { continue }
            let cover = shown(medium.cover)
            guard let (file, src) = cover ?? shown(medium.file) else {
                missing += 1
                continue
            }
            shots.append(.init(media: media, film: medium.kind == .video, bare: medium.kind == .video && cover == nil, file: file, src: src))
        }
        return (row.kind, shots, missing)
    }

    /// 墙上露着的是哪一样，和窗口认的一样：图片提示词是头一张图；视频、前端的是头一段在电脑上的视频，没有视频的才看图
    private static func leading(_ media: [PromptRecords.Medium], _ kind: PromptAPI.Kind) -> PromptRecords.Medium? {
        let film = media.first { $0.role == .video && $0.file != nil } ?? media.first { [.video, .cover].contains($0.role) }
        let image = media.first { $0.role == .image }
        return kind == .image ? image ?? film : film ?? image
    }

    // MARK: - 看图：都在资料库外面算，不让别的事停着等

    /// 拼图先一格格列，再是整张；读不出来的不列
    private static func choices(_ shot: Shot, now: PromptRecords.Medium?) async -> [PromptAPI.Choice] {
        guard let size = await size(shot.file, film: shot.film) else {
            AgentLog.write("更换图片：\(shot.file.lastPathComponent) 读不出来，不列")
            return []
        }
        let tiles = shot.film ? [] : await tiles(shot.file)
        return (tiles.map(Optional.some) + [nil]).map { tile in
            .init(url: shot.url, tile: tile.map(PromptAPI.Tile.init), film: shot.film ? true : nil, bare: shot.bare ? true : nil, src: shot.src,
                  width: size.width, height: size.height, current: now?.url == shot.url && now?.tile == tile ? true : nil)
        }
    }

    /// 视频没有封面的，给用户看的是视频自己
    private static func size(_ file: URL, film: Bool) async -> (width: Int, height: Int)? {
        if let size = try? ImageCoder.uprightSize(ImageCoder.source(file)) { return size }
        guard film, let reading = try? await VideoFileReader().read(file), let width = reading.width, let height = reading.height else { return nil }
        return (width, height)
    }

    /// 看过的图切成哪几格，几百张够用，多了从头记起：再打开、点一格换上，都不用重看一遍
    private static let cuts = Mutex<[String: [PictureTiles.Tile]]>([:])

    private static func tiles(_ file: URL) async -> [PictureTiles.Tile] {
        // 换了文件的要重看：照多大、什么时候改的认
        let facts = try? FileManager.default.attributesOfItem(atPath: file.path)
        let key = "\(file.path) \((facts?[.size] as? Int) ?? 0) \((facts?[.modificationDate] as? Date)?.timeIntervalSince1970 ?? 0)"
        if let known = cuts.withLock({ $0[key] }) { return known }
        guard let tiles = (try? PictureTiles.read(file))?.tiles else { return [] }
        cuts.withLock { kept in
            if kept.count >= 500 { kept.removeAll() }
            kept[key] = tiles
        }
        return tiles
    }
}

extension PromptText.Medium {
    /// 放进一条提示词里是哪几样：图就是它自己；视频后面跟着封面，不存进资料库的（YouTube）只有封面
    var placed: [PromptRecords.Medium] {
        let own: [PromptRecords.Medium] = switch (kind, file) {
        case (.image, let file?): [.init(role: .image, url: file.url)]
        case (.video, let file?) where file.path != nil: [.init(role: .video, url: file.url)]
        default: []
        }
        return own + (cover.map { [.init(role: .cover, url: $0.url)] } ?? [])
    }
}

extension PromptAPI.Tile {
    init(_ tile: PictureTiles.Tile) { self.init(x: tile.x, y: tile.y, width: tile.width, height: tile.height) }
}
