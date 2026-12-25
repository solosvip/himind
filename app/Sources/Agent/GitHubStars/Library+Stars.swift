import Foundation
import Shared

/// 跟着谁的星标、跟到哪了（一项 JSON，记在核心库的 settings 表里，跟着资料库备份走）。只读钥匙不在这里，在钥匙串
struct StarFollow: Codable, Equatable, Sendable {
    enum Stage: String, Codable, Sendable { case counting, choosing, following }

    var user: String
    var on = true
    var stage = Stage.counting
    var total: Int?
    var kept: Int?
    var lookedAt: Date?
    /// 上次从头到尾看完的时间
    var fullAt: Date?

    /// 该去收了：打开着，也选过剩下的收不收
    var collects: Bool { on && stage == .following }
}

extension Library {
    private static let followKey = "githubStars"

    func starFollow() throws -> StarFollow? {
        guard let text = try database.setting(Self.followKey), !text.isEmpty else { return nil }
        return try JSONDecoder().decode(StarFollow.self, from: Data(text.utf8))
    }

    /// nil 是不跟了：记成空的
    func setStarFollow(_ follow: StarFollow?) throws {
        try database.setSetting(Self.followKey, try follow.map { String(decoding: try JSONEncoder().encode($0), as: UTF8.self) } ?? "")
    }

    /// 换一个人跟、不跟了：上一个人的没收完的忘掉
    func startStars(_ follow: StarFollow?) throws {
        try database.together {
            try database.stars.forgetUnfinished()
            try setStarFollow(follow)
        }
    }

    func knowsStar(_ star: GitHubClient.Star) throws -> Bool { try database.stars.knows(star) }

    /// 从头看完一趟，名单上没有了的（取消了星标，或者项目自己没了，由 StarFollower 再问一声）；网页上看来的没有编号，改过名的认不出，不判断
    func missingStars(_ stars: [GitHubClient.Star], of user: String) throws -> [StarRecords.Missing] {
        guard !stars.isEmpty, stars.allSatisfy({ $0.id != nil }) else { return [] }
        return try database.stars.missing(from: stars, of: user)
    }

    /// 看完一趟：新的记下排上，跟到哪了一起改；顺带把墙上这些项目的星数换成现在的。
    /// gone 是问清楚取消了星标的，归档；归档以后又点了星的放回来
    func recordStars(_ stars: [GitHubClient.Star], full: Bool, gone: [StarRecords.Missing] = []) throws {
        guard var follow = try starFollow() else { return }
        let time = now(), first = follow.stage == .counting
        // 这会儿墙上有的（废纸篓里的不算），和现在写着的星数
        let wall = try database.previews.likes(of: .github)
        // 取消星标归档了、又标上了的，先认出来
        let back = try database.stars.returned(in: stars)
        let changed = try database.together {
            let fresh = try database.stars.record(stars, of: follow.user, first: first, at: time)
            try database.stars.back(back.map(\.id))
            try database.stars.leave(gone.map(\.id))
            if full { try database.stars.forgetUnseen(stars, of: follow.user) }
            let moved = try database.trash.moveTogether(back.map(\.item), to: .here, at: time)
                + database.trash.moveTogether(gone.map(\.item), to: .archive(.unstarred), at: time)
            try database.stars.settleKnown()
            follow.total = full ? stars.count : (follow.total ?? 0) + fresh
            follow.lookedAt = time
            if full { follow.fullAt = time }
            if first {
                let ids = Set(wall.map(\.sourceId)), keys = Set(wall.compactMap { GitHubLink($0.url)?.key })
                follow.kept = stars.count { $0.id.map(ids.contains) == true || keys.contains($0.link.key) }
                // 都有了、一个都没点过：没有什么要选的
                follow.stage = try database.stars.count(.waiting) == 0 ? .following : .choosing
            }
            try setStarFollow(follow)
            return moved.map(\.id) + (full ? try refreshCounts(wall, from: stars, at: time) : [])
        }
        changes.record(Array(Set(changed)).sorted(), content: false)
        if !back.isEmpty { introBell.ring() }
    }

