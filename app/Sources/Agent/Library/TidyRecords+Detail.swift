import Foundation
import Shared

// 详情里「从备份恢复」要的那份（备份整理第 10 张，Shared 的 ItemDetail.Backup）：这条收藏只在备份里的图片、视频（和网页原版里的几样），定没定恢复、没成的原因。
// 照 backup_differences 现查，不另记：用户在 himind 里删了的（gone）、本机丢了坏了的（missing、damaged）；彻底删除的整条（purged）详情打不开，不算；
// 已经开始从备份删除的取不回来了，不算。一张图在对话里出现两次有两个名字（TidyRecords.spot），照原地址把这条收藏里同一张的名字都列上。
extension TidyRecords {
    func detail(folder: String, item: Int64) throws -> ItemDetail.Backup? {
        let rows = try database.rows("""
            SELECT d.file, d.kind, d.decision, d.problem,
              (SELECT group_concat(name, char(10)) FROM files
                WHERE item_id = ?1 AND d.url != '' AND files.url = d.url AND (kind = 'video') = (substr(d.file, 1, 3) = '视频/')),
              (SELECT group_concat(destination, char(10)) FROM backup_places WHERE difference = d.id AND bad = 0)
            FROM backup_differences AS d
            WHERE d.folder = ?2 AND d.kind IN ('gone', 'missing', 'damaged')
              AND NOT EXISTS (SELECT 1 FROM backup_places WHERE difference = d.id AND erasing = 1)
            ORDER BY d.id
            """, [.integer(item), .text(folder)])
        var kinds: Set<TidyAPI.Kind> = [], images: [String] = [], videos: [String] = [], pages: [String] = [], places: Set<String> = []
        var anywhere = false, decided = 0, problem: String?
        // 拖进来的原件不在 图片/、视频/ 里，另认
        let dragged = try LocalFileRecords(database).path(of: item)?.name
        var original = false, damaged = false
        for row in rows {
            guard let file = row[0].text, let kind = row[1].text else { continue }
            kinds.insert(kind == "gone" ? .only : .broken)
            if row[2].text == TidyAPI.Choice.restore.rawValue {
                decided += 1
                if problem == nil { problem = row[3].text }
            }
            let at = row[5].text?.split(separator: "\n").map(String.init) ?? []
            if at.isEmpty { anywhere = true } else { places.formUnion(at) }
            if file.hasPrefix(PagePack.folder + "/") {
                pages.append(String(file.dropFirst(PagePack.folder.count + 1)))
                continue
            }
            if file == dragged {
                original = true
                damaged = kind == "damaged"
                continue
            }
            let video = file.hasPrefix("视频/")
            guard video || file.hasPrefix("图片/") else { continue }
            let names = [String(file.dropFirst(3))] + (row[4].text?.split(separator: "\n").map(String.init) ?? [])
            for name in names {
                if video, !videos.contains(name) { videos.append(name) }
                if !video, !images.contains(name) { images.append(name) }
            }
        }
        guard !images.isEmpty || !videos.isEmpty || !pages.isEmpty || original else { return nil }
        let restoring = decided == rows.count
        return ItemDetail.Backup(folder: folder, kinds: TidyAPI.Kind.allCases.filter(kinds.contains), images: images, videos: videos,
                                 places: anywhere ? [] : places.sorted(), restoring: restoring, problem: restoring ? problem : nil,
                                 pages: pages.isEmpty ? nil : pages, original: original ? true : nil, damaged: damaged ? true : nil)
    }

    /// 这几个文件夹现在是哪几条收藏（整理备份里定了、没做成时推送「这条变了」，开着的详情跟着换）
    func items(folders: [String]) throws -> [Int64] {
        guard !folders.isEmpty, let list = String(data: try JSONEncoder().encode(folders), encoding: .utf8) else { return [] }
        return try database.rows("SELECT id FROM items WHERE folder IN (SELECT value FROM json_each(?))", [.text(list)]).compactMap { $0[0].integer }
    }

    /// 这几处差异是哪几条收藏的
    func items(differences: [Int64]) throws -> [Int64] {
        guard !differences.isEmpty, let list = String(data: try JSONEncoder().encode(differences), encoding: .utf8) else { return [] }
        return try database.rows("""
            SELECT DISTINCT items.id FROM backup_differences AS d JOIN items ON items.folder = d.folder WHERE d.id IN (SELECT value FROM json_each(?))
            """, [.text(list)]).compactMap { $0[0].integer }
    }
}
