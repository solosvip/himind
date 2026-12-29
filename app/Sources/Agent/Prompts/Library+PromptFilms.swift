import Foundation
import Shared

// 整理的时候原文只有封面、后来重新抓取才有视频的（提示词第 17 张）：同一张封面的那一段，自己排到提示词的封面前面，叫它去下，不用再整理一遍。
extension Library {
    /// 用户自己挑过图的不动
    func bringPromptFilms(of item: Int64) throws {
        let rows = try database.prompts.rows(of: item).filter { !$0.edited.contains(.picture) }
        guard !rows.isEmpty else { return }
        let films = try promptSource(item).text.media.compactMap { one -> (cover: String, film: String)? in
            guard one.kind == .video, let film = one.file, film.path != nil, let cover = one.cover else { return nil }
            return (cover.url, film.url)
        }
        var brought: Set<String> = [], changed: [Int64] = []
        for row in rows {
            var media = try database.prompts.media(of: row.id)
            for (cover, film) in films where !media.contains(where: { $0.url == film }) {
                guard let at = media.firstIndex(where: { $0.role == .cover && $0.url == cover }) else { continue }
                media.insert(.init(role: .video, url: film), at: at)
                brought.insert(film)
            }
            if try database.prompts.bring(media, to: row.id) { changed.append(row.id) }
        }
        guard !changed.isEmpty else { return }
        for file in try database.downloads.names(of: item, urls: brought) {
            _ = try countingBackfill { try database.singles.queue(.init(ids: [item], file: file), slowly: false, at: now()) }
        }
        relinkContents(item: item)
        changes.recordPrompts(changed)
        promptBell.ring()
    }
}

extension DownloadRecords {
    /// 这几个地址在这条收藏里叫什么
    func names(of item: Int64, urls: Set<String>) throws -> [String] {
        try urls.sorted().compactMap { try database.rows("SELECT name FROM files WHERE item_id = ? AND url = ?", [.integer(item), .text($0)]).first?[0].text }
    }
}

extension PromptRecords {
    /// 添上原来没有的几样，整理时说的那份也添上：重新配图时不会又拿掉。没有要添的回 false
    func bring(_ media: [Medium], to id: Int64) throws -> Bool {
        guard try change(media, of: id) != nil else { return false }
        let new = media.filter { $0.role == .video }.map { Said(role: $0.role, url: $0.url) }, said = try said(of: id)
        try database.execute("UPDATE prompts SET said = ? WHERE id = ?", [.text(try Self.encoded(new.filter { !said.contains($0) } + said)), .integer(id)])
        return true
    }
}
