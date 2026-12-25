import Foundation
import Shared

// 给一个 GitHub 项目存上中文介绍（GitHub这条线第 06 张：从 HiGitHub 搬来的；第 08 张：AI 写的）：存进收藏文件夹的 .介绍.json，
// 照它重写 内容.md，墙上那句话、要搜的字跟着变，推送「这条变了」。和存译文（saveTranslation）同一条路。
extension Library {
    /// 这个项目现在有没有介绍；没有这一条、不是 GitHub 的项目是 nil
    func projectIntro(item: Int64) throws -> ProjectIntro? {
        guard let found = try database.detailItem(item), found.source == Source.github.id else { return nil }
        return GitHubIntro.read(in: root.appending(path: found.folder, directoryHint: .isDirectory))
    }

    /// 存上（原来有的换掉）。没有这一条、不是 GitHub 的项目、原始数据不在了：什么都不动，回 false
    /// later：按意思搜的不马上算，排到夜里（一大批以前的）
    /// 用户自己改过的几样在这里留住：AI 写的、换上重写的、再导入的都走这一处，盖不掉。mine：这一份就是用户改的
    @discardableResult
    func saveIntro(_ intro: ProjectIntro, item: Int64, later: Bool = false, mine: Bool = false) throws -> Bool {
        guard let found = try database.detailItem(item), found.source == Source.github.id, !found.needsCompletion else { return false }
        let folder = root.appending(path: found.folder, directoryHint: .isDirectory)
        guard let raw = try existingRawData(in: folder) else { return false }
        var next = mine ? intro : intro.keeping(GitHubIntro.read(in: folder))
        // 标签照标签表里的写法；用户自己写的、搬来的新标签收进表
        next.tags = try settleTags(next.tags)
        try GitHubIntro.write(next, to: folder)
        let contents = try write(.github, raw, saved: found.savedAt, to: folder, item: item, rule: .init(download: try downloadsMedia(.github)))
        try database.annotated(item: item, contents: contents, at: now())
        changes.record([item])
        queueSemantic([item], later: later ? [item: CoreDatabase.timestamp(found.savedAt)] : nil)
        return true
    }

    /// 另外换上的封面（ProjectCover）的原图；没有这一条、图不在了是 nil
    func projectCover(item: Int64, address: String) throws -> Data? {
        guard let folder = try database.folder(of: item) else { return nil }
        return ProjectCover.file(address, in: root.appending(path: folder, directoryHint: .isDirectory)).flatMap { try? Data(contentsOf: $0) }
    }
}
