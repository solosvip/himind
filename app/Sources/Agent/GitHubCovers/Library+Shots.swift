import Foundation

// 从仓库里找来的封面，资料库这边的几步（GitHub这条线第 18 张；去找的是 ShotFinder）：
// 项目自己传的 → 说明书里的 → 仓库里找来的 → 都没有画星图。找来的算项目原来的封面，能从「默认封面」换回来。
// 找过没找到的记着是哪天找的，过一阵再找：项目后来可能放上截图了。
extension Library {
    struct Shotless: Sendable {
        let item: Int64
        let sourceId: String
        let link: GitHubLink
    }

    /// 墙上还画着星图、这一阵没找过的，新存的先找；说明书还没取来的先等等
    func nextShotless(before time: Date, skipping: Set<Int64>) throws -> Shotless? {
        for row in try database.previews.coverless(of: .github) where !skipping.contains(row.id) {
            let looked = ProjectCover.look(in: root.appending(path: row.folder, directoryHint: .isDirectory))?.at ?? .distantPast
            guard looked < time, let link = GitHubLink(row.url) else { continue }
            return Shotless(item: row.id, sourceId: row.sourceId, link: link)
        }
        return nil
    }

    /// 找到了，换上。找的这一会儿已经有封面了的不动
    func wearShot(_ address: String, item: Int64, picture: ImageCoder.Encoded, quality: Int) throws {
        let place = try coverPlace(item)
        guard place.natural == nil, ProjectCover.address(in: place.home) == nil else { return try noShot(item) }
        try ProjectCover.note(.init(at: now(), found: address), in: place.home)
        try putOn(address, item: item, in: place, picture: picture, quality: quality)
    }

    /// 这回没找到能用的
    func noShot(_ item: Int64) throws {
        guard let folder = try database.folder(of: item) else { return }
        try ProjectCover.note(.init(at: now(), found: nil), in: root.appending(path: folder, directoryHint: .isDirectory))
    }
}
