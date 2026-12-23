import Foundation
import Shared

// 「整理备份」在核心库里的那几样（备份整理第 05 张）：照记着的差异（BackupDifferences）一条收藏一行列出来、记用户怎么定的、要取回哪些、取回来以后改账。
// 一条收藏的几个文件算一行，一起定；没决定的不动。
struct TidyRecords {
    /// 要从备份取回的一处
    struct Pending: Sendable, Equatable {
        var id: Int64
        var folder: String
        var file: String
        var bytes: Int64?
        /// 整条收藏在备份里的文件夹和要放回的不是一个名字时（并入旧 Mac 时撞了名），备份里的那个
        var from: String? = nil
        /// 备份位置 → 那一份的时间；删了还没备份过一回的是空的，到最近一份里找
        var places: [String: String]
        /// 里面存的是坏了以后的那几个备份位置（备份整理第 12 张）：不从那儿取
        var bad: Set<String> = []

        /// 这个位置能不能取
        func possible(_ destination: String) -> Bool { !bad.contains(destination) && (places.isEmpty || places[destination] != nil) }

        /// 彻底删除的整条收藏（备份整理第 07 张）：取整个文件夹
        var whole: Bool { file.isEmpty }
        /// 在备份里的路径
        var path: String { whole ? "/" + (from ?? folder) : "/" + folder + "/" + file }
    }

    /// 取回来放到哪
    struct Spot: Sendable, Equatable {
        enum Place: Sendable, Equatable {
            /// 一张图在对话里出现两次就有两个名字
            case media(item: Int64, names: [String], kind: Contents.File.Kind)
            /// 收藏文件夹里的别的（原始数据）
            case file(item: Int64)
            /// 拖进来的原件
            case original(item: Int64)
            /// 彻底删除的整条收藏：照另存的那份写回核心库（at 是什么时候删的）
            case whole(record: String, at: String)
            /// 记下以后又重新下载过、换过档：本机的是新的，不拿备份中的盖掉
            case newer
            /// 放不了，为什么
            case none(String)
        }

        var folder: String
        var file: String
        var url: String
        var place: Place
    }

    let database: SQLite
    init(_ database: SQLite) { self.database = database }

    /// 选了删除以后又少了别的、那些还没定的：整条算还没定，不删
    private static let unsure = "SELECT folder FROM backup_differences WHERE kind IN ('gone', 'purged') AND decision IS NOT 'delete'"
    private static let kinds: [TidyAPI.Kind: String] = [.only: "('gone', 'purged')", .broken: "('missing', 'damaged')"]

    // 一条一条地问的几句都要照文件夹找。decision、erasing 前面的加号是不让数据库走它们那份索引：Mac 自带的那一版会挑错，
    // 每问一条都把定了的全翻一遍，一次选几千条要等好几分钟，这几分钟里资料库谁都用不了（TidyIndexTests 守着）
    static let wholeWaiting = "SELECT id FROM backup_differences WHERE folder = ? AND file = '' AND +decision = 'restore' AND problem IS NULL"
    static func begun(_ kinds: String) -> String {
        "SELECT 1 FROM backup_places JOIN backup_differences ON id = difference WHERE folder = ? AND kind IN \(kinds) AND +erasing = 1"
    }

    // MARK: 列出来

    func list(_ kind: TidyAPI.Kind, backedUp: Date?) throws -> [TidyAPI.Item] {
        switch kind {
        case .only, .broken: try differences(kind)
        case .local: try backedUp.map { try stored("saved_at > ?", kind, since: $0) } ?? []
        case .updated:
            try backedUp.map { try stored("saved_at <= ?1 AND EXISTS (SELECT 1 FROM files WHERE item_id = items.id AND state = 'done' AND files.updated_at > ?1)", kind, since: $0) } ?? []
        }
    }

