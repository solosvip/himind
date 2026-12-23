import Foundation
import Shared

// 设置「统计」的「AI 处理」（统计页第 03 张）在核心库里能数的那几样，都不算废纸篓里的：
// 转文字的队伍里排着、在转、没转成的几个（只算转文字那一步，TranscribeRecords），有视频的收藏各在哪个文件夹、有哪几个视频
// （视频文字存在文件夹里，TranscriptTallies 照它去读），正文翻过的几条（items.lead_translated），废纸篓里的是哪几条（语义索引照它扣掉）。
struct ProcessingTallies {
    private let database: SQLite

    init(_ database: SQLite) { self.database = database }

    /// 排着和正在转文字的几个、转文字没成的几个
    func transcriptions() throws -> (waiting: Int, failed: Int) {
        let row = try database.rows("""
            SELECT SUM(state IN ('queued', 'running')), SUM(state = 'failed') FROM transcriptions JOIN items ON items.id = transcriptions.item
            WHERE items.trashed_at IS NULL AND step = 'speech'
            """).first
        return (Int(row?[0].integer ?? 0), Int(row?[1].integer ?? 0))
    }

    /// 有视频的收藏：文件夹（相对资料库）→ 这条里的视频地址（下载记录里的，和视频文字按同一个地址记）
    func videoFolders() throws -> [String: Set<String>] {
        var folders: [String: Set<String>] = [:]
        try database.each("""
            SELECT items.folder, files.url FROM files JOIN items ON items.id = files.item_id
            WHERE files.kind = 'video' AND items.trashed_at IS NULL
            UNION ALL
            -- 电脑上的视频不记在 files 表里：这一条的链接就是认它的地址（LocalFileRecord.address）
            SELECT folder, url FROM items WHERE source = 'video' AND trashed_at IS NULL
            """) { row in
            if let folder = row[0].text, let url = row[1].text { folders[folder, default: []].insert(url) }
        }
        return folders
    }

    /// 翻过的收藏几条：正文翻过的，加上 also 里（视频文字翻过的那几个文件夹）正文没翻过的
    func translated(also folders: Set<String>) throws -> Int {
        var count = Int(try database.rows("SELECT COUNT(*) FROM items WHERE trashed_at IS NULL AND lead_translated IS NOT NULL").first?[0].integer ?? 0)
        let all = Array(folders)
        for start in stride(from: 0, to: all.count, by: 500) {
            let some = all[start..<min(start + 500, all.count)]
            let marks = Array(repeating: "?", count: some.count).joined(separator: ", ")
            count += Int(try database.rows("""
                SELECT COUNT(*) FROM items WHERE trashed_at IS NULL AND lead_translated IS NULL AND folder IN (\(marks))
                """, some.map { .text($0) }).first?[0].integer ?? 0)
        }
        return count
    }

    /// 废纸篓里的几条的编号
    func trashed() throws -> Set<Int64> {
        Set(try database.rows("SELECT id FROM items WHERE trashed_at IS NOT NULL").compactMap { $0[0].integer })
    }
}
