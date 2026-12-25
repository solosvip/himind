import Foundation
import Shared

// GitHub 首页要的几样，资料库这边（GitHub这条线第 11 张；读文件、记着读过的在 ProjectHomeDesk）：
// 有哪些项目、各自的文件夹在哪、介绍写到哪了、哪几个是刚收进来还没看过的。
// 「刚收进来」照条目的编号认：看过一回就记下最大的那个编号，比它新的才是。以前点过星一大批存进来的、从 HiGitHub 搬来的不算，
// 不然头一回收几百个时整面墙都是「刚收进来」。
extension Library {
    private static let shelvedKey = "github_shelved"

    struct HomeProject: Sendable {
        let id: Int64
        let folder: URL
        let fresh: Bool
        /// 介绍排着没有（IntroRecords.state）：没排是 nil，还在排的是空的，没写成的写着为什么
        let queued: String?
    }

    /// 不在废纸篓里的 GitHub 项目；only 是只要这几个
    func homeProjects(only: Set<Int64>? = nil) throws -> [HomeProject] {
        let shelved = try shelvedProject(), queue = try database.intros.states()
        return try database.projectHome.projects(after: shelved).compactMap { one in
            guard only?.contains(one.id) ?? true else { return nil }
            return HomeProject(id: one.id, folder: root.appending(path: one.folder, directoryHint: .isDirectory), fresh: one.fresh, queued: queue[one.id])
        }
    }

    /// 刚收进来的都看过了：以后比现在最新的这一个还新的才算
    func shelveProjects() throws {
        let fresh = try homeProjects().filter(\.fresh).map(\.id)
        try database.setSetting(Self.shelvedKey, String(try database.projectHome.newest()))
        changes.record(fresh, content: false)
    }

    /// 看过到哪一个；从没记过的从现在算起
    private func shelvedProject() throws -> Int64 {
        if let known = try database.setting(Self.shelvedKey).flatMap({ Int64($0) }) { return known }
        let newest = try database.projectHome.newest()
        try database.setSetting(Self.shelvedKey, String(newest))
        return newest
    }

    /// 没有介绍的这一个该写什么（和点开看到的一样，Library+IntroQueue 的 introState）
    func homeIntroState(queued: String?, written: Bool, chosen: Bool, stopped: String?) -> SavedArticle.Project.IntroState? {
        guard let queued else { return written ? nil : .init(phase: chosen ? .idle : .unset) }
        let why = queued.isEmpty ? stopped : queued
        return why.map { .init(phase: .failed, problem: $0) } ?? .init(phase: .waiting)
    }
}
