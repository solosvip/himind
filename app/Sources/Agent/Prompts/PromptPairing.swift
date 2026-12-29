import CoreGraphics
import Foundation
import Shared

/// 配一篇（提示词第 12 张）：图一张张看是不是拼的、有没有重样的，叫看图模型量每条和每张多像，照 PromptMatch 配好，换成要存的样子。只算，不碰资料库。
struct PromptPairing: Sendable {
    typealias Cell = PromptMatch.Cell

    /// 一篇最多看这么多张（拼图一格算一张），排在后面的不看
    private static let most = 240
    /// 大半是一个颜色、又认出这么多字的，是截下来的一页字
    private static let wordy = 80
    /// 太长的提示词只拿前面这些字去比
    private static let characters = 3000

    /// 拿来配的一张：图，或者没人要的视频（拿封面当图）
    private struct Shown {
        let medium: PromptText.Medium
        /// 在电脑上的那个文件；视频没有封面的是 nil
        let file: URL?
        let reading: PictureTiles.Reading?
    }

    private let scene: Library.PromptScene
    /// 要配的那几条，用户自己挑过图的也在里面
    private let prompts: [Library.PromptScene.One]

    init(_ scene: Library.PromptScene) {
        self.scene = scene
        prompts = scene.prompts.filter { !$0.filmed }
    }

    /// eyes 不写是没有看图模型：只照先后配，上回看着图配好的不动。
    /// 回每条放哪几样；whole 是不用再配了：看着图配的，或者没有什么可配
    func pair(_ eyes: (any PictureEyes)?) async throws -> (media: [Int64: [PromptRecords.Medium]], whole: Bool) {
        let shown = prompts.isEmpty ? [] : look()
        guard !shown.isEmpty, prompts.contains(where: { !$0.fixed }) else { return ([:], true) }
        var match = self.match(shown)
        if let eyes { match.likes = try await likes(match, shown, eyes) }
        let known = Set(shown.filter { $0.medium.kind == .image }.compactMap { $0.medium.file?.url })
        var media: [Int64: [PromptRecords.Medium]] = [:]
        for (one, cells) in zip(prompts, match.chosen()) where !one.fixed {
            if eyes == nil, one.media.map({ PromptRecords.Said(role: $0.role, url: $0.url) }) != one.said { continue }
            // 不在电脑上的图、参考图照模型说的跟在后面
            let rest = one.said.filter { $0.role != .image || !known.contains($0.url) }
            media[one.id] = cells.flatMap { Self.media($0, shown[$0.picture]) } + rest.map { .init(role: $0.role, url: $0.url) }
        }
        return (media, eyes != nil)
    }

    // MARK: - 图

    private func look() -> [Shown] {
        let claimed = Set(scene.prompts.flatMap(\.said).filter { [.video, .cover].contains($0.role) }.map(\.url))
        let lacking = prompts.contains(where: \.film)
        return scene.text.media.compactMap { medium in
            switch medium.kind {
            case .image:
                guard let file = medium.file.flatMap({ scene.files[$0.url] }) else { return nil }
                do { return Shown(medium: medium, file: file, reading: try PictureTiles.read(file)) } catch {
                    AgentLog.write("提示词配图：\(file.lastPathComponent) 读不出来，这张不看：\(error)")
                    return nil
                }
            case .video:
                let addresses = [medium.file?.url, medium.cover?.url].compactMap { $0 }
                guard lacking, !addresses.contains(where: claimed.contains), medium.file?.path != nil || medium.cover != nil else { return nil }
                return Shown(medium: medium, file: medium.cover.flatMap { scene.files[$0.url] }, reading: nil)
            }
        }
    }

    private static func media(_ cell: Cell, _ shown: Shown) -> [PromptRecords.Medium] {
        let medium = shown.medium
        guard medium.kind == .video else {
            return medium.file.map { [.init(role: .image, url: $0.url, tile: cell.tile.flatMap { shown.reading?.tiles[$0] })] } ?? []
        }
        // 不存进资料库的（YouTube）只有封面
        return (medium.file?.path == nil ? [] : [.init(role: .video, url: medium.file!.url)]) + (medium.cover.map { [.init(role: .cover, url: $0.url)] } ?? [])
    }