    func counts() throws -> TidyAPI.Counts {
        var counts = TidyAPI.Counts()
        for row in try database.rows("""
            SELECT broken, now, COUNT(DISTINCT folder), MIN(due) FROM (
              SELECT folder, kind IN ('missing', 'damaged') AS broken, MIN(due) AS due,
                CASE WHEN decision IS NULL OR (decision = 'delete' AND folder IN (\(Self.unsure))) THEN '' WHEN MAX(problem) IS NOT NULL THEN 'failed' ELSE decision END AS now
              FROM backup_differences GROUP BY folder, kind IN ('missing', 'damaged'), decision
            ) GROUP BY 1, 2
            """) {
            let count = Int(row[2].integer ?? 0)
            switch row[1].text {
            case "restore": counts.restoring += count
            case "keep": counts.kept += count
            case "failed": counts.failed += count
            case "delete":
                counts.deleting += count
                counts.due = row[3].text.flatMap(CoreDatabase.date(from:))
            default: if row[0].integer == 1 { counts.broken += count } else { counts.only += count }
            }
        }
        return counts
    }

    private func differences(_ kind: TidyAPI.Kind) throws -> [TidyAPI.Item] {
        var places: [String: Set<String>] = [:]
        for row in try database.rows("""
            SELECT DISTINCT folder, destination FROM backup_places JOIN backup_differences ON id = difference WHERE bad = 0 AND kind IN \(Self.kinds[kind]!)
            """) {
            if let folder = row[0].text, let destination = row[1].text { places[folder, default: []].insert(destination) }
        }
        // 一个文件一行；原地址对得上的带上它现在的状态、是不是视频封面
        let rows = try database.rows("""
            SELECT d.folder, d.file, d.url, d.kind, d.bytes, d.at, d.record, d.decision, d.problem, d.due, items.id, items.source, items.lead,
              (SELECT MAX(state = 'gone') FROM files WHERE item_id = items.id AND files.url = d.url),
              (SELECT MAX(poster) FROM files WHERE item_id = items.id AND files.url = d.url AND kind != 'video'),
              (SELECT name FROM local_files WHERE item_id = items.id)
            FROM backup_differences AS d LEFT JOIN items ON items.folder = d.folder
            WHERE d.kind IN \(Self.kinds[kind]!) ORDER BY d.at DESC, d.id DESC
            """)
        var order: [String] = [], gathered: [String: Gathered] = [:]
        for row in rows {
            guard let folder = row[0].text, let file = row[1].text, let at = row[5].text.flatMap(CoreDatabase.date(from:)) else { continue }
            if gathered[folder] == nil {
                order.append(folder)
                gathered[folder] = Gathered(item: .init(kind: kind, folder: folder, source: "", title: "", at: at, places: (places[folder] ?? []).sorted()))
            }
            gathered[folder]!.add(file: file, url: row[2].text ?? "", bytes: row[4].integer, record: row[3].text == "purged" ? row[6].text : nil,
                                  choice: row[7].text.flatMap(TidyAPI.Choice.init), problem: row[8].text,
                                  due: row[9].text.flatMap(CoreDatabase.date(from:)),
                                  id: row[10].integer, source: row[11].text, lead: row[12].text, lost: row[13].integer == 1, poster: row[14].integer == 1,
                                  original: file == row[15].text)
        }
        return order.compactMap { gathered[$0]?.finished }
    }

    private func stored(_ condition: String, _ kind: TidyAPI.Kind, since: Date) throws -> [TidyAPI.Item] {
        try database.rows("""
            SELECT folder, id, source, lead, saved_at, updated_at,
              (SELECT COUNT(DISTINCT url) FROM files WHERE item_id = items.id AND state = 'done' AND kind != 'video' AND poster = 0),
              (SELECT COUNT(DISTINCT url) FROM files WHERE item_id = items.id AND state = 'done' AND kind = 'video'),
              (SELECT COUNT(*) FROM local_files WHERE item_id = items.id)
            FROM items WHERE \(condition) ORDER BY saved_at DESC, id DESC
            """, [.text(CoreDatabase.timestamp(since))]).compactMap { row in
            guard let folder = row[0].text, let at = row[kind == .local ? 4 : 5].text.flatMap(CoreDatabase.date(from:)) else { return nil }
            var item = TidyAPI.Item(kind: kind, folder: folder, id: row[1].integer, source: row[2].text ?? "", title: Self.title(row[3].text ?? ""),
                                    images: Int(row[6].integer ?? 0), videos: Int(row[7].integer ?? 0), at: at)
            if row[8].integer ?? 0 > 0 { Self.countOriginal(&item) }
            return item
        }
    }

