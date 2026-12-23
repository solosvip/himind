import Foundation
import Shared

// 比出备份和本机哪里不一样（备份整理第 03 张，docs/adr/0014）：这里只管算，不碰 restic、不碰核心库，好单独检查。
// 先照 restic diff 一份一份往后推，得出「以前哪一份里有、最近一份里没有」的文件（Lost）；再照核心库说的归类（judge）：
// 用户在 himind 里删的、彻底删除的收藏算「仅在备份」；核心库说已下载、硬盘上却没有、读不出、内容变了的算「本机异常」；
// 换成别的档、重新排过编号、删掉的评论里的不算，照常过期。
// 分清靠核心库里的记录，不靠「本机没有」：分错了，用户会把不该删的从备份里删掉。
enum BackupCompare {
    /// restic diff --json 的一行：路径从备份最外层算起，最前面有 /，文件夹最后面有 /
    struct Change: Decodable {
        var messageType: String
        var path: String?
        var modifier: String?

        static func parse(_ line: String) -> Change? {
            guard line.hasPrefix("{") else { return nil }
            let decoder = JSONDecoder()
            decoder.keyDecodingStrategy = .convertFromSnakeCase
            return (try? decoder.decode(Change.self, from: Data(line.utf8))).flatMap { $0.messageType == "change" ? $0 : nil }
        }
    }

    /// 一个文件在备份里的位置：哪条收藏的文件夹、里面的哪个文件（「图片/1.webp」）
    struct Place: Hashable, Sendable {
        var folder: String
        var file: String

        /// 收藏/来源/作者/这一条/……，拖进来的文件没有作者那一层（收藏/图片/这一条/……）；不在收藏里的、文件夹本身是 nil
        init?(_ path: String) {
            let parts = path.split(separator: "/", omittingEmptySubsequences: true)
            guard path.hasPrefix("/"), !path.hasSuffix("/"), parts.count >= 2, parts[0] == Library.Area.items.rawValue else { return nil }
            let depth = Source.localFolders.contains(String(parts[1])) ? 3 : 4
            guard parts.count > depth else { return nil }
            folder = parts[0..<depth].joined(separator: "/")
            file = parts[depth...].joined(separator: "/")
        }

        init(folder: String, file: String) {
            self.folder = folder
            self.file = file
        }

        /// 图片/、视频/ 里的
        var isMedia: Bool {
            let parts = file.split(separator: "/")
            return parts.count == 2 && Contents.File.Kind.folders.contains(String(parts[0]))
        }

        /// 普通网页的原版里的样式、图、字体、页内的框（网页这条线第 06 张）：名字照内容算的，单个删不掉；重新抓取换下来的不算差异
        var isPagePart: Bool {
            let parts = file.split(separator: "/")
            return parts.count == 2 && parts[0] == PagePack.folder && PagePack.isName(String(parts[1]))
        }
    }

    /// 从前往后一份一份比下来：哪些文件没了、内容变了，最后有它（原来那样）的是哪一份
    struct Lost: Sendable {
        private(set) var gone: [String: Restic.Snapshot] = [:]
        private(set) var changed: [String: Restic.Snapshot] = [:]

        /// 比 from 和它后面那份的一处不同
        mutating func apply(_ change: Change, from: Restic.Snapshot) {
            guard let path = change.path, Place(path) != nil, let modifier = change.modifier else { return }
            if modifier.contains("-") {
                gone[path] = from
                changed[path] = nil
            } else if modifier.contains("+") {
                gone[path] = nil
            } else if modifier.contains("M") || modifier.contains("T"), changed[path] == nil {
                changed[path] = from
            }
        }

        /// 留存版本里有、最近一份里没有的：普通那几份里也有、还更晚的，用晚的那份
        mutating func adopt(_ kept: Lost) {
            for (path, snapshot) in kept.gone {
                if let known = gone[path], known.date > snapshot.date { continue }
                gone[path] = snapshot
            }
        }
    }

    /// 核心库里的一条收藏（照文件夹查的）
    struct Facts: Sendable {
        struct File: Sendable {
            var place: String
            var url: String
            var done: Bool
            var updatedAt: Date
        }

        /// 用户删过、还记着的一个文件（backup_differences 里 gone 的那几行）；missing 是不在了、又不是用户删的（还原以后核对出来的也在里面）
        struct Removed: Sendable {
            var file: String
            var url: String
            var at: Date
            var missing = false
        }

        /// 收藏还在
        var exists = false
        /// 彻底删除时记下的
        var purged = false
        /// 原始数据最近一次变的时间（重新抓取会重排文件名的编号）
        var updatedAt = Date.distantPast
        var files: [File] = []
        var removed: [Removed] = []
        /// 拖进来的文件：原件叫什么（它不在 files 表里）
        var original: String?
        /// 那个原件记着的校验值（拖进来时一样大的才算、从备份换回来时补上）
        var originalHash: String?
    }