    /// 墙上的星数换成刚看到的；回写着的数变了的那几条
    private func refreshCounts(_ wall: [(id: Int64, sourceId: String, url: String, likes: Int64?)], from stars: [GitHubClient.Star],
                               at time: Date) throws -> [Int64] {
        let byId = Dictionary(stars.compactMap { star in star.id.map { ($0, star) } }) { first, _ in first }
        let byName = Dictionary(stars.map { ($0.link.key, $0) }) { first, _ in first }
        var changed: [Int64] = []
        for one in wall {
            guard let count = (byId[one.sourceId] ?? GitHubLink(one.url).flatMap { byName[$0.key] })?.count.map(Int64.init) else { continue }
            try database.previews.setLikes(count, of: one.id, at: time)
            if count != one.likes { changed.append(one.id) }
        }
        return changed
    }

    /// 没点星、自己存下的项目：最久没问过的那一个（ProjectCounts 一个个问）。关着跟星标的不问
    func stalestProject(before time: Date) throws -> (id: Int64, sourceId: String)? {
        guard try starFollow()?.on != false else { return nil }
        return try database.previews.stalest(of: .github, before: time)
    }

    func setProjectStars(_ count: Int?, of item: Int64) throws {
        let before = try lookup([item]).first?.stats?.likes
        try database.previews.setLikes(count.map(Int64.init), of: item, at: now())
        if let count, Int64(count) != before { changes.record([item], content: false) }
    }

    /// 数完了，用户选了：all 是剩下的也收
    func chooseStars(all: Bool) throws {
        guard var follow = try starFollow(), follow.stage != .counting else { return }
        try database.together {
            if all { try database.stars.takeSkipped() } else { try database.stars.skipOld() }
            follow.stage = .following
            try setStarFollow(follow)
        }
    }

    func starCounts() throws -> (left: Int, skipped: Int, got: Int) {
        (try database.stars.count(.waiting), try database.stars.count(.skipped), try database.stars.count(.got))
    }

    /// 下一个要收的；没在跟、关着、还没选的没有
    func nextStar() throws -> StarRecords.Waiting? {
        guard try starFollow()?.collects == true else { return nil }
        try database.stars.settleKnown()
        return try database.stars.next()
    }

    /// 收下点过星的一个项目：保存时间照点星的时间。himind 里有过的（在废纸篓里的、彻底删掉过的）不动它，除非是取消以后又重新点的
    func collectStar(_ star: StarRecords.Waiting, _ capture: Capture) throws -> PluginProtocol.Status {
        let had = try database.item(source: Source.github.id, sourceId: capture.sourceId)
        let renamed = try had == nil && !star.again && database.stars.handled(id: capture.sourceId, except: star.link)
        guard !renamed, had == nil || (had?.trashed == true && star.again) else {
            try database.stars.settle(star.link, id: capture.sourceId, .had, at: now())
            return .alreadyCollected
        }
        var capture = capture
        capture.published = star.at
        let status = try collect(capture, dated: Dated(at: star.at, old: star.old))
        try database.stars.settle(star.link, id: capture.sourceId, .got, at: now())
        // 星数是刚取的，今天不用再问
        if let item = try database.item(source: Source.github.id, sourceId: capture.sourceId) { try database.previews.setLikes(nil, of: item.id, at: now()) }
        return status
    }

    func failStar(_ link: GitHubLink, _ problem: String) throws { try database.stars.fail(link, problem, at: now()) }

    /// 设置「GitHub 星标」的同步记录，最近的在前
    func starLog() throws -> GitHubStarsAPI.Log { .init(entries: try database.stars.log(at: now())) }

    /// 收件箱那一页也列着没收成的（WaitingLinks）
    func failedStars() throws -> [StarRecords.Failed] { try database.stars.failed() }

    /// 收件箱里点了「重试」、移出、撤销；不是点星来的什么都不动
    func retryStar(_ link: GitHubLink) throws { try database.stars.retry(link) }
    func dropStar(_ link: GitHubLink, _ dropped: Bool) throws { dropped ? try database.stars.drop(link) : try database.stars.restore(link) }

    /// 用户自己存下了（小圆钮、手机发来的）：没收成的不再列着
    func crossOffStars(_ links: [GitHubLink]) throws { for link in links { try database.stars.crossOff(link) } }
}