    /// 拖进来的原件算哪一样：「视频」里的算视频、「图片」里的算图片、「文件」里的算文件
    private static func countOriginal(_ item: inout TidyAPI.Item) {
        switch item.source {
        case Source.video.id: item.videos += 1
        case Source.image.id: item.images += 1
        default: item.files += 1
        }
    }

    /// 一条收藏的几行攒成一行
    private struct Gathered {
        var item: TidyAPI.Item
        private var images: Set<String> = [], videos: Set<String> = [], posters: Set<String> = []
        private var rows = 0, choices: [TidyAPI.Choice] = []
        /// 这一条里有拖进来的原件
        private var original = false

        init(item: TidyAPI.Item) { self.item = item }

        mutating func add(file: String, url: String, bytes: Int64?, record: String?, choice: TidyAPI.Choice?, problem: String?, due: Date?,
                          id: Int64?, source: String?, lead: String?, lost: Bool, poster: Bool, original: Bool) {
            if let bytes { item.bytes = (item.bytes ?? 0) + bytes }
            rows += 1
            if let choice { choices.append(choice) }
            if item.problem == nil { item.problem = problem }
            if let due { item.due = min(item.due ?? due, due) }
            if lost { item.lost = true }
            if let id { item.id = id }
            if let source, item.source.isEmpty { item.source = source }
            if let lead, item.title.isEmpty { item.title = TidyRecords.title(lead) }
            if let record { read(record) }
            if original { self.original = true }
            let key = url.isEmpty ? file : url
            if file.hasPrefix("视频/") { videos.insert(key) } else if file.hasPrefix("图片/") { if poster { posters.insert(key) } else { images.insert(key) } }
        }

        /// 彻底删除时另存的那份：标题、来源、存好的几张图几个视频都从里面看
        private mutating func read(_ text: String) {
            item.whole = true
            guard let record = try? JSONDecoder().decode(Record.self, from: Data(text.utf8)) else { return }
            if let one = record.items.first {
                item.source = one.source
                item.title = TidyRecords.title(one.lead)
            }
            for file in record.files where file.state == "done" {
                if file.kind == "video" { videos.insert(file.url) } else if file.poster != 1 { images.insert(file.url) }
            }
            if record.local_files?.isEmpty == false { original = true }
        }

        private struct Record: Decodable {
            struct Item: Decodable { var source: String, lead: String }
            struct File: Decodable { var url: String, kind: String, state: String, poster: Int? }
            struct Original: Decodable { var name: String }
            var items: [Item], files: [File]
            /// 拖进来的文件；这一样是后来才记的
            var local_files: [Original]?
        }

        /// 只少了视频封面的：算一张图，不然一行里什么都没写
        var finished: TidyAPI.Item {
            var item = item
            item.images = images.isEmpty && videos.isEmpty ? posters.count : images.count
            item.videos = videos.count
            if original { TidyRecords.countOriginal(&item) }
            // 定过以后又少了几个：这一条算还没定
            item.choice = choices.count == rows ? choices.first : nil
            if item.choice != .delete { item.due = nil }
            return item
        }
    }

    /// 列表里写的一行：正文的空白并成一个空格，最多 120 个字
    static func title(_ lead: String) -> String {
        String(lead.prefix(400).split(whereSeparator: \.isWhitespace).joined(separator: " ").prefix(120))
    }

    // MARK: 定下来

    /// 选不了的说为什么（本机异常只能恢复；已经删到一半的撤不了）；选得了是 nil
    func refuses(_ kind: TidyAPI.Kind, folder: String, _ choice: TidyAPI.Choice?, awaited: Set<String>) throws -> String? {
        guard let kinds = Self.kinds[kind] else { return "\(kind.rawValue) 这一类不用决定" }
        if kind == .broken, choice == .keep { return "本机异常不能只留在备份" }
        if kind == .broken, choice == .delete { return "本机异常不能从备份删除" }
        if try !database.rows(Self.begun(kinds), [.text(folder)]).isEmpty { return "已开始从备份删除，无法撤销" }
        return choice == .delete ? try apart(folder, kinds: kinds, awaited: awaited) : nil
    }

