import Foundation
import Shared

// 图片照画面自动归类，资料库这边的几步（图片页第 02 张；怎么比在 PhotoMatch，什么时候做在 PhotoFiler）：
// - 判哪些：还尚未归类、不在废纸篓里、画面已经算好（语义索引里有）的图片，以前存的也判——全在本机算，什么都不发出去、不花钱。
// - 分类改了名字、说明，多了、少了一个，还尚未归类的照新的再判一回；已经放进分类的不动，用户从里面移出去过的不放回（FilingRecords）。
// - 记法和 AI 自动放分类一样：有把握的放进去、记成 AI 放的，拿不准的在详情里写「可能是」。
// 开关在设置「AI 功能」，默认开着；没开语义搜索时没有算好的画面，也就不归。
extension Library {
    private static let photoFilingKey = "photo_filing"
    /// 记在判断里的「谁判的」
    static let photoJudge = "本机看图模型"

    /// 没有这一行的当开着
    func photoFiling() throws -> Bool { try database.setting(Self.photoFilingKey) != "0" }

    func setPhotoFiling(_ on: Bool) throws {
        try database.setSetting(Self.photoFilingKey, on ? "1" : "0")
        if on { photoBell.ring() }
    }

    /// 要判的一批：照哪几个分类、每张图算好的画面（动图有好几帧）
    struct PhotoWork: Sendable {
        let match: PhotoMatch
        let photos: [(item: Int64, vectors: [[Float]])]
    }

    /// 下一批，后存的在前；关着、没得比、都判过了是 nil
    func nextPhotos(most: Int) throws -> PhotoWork? {
        guard try photoFiling() else { return nil }
        let match = PhotoMatch(try database.categories.all().filter { $0.source == Source.image.id })
        guard match.comparable else { return nil }
        let waiting = try database.categories.filing.unjudgedPhotos(by: Self.photoJudge, stamp: match.stamp)
        guard !waiting.isEmpty else { return nil }
        let seen = try semanticIndex.mediaItems(comments: false).values.reduce(into: Set<Int64>()) { $0.formUnion($1) }
        let photos = try Array(waiting.lazy.filter(seen.contains).prefix(most)).map { item -> (item: Int64, vectors: [[Float]]) in
            let shown = try semanticIndex.passages(of: item).filter { $0.text.hasPrefix(Self.mediaMark) }
            return (item: item, vectors: shown.compactMap(\.vector).map(SemanticIndex.decode))
        }
        return photos.isEmpty ? nil : PhotoWork(match: match, photos: photos)
    }

    /// 判完了：每张图放进每个分类有几成把握。判的那会儿分类又改了的，这一批不记，照新的重来
    func settlePhotos(_ work: PhotoWork, _ judged: [Int64: [Int64: Double]]) throws {
        let all = try database.categories.all().filter { $0.source == Source.image.id }
        guard PhotoMatch(all) == work.match else { return }
        let questions = all.map { FilingWork.Question(category: $0.id, parent: $0.parent, text: "") }
        let filing = database.categories.filing
        for (item, chances) in judged {
            let refused = try filing.refused(item)
            let open = questions.filter { !refused.contains($0.category) }
            let answers = open.map { chances[$0.category] }
            try filing.forgetJudgements(item, by: Self.photoJudge)
            try filing.settle(item, by: Self.photoJudge, material: work.match.stamp,
                              chances: zip(open, answers).map { .init(id: $0.category, chance: $1) }, into: AutoFiler.chosen(open, answers), at: now())
        }
        changes.record(judged.keys.sorted(), content: false)
    }
}

extension FilingRecords {
    /// 还尚未归类、不在废纸篓里、没照这一份分类判过的图片，后存的在前
    fileprivate func unjudgedPhotos(by judge: String, stamp: String) throws -> [Int64] {
        try database.rows("""
            SELECT id FROM items WHERE source = '\(Source.image.id)' AND \(Self.openSQL)
            AND NOT EXISTS (SELECT 1 FROM filing_judgements WHERE item_id = items.id AND model = ? AND material = ?) ORDER BY id DESC
            """, [.text(judge), .text(stamp)]).compactMap { $0[0].integer }
    }

    /// 图片只留最近一回的判断：分类每改一下都重判，一回回留着没有用
    fileprivate func forgetJudgements(_ item: Int64, by judge: String) throws {
        try database.execute("DELETE FROM filing_judgements WHERE item_id = ? AND model = ?", [.integer(item), .text(judge)])
    }
}