    /// 归好类的一处：path 是它在备份里的路径（整条收藏的是文件夹），from 是最后有它的那一份
    struct Found: Sendable, Equatable {
        var place: Place
        var kind: BackupDifferences.Kind
        var url = ""
        var path: String
        var from: String
        /// 拖进来的原件内容变了：本机的修改时间和那一份里的一样才是坏了，不一样是用户自己改过的（Backups+Compare 看完再定）
        var needsSameTime = false
        /// 拖进来的原件记着的校验值：本机这份和它一样就没坏（换回来了）
        var sha256: String?

        var folder: String { "/" + place.folder }
    }

    /// 没了的一个文件归哪一类；不算差异的是 nil。
    /// first：这个备份位置头一回比（升级前删的没有记录，彻底删除的照「收藏已经不在」认）；exists 看本机有没有这个文件；unreadable 是这次备份读不出的；
    /// uses 看网页的原版现在还照不照这一样
    static func judge(gone path: String, from: Restic.Snapshot, _ facts: Facts, first: Bool, exists: (Place) -> Bool, unreadable: Set<String>,
                      uses: (Place) -> Bool = { _ in false }) -> Found? {
        guard let place = Place(path) else { return nil }
        guard facts.exists else {
            // 收藏已经不在：有彻底删除的记录才算。没有记录的（另一台 Mac 写的、合并掉以后用户自己删的文件夹）不是用户在这里删的
            guard facts.purged || first else { return nil }
            return Found(place: Place(folder: place.folder, file: ""), kind: .purged, path: "/" + place.folder, from: from.time)
        }
        // 原始数据、拆解结果：himind 自己从不删，不在了就是本机异常
        if place.file == Library.rawDataFile || place.file == KnowledgeSplitFile.name {
            return exists(place) ? nil : Found(place: place, kind: .missing, path: path, from: from.time)
        }
        if place.isPagePart { return !exists(place) && uses(place) ? Found(place: place, kind: .missing, path: path, from: from.time) : nil }
        // 拖进来的原件：himind 里删不掉单个原件，不在了、读不出就是本机异常
        if place.file == facts.original {
            if !exists(place) { return Found(place: place, kind: .missing, path: path, from: from.time) }
            return unreadable.contains(path) ? Found(place: place, kind: .damaged, path: path, from: from.time) : nil
        }
        guard place.isMedia else { return nil }
        let removed = facts.removed.filter { $0.file == place.file }
        // 同一个名字删过几回（中间重排过编号）：有它的那一份之后头一回删的就是它
        let record = removed.filter { $0.at >= from.date }.min { $0.at < $1.at } ?? removed.max { $0.at < $1.at }
        var current = record.flatMap { record in facts.files.first { $0.url == record.url && $0.place.hasPrefix(place.file.prefix { $0 != "/" }) } }
        if current == nil, record?.missing != false { current = facts.files.first { $0.place == place.file } }
        guard let current else { return nil }  // 换成了别的、对话里已经没有它：不算差异，照常过期
        if !current.done {
            // 还原以后发现缺的已经改成只记地址（备份整理第 09 张）：不是用户删的，不归到能从备份删除的那一类
            let same = record?.url == current.url
            if record?.missing == true, same { return Found(place: place, kind: .missing, url: current.url, path: path, from: from.time) }
            // 没有删的记录、那以后又重新抓取过：编号可能排过，这个名字现在是哪张说不准，不记它的地址
            let sure = same || facts.updatedAt < from.date
            return Found(place: place, kind: .gone, url: sure ? current.url : "", path: path, from: from.time)
        }
        if !exists(Place(folder: place.folder, file: current.place)) {
            return Found(place: place, kind: .missing, url: current.url, path: path, from: from.time)
        }
        if unreadable.contains(path) { return Found(place: place, kind: .damaged, url: current.url, path: path, from: from.time) }
        return nil
    }

    /// 两个修改时间算不算同一个（拖进来的原件靠它分坏了和改过）：restic 列出来的时间只读到毫秒（Restic.time）
    static func sameTime(_ a: Date, _ b: Date) -> Bool { abs(a.timeIntervalSince(b)) < 0.002 }

    /// 内容变了的一个文件：himind 在那一份以后没动过它（没重新下载、没换档、没重新抓取），就是坏了
    static func judge(changed path: String, from: Restic.Snapshot, _ facts: Facts) -> Found? {
        guard let place = Place(path), facts.exists else { return nil }
        if place.file == facts.original {
            return Found(place: place, kind: .damaged, path: path, from: from.time, needsSameTime: true, sha256: facts.originalHash)
        }
        guard place.isMedia,
              let current = facts.files.first(where: { $0.place == place.file }), current.done, current.updatedAt < from.date
        else { return nil }
        return Found(place: place, kind: .damaged, url: current.url, path: path, from: from.time)
    }
}

extension Restic.Snapshot {
    /// 什么时候备份的；读不出来算很早以前
    var date: Date { Restic.time(time) ?? .distantPast }

    /// 留存版本
    var isKept: Bool { (tags ?? []).contains(Backups.keptTag) }

    /// 平常备份的那种：不是留存版本，也不是建留存版本时半路停下留的（restic rewrite 打的标签）
    var isOrdinary: Bool { !isKept && !isLeftover }
    var isLeftover: Bool { !isKept && (tags ?? []).contains("rewrite") }
}