    /// 旧 Mac 撞了名并过来、还没取回的那几条，在旧 Mac 上原来的文件夹名。要翻一遍整张表，一批决定只问一回
    func awaited() throws -> Set<String> {
        Set(try database.rows("SELECT json_extract(record, '$.from_folder') FROM backup_differences WHERE record IS NOT NULL").compactMap { $0[0].text })
    }

    /// 旧 Mac 撞了名并过来、还没取回的那一条，和这台跟它原来同名的那一条：照文件夹名删会删到别的文件，选不了（EraseRecords 再挡一道）。
    /// 一批一起记、有一条选不了就一条也不记，话里带上文件名才知道要改哪一条
    private func apart(_ folder: String, kinds: String, awaited: Set<String>) throws -> String? {
        let rows = try database.rows("""
            SELECT json_extract(record, '$.local_files[0].name'), json_extract(record, '$.from_folder') IS NOT NULL
            FROM backup_differences WHERE folder = ? AND kind IN \(kinds)
            """, [.text(folder)])
        let name = rows.first?[0].text ?? (folder as NSString).lastPathComponent
        if rows.contains(where: { $0[1].integer == 1 }) { return "「\(name)」来自另一台 Mac，无法单独从备份删除" }
        return !rows.isEmpty && awaited.contains(folder) ? "另一台 Mac 的同名文件尚未取回，取回后才能从备份删除「\(name)」" : nil
    }

    func decide(_ kind: TidyAPI.Kind, folder: String, _ choice: TidyAPI.Choice?, due: Date) throws {
        guard let kinds = Self.kinds[kind] else { return }
        try database.execute("UPDATE backup_differences SET decision = ?, problem = NULL, due = ? WHERE folder = ? AND kind IN \(kinds)",
                             [choice.map { .text($0.rawValue) } ?? .null, choice == .delete ? .text(CoreDatabase.timestamp(due)) : .null, .text(folder)])
    }

    // MARK: 取回来

    /// 定了恢复、还没做也没失败过的，先定的先做；整条收藏排在最前（同一条里删之前单独删的图，要等收藏回来了才放得回去）
    func pending() throws -> [Pending] {
        var places: [Int64: [String: String]] = [:], bad: [Int64: Set<String>] = [:]
        let chosen = "decision = 'restore' AND problem IS NULL"
        let found = "SELECT difference, destination, time, bad FROM backup_places JOIN backup_differences ON id = difference"
        for row in try database.rows(found + " WHERE \(chosen)") {
            guard let id = row[0].integer, let destination = row[1].text, let time = row[2].text else { continue }
            if row[3].integer == 1 { bad[id, default: []].insert(destination) } else { places[id, default: [:]][destination] = time }
        }
        let columns = "id, folder, file, bytes, json_extract(record, '$.from_folder')"
        return try database.rows("SELECT \(columns) FROM backup_differences WHERE \(chosen) ORDER BY file != '', id").compactMap { row in
            guard let id = row[0].integer, let folder = row[1].text, let file = row[2].text else { return nil }
            let (bytes, from) = (row[3].integer, row[4].text)
            return Pending(id: id, folder: folder, file: file, bytes: bytes, from: from, places: places[id] ?? [:], bad: bad[id] ?? [])
        }
    }

    func fail(_ id: Int64, _ reason: String) throws {
        try database.execute("UPDATE backup_differences SET problem = ? WHERE id = ? AND decision = 'restore'", [.text(reason), .integer(id)])
    }