    private func match(_ shown: [Shown]) -> PromptMatch {
        let heads = scene.text.heads(of: prompts.map(\.text)), places = Dictionary(uniqueKeysWithValues: shown.enumerated().compactMap { index, one in
            one.medium.kind == .image ? one.medium.file.map { ($0.url, index) } : nil
        })
        func pictures(_ one: Library.PromptScene.One, _ role: PromptAPI.Medium.Role) -> [Int] {
            one.said.filter { $0.role == role }.compactMap { places[$0.url] }
        }
        var match = PromptMatch(prompts: zip(prompts, heads).map { one, row in
            .init(row: row, said: pictures(one, .image), inputs: pictures(one, .reference), film: one.film,
                  sheet: !one.film && PromptMatch.Prompt.wantsSheet(one.text), fixed: one.fixed)
        }, pictures: shown.map { one in
            let words = one.medium.file.flatMap { scene.words[$0.url] } ?? 0
            return .init(row: scene.text.row(of: one.medium), tiles: one.reading?.tiles.count ?? 0, film: one.medium.kind == .video,
                         page: one.reading?.plain == true && words >= Self.wordy)
        })
        match.twins = Self.twins(shown)
        for one in prompts where one.fixed {
            for medium in one.media where medium.role == .image {
                guard let index = places[medium.url] else { continue }
                match.taken.insert(Cell(picture: index, tile: medium.tile.flatMap { shown[index].reading?.tiles.firstIndex(of: $0) }))
            }
        }
        return match
    }

    /// 同一张图出现了几回的：单独一张的算正主，拼图里的那一格跟着它
    private static func twins(_ shown: [Shown]) -> [Cell: Cell] {
        var singles: [(Cell, PictureLook)] = [], tiles: [(Cell, PictureLook)] = [], sheets: [(Cell, PictureLook)] = []
        for (index, one) in shown.enumerated() {
            guard let reading = one.reading else { continue }
            if reading.tiles.isEmpty { singles.append((Cell(picture: index), reading.look)) } else { sheets.append((Cell(picture: index), reading.look)) }
            tiles += reading.looks.enumerated().map { (Cell(picture: index, tile: $0), $1) }
        }
        var firsts: [(cell: Cell, look: PictureLook)] = [], twins: [Cell: Cell] = [:]
        for (cell, look) in singles + tiles + sheets {
            if let same = firsts.first(where: { $0.look.same(as: look) }) { twins[cell] = same.cell } else { firsts.append((cell, look)) }
        }
        return twins
    }

    // MARK: - 看图

    /// 每条提示词和每张图多像
    private func likes(_ match: PromptMatch, _ shown: [Shown], _ eyes: any PictureEyes) async throws -> [[Cell: Float]] {
        let copies = Scratch.path("配图")
        try FileManager.default.createDirectory(at: copies, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: copies) }
        let files = try Self.files(match.cells.prefix(Self.most), shown, copies), asked = prompts.indices.filter { !prompts[$0].fixed }
        guard !files.isEmpty else { return [[Cell: Float]](repeating: [:], count: prompts.count) }
        let seen = try await eyes.vectors(asked.map { String(prompts[$0].text.prefix(Self.characters)) }, files.map(\.file))
        var likes = [[Cell: Float]](repeating: [:], count: prompts.count)
        for (prompt, words) in zip(asked, seen.texts) {
            for ((cell, _), picture) in zip(files, seen.pictures) { likes[prompt][cell] = picture.map { Likeness.between(words, $0) } }
        }
        return likes
    }

    /// 交给模型看的文件：整张的就是原图（它读不了的另转一份），一格的切出来
    private static func files(_ cells: some Sequence<Cell>, _ shown: [Shown], _ copies: URL) throws -> [(cell: Cell, file: URL)] {
        var files: [(cell: Cell, file: URL)] = []
        for (index, cells) in Dictionary(grouping: cells, by: \.picture).sorted(by: { $0.key < $1.key }) {
            try Task.checkCancellation()
            guard let file = shown[index].file else { continue }
            if cells.contains(where: { $0.tile == nil }) {
                files.append((Cell(picture: index), MediaVectors.readable([file], copies: copies.appending(path: String(index)))[0]))
            }
            let wanted = cells.filter { $0.tile != nil }, tiles = wanted.compactMap { shown[index].reading?.tiles[$0.tile!] }
            guard !tiles.isEmpty else { continue }
            for (cell, part) in zip(wanted, try PictureTiles.cut(tiles, from: file)) {
                let copy = copies.appending(path: "\(index)-\(cell.tile!).jpg")
                try ImageCoder.modelCopy(part, to: copy)
                files.append((cell, copy))
            }
        }
        return files
    }
}
