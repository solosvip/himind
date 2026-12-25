import Foundation
import Shared

// 补说明书（GitHub这条线第 06 张）：搬来的项目一个个去 GitHub 取主页，和重新抓取走同一条路，介绍、封面、分类、保存时间都不动。
// 谁去取在 GitHubCollector，这里只管下一个是谁、取来的怎么收下、暂停没有。
extension Library {
    private static let readmesPausedKey = "githubReadmesPaused"

    func readmesPaused() throws -> Bool { try database.setting(Self.readmesPausedKey) == "1" }
    func pauseReadmes(_ paused: Bool) throws { try database.setSetting(Self.readmesPausedKey, paused ? "1" : "") }
    func retryReadmes() throws { try database.readmes.retry() }
    func readmeCounts() throws -> (left: Int, missing: Int) { try database.readmes.counts() }

    /// 下一个要取的；opened 是用户点开了哪一个，暂停着也先取它
    func nextReadme(opened: Int64?) throws -> (item: Int64, link: GitHubLink)? {
        while let next = try opened.flatMap(database.readmes.next) ?? (readmesPaused() ? nil : database.readmes.next()) {
            // 用户自己重新抓取过、已经有了的划掉
            guard try lacksReadme(next.item) else {
                try database.readmes.remove(next.item)
                continue
            }
            if let link = GitHubLink(next.url) { return (next.item, link) }
            try database.readmes.fail(next.item, "项目地址无效")
        }
        return nil
    }

    /// 存下的原始数据里没有说明书这一样；写着空的是项目自己没写
    private func lacksReadme(_ item: Int64) throws -> Bool {
        guard let folder = try database.folder(of: item) else { return false }
        return try existingRawData(in: root.appending(path: folder, directoryHint: .isDirectory))?["raw"]["readme"].string == nil
    }

    /// 取来的收下。取的这一会儿里彻底删掉了、放进了废纸篓的不收，免得又冒出来
    func fillReadme(_ item: Int64, _ capture: Capture, soon: Bool) throws {
        guard let had = try database.item(source: Source.github.id, sourceId: capture.sourceId), had.id == item, !had.trashed else {
            // 这个名字下换成了别的项目：原来那个没了
            if try database.detailItem(item) != nil { try database.readmes.fail(item, "项目不存在，或已设为私密") }
            return
        }
        _ = try collect(capture, dated: Dated(at: had.savedAt, old: !soon))
        try database.readmes.remove(item)
        introBell.ring()
        shotBell.ring()
    }

    func failReadme(_ item: Int64, _ problem: String) throws {
        try database.readmes.fail(item, problem)
        changes.record([item], content: false)
    }

    /// 点开的这一个要不要先取
    func wantsReadme(_ item: Int64) throws -> Bool { try database.readmes.next(item) != nil }
}