    /// 这一处取回来放到哪；这会儿已经不用恢复了（改了主意、又下回来了）、这条收藏还在等整条恢复的是 nil
    func spot(_ id: Int64) throws -> Spot? {
        guard let row = try database.rows("SELECT folder, file, url, at, record FROM backup_differences WHERE id = ? AND decision = 'restore'", [.integer(id)]).first,
              let folder = row[0].text, let file = row[1].text, let url = row[2].text else { return nil }
        let item = try database.rows("SELECT id FROM items WHERE folder = ?", [.text(folder)]).first?[0].integer
        if file.isEmpty { return try whole(folder: folder, record: row[4].text, at: row[3].text ?? "", exists: item != nil) }
        guard let item else {
            return try wholePending(folder) != nil ? nil : Spot(folder: folder, file: file, url: url, place: .none("此收藏已不在资料库中"))
        }
        if try LocalFileRecords(database).path(of: item)?.name == file { return Spot(folder: folder, file: file, url: url, place: .original(item: item)) }
        guard BackupCompare.Place(folder: folder, file: file).isMedia else { return Spot(folder: folder, file: file, url: url, place: .file(item: item)) }
        guard !url.isEmpty else {
            return Spot(folder: folder, file: file, url: url, place: .none("此收藏重新抓取过，无法确认此文件对应的图片或视频"))
        }
        let video = file.hasPrefix("视频/")
        let rows = try database.rows("SELECT name, kind, state = 'done' AND updated_at > ? FROM files WHERE item_id = ? AND url = ? AND (kind = 'video') = ? ORDER BY rowid",
                                     [row[3], .integer(item), .text(url), .integer(video ? 1 : 0)])
        if rows.contains(where: { $0[2].integer == 1 }) { return Spot(folder: folder, file: file, url: url, place: .newer) }
        guard let kind = rows.first?[1].text.flatMap(Contents.File.Kind.init) else {
            return Spot(folder: folder, file: file, url: url, place: .none("此收藏中已没有此文件"))
        }
        return Spot(folder: folder, file: file, url: url, place: .media(item: item, names: rows.compactMap { $0[0].text }, kind: kind))
    }

    /// 取回来了：改成存好的（用户单独要的，以后关来源、整批删都不动它），这一处不再是差异。原来就写着存好了的（本机异常）单独下载的记号照旧
    func took(_ spot: Spot, item: Int64, names: [String], at time: Date) throws {
        let stamp = SQLite.Value.text(CoreDatabase.timestamp(time))
        try database.transaction {
            for name in names {
                try database.execute("""
                    UPDATE files SET single = CASE state WHEN 'done' THEN single ELSE 1 END, state = 'done', error = NULL, thumbnail = 0, thumbnail_version = NULL, updated_at = ?
                    WHERE item_id = ? AND name = ?
                    """, [stamp, .integer(item), .text(name)])
            }
            try database.execute("DELETE FROM backup_differences WHERE folder = ? AND url = ? AND substr(file, 1, 3) = ?",
                                 [.text(spot.folder), .text(spot.url), .text(String(spot.file.prefix(3)))])
        }
    }

    func forget(_ id: Int64) throws {
        try database.execute("DELETE FROM backup_differences WHERE id = ?", [.integer(id)])
    }

    // MARK: 整条恢复（备份整理第 07 张）

    /// 彻底删除的整条收藏：照另存的那份放回去。又收藏过、本机有同名文件夹的由 Library 看（Library.wholeRefusal）
    private func whole(folder: String, record: String?, at: String, exists: Bool) throws -> Spot {
        let spot = { (place: Spot.Place) in Spot(folder: folder, file: "", url: "", place: place) }
        // 升级前彻底删除的（头一回比时认出来的）没有另存核心库里的记录
        guard let record else { return spot(.none("此收藏删除较早，没有留下记录，无法整条恢复")) }
        // 拖进来的文件撞了名换个文件夹放（Library.putBack），不在这里拦
        let local = try PurgedRecords(database).original(record) != nil
        return spot(exists && !local ? .none("资料库中已有同一文件夹的收藏") : .whole(record: record, at: at))
    }

    /// 这个文件夹整条的那一行，定了恢复、还没做也没失败过的
    func wholePending(_ folder: String) throws -> Int64? {
        try database.rows(Self.wholeWaiting, [.text(folder)]).first?[0].integer
    }
}
