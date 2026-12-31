import Foundation

// 语义索引（搜索第 05 张，规格「向量存在资料库里」）：每条收藏切好的几段（Passages）和每段的向量，
// 放在核心库之外单独一个库：数据库/语义索引/语义索引.sqlite。
// - 不放在 数据库/ 最外层：备份时不跟核心库一起拍快照、还原时不在第一步拿回（它有几个 GB，拖慢第一步），跟着收藏那几步回来；
//   打不开、坏了（备份时它正写着）整个删掉重建，再算一遍：只花时间，不丢东西。
// - 向量存成半精度（Float16），2048 个数一段 4 KB；比的时候整块放进内存（SemanticMatrix），改过的几条记在 changes 里，搜的时候只换它们。
//   段那张表是 SQLite 平常的表（不是 WITHOUT ROWID）：一行 4 KB 的向量放在溢出页里，只看编号、是不是评论时不用把向量读出来。
// - 打开时不从头到尾查一遍（几个 GB，开后台要等好久）；读的时候 SQLite 说库坏了，整个删掉重建（corrupt）。
// - 排队（queue）：新存的、重新抓取的、翻过的、转好文字的、删了评论的，存完排进来，urgent 是马上算的；
//   不 urgent 的是本地处理队列夜里分批算的（搜索第 06 张：导入的旧推文、打开语义搜索以前存的、算不成的），按保存时间从新到旧，算不成过的排到最后。
//   turn 是排进来的先后：算的时候这条又排了一回（又改了），算完的不作数，回头照新的再算。
// - 算过的（done）：算过一回就记上，一段都切不出来的（字太少）也记，补队伍时（LocalQueue）照它跳过，不每晚重排一遍。
// - 一条的几段换新的时，字一样的那段向量照用，不重算（重新抓取多了几条评论，正文不用再算）。
// - 图片、视频画面也是段（搜索第 07 张）：kind 是 1 图片、2 视频画面（0 是字），media 是文件在这条收藏里的位置，second 是视频的第几秒；
//   page 是 PDF 的第几页（电脑上的文件第 03 张）。
//   它们的 text 是认这一段的记号（位置加大小，Library.mediaKey），一样的照用。
// - 收藏没了（彻底删除、合并掉），它的几段当场删（remove）：留着的话，编号被新存的那条再用上，旧的几段就挂到了新的名下。
//   当场没删成的、v0.4.254 以前留下的，补队伍时照核心库对一遍清掉（Library.topUpSemantic，搜索第 09 张）。
// 只在资料库那个 actor 里用（和核心库一样），所以不加锁。
final class SemanticIndex {
    static let folderName = "语义索引"
    static let fileName = "语义索引.sqlite"

    /// 存着的一段
    struct Stored: Equatable {
        var seq: Int64
        var comment: Bool
        var text: String
        /// 还没算是 nil
        var vector: Data?
    }

    /// 排着的一条：哪条收藏、排进来的先后
    struct Job: Equatable {
        var item: Int64
        var turn: Int64
    }

    private let path: URL
    private var database: SQLite
    /// 排进来的先后：每排一回加一（打开时接着上回最大的）
    private var turn: Int64 = 0
    /// 每改一回加一：内存里那一整块（SemanticMatrix）凭它知道要不要重读
    private(set) var generation = 0
    /// 最近改过的几条（改到第几回、哪条），内存里那一整块凭它只换改过的；只记最近 changeLog 笔
    private var changes: [(generation: Int, item: Int64)] = []
    /// changes 记得到的最早那一回之前是第几回：问得比它还早的（或者整个删掉重建过）记不到，整块重读
    private var forgotten = 0
    static let changeLog = 2000
    /// 照第几版的切法切的段，记在这个库的 user_version 里。改了切法就加一，旧的夜里重算
    static let cut: Int64 = 1

    init(folder: URL) throws {
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        path = folder.appending(path: Self.fileName)
        do {
            database = try Self.open(path.path)
        } catch {
            AgentLog.write("语义索引打不开，删掉重建（向量要重新算）：\(error)")
            Self.delete(path)
            database = try Self.open(path.path)
        }
        turn = try database.rows("SELECT MAX(turn) FROM queue")[0][0].integer ?? 0
    }

    /// 打开（没有就建）；不是数据库的（半截的文件）在读表头时就说出来
    private static func open(_ path: String) throws -> SQLite {
        let database = try SQLite(path: path)
        try database.execute("PRAGMA journal_mode = WAL")
        try database.script("""
            CREATE TABLE IF NOT EXISTS passages (
              item_id INTEGER NOT NULL,
              seq INTEGER NOT NULL,       -- 这条收藏里的第几段，从 0 数
              comment INTEGER NOT NULL,   -- 1 是评论区里的
              text TEXT NOT NULL,
              vector BLOB,                -- 半精度的向量；还没算是 NULL。放最后：只读前几列时不碰它
              UNIQUE (item_id, seq)
            );
            CREATE TABLE IF NOT EXISTS queue (
              item_id INTEGER PRIMARY KEY,
              urgent INTEGER NOT NULL,    -- 1 是马上算的
              turn INTEGER NOT NULL       -- 排进来的先后
            );
            """)
        // 搜索第 06 张加的：保存时间（不急的从新到旧算）、算不成过几回（排到最后）；第 05 张建的库补上这两列
        let columns = Set(try database.rows("PRAGMA table_info(queue)").compactMap { $0[1].text })
        if !columns.contains("saved") { try database.execute("ALTER TABLE queue ADD COLUMN saved TEXT NOT NULL DEFAULT ''") }
        if !columns.contains("failed") { try database.execute("ALTER TABLE queue ADD COLUMN failed INTEGER NOT NULL DEFAULT 0") }
        // 搜索第 07 张加的：这段是字、图片还是视频画面，哪个文件、第几秒
        let withoutMedia = !Set(try database.rows("PRAGMA table_info(passages)").compactMap { $0[1].text }).contains("kind")
        if withoutMedia {
            try database.script("""
                ALTER TABLE passages ADD COLUMN kind INTEGER NOT NULL DEFAULT 0;
                ALTER TABLE passages ADD COLUMN media TEXT;
                ALTER TABLE passages ADD COLUMN second INTEGER;
                """)
        }
        // 电脑上的文件第 03 张加的：PDF 的第几页。只加一列，算好的段照旧
        if !Set(try database.rows("PRAGMA table_info(passages)").compactMap { $0[1].text }).contains("page") {
            try database.execute("ALTER TABLE passages ADD COLUMN page INTEGER")
        }
        // 搜索第 10 张起一段切得短（Passages.shortened）：以前算的都当没算过，夜里照新的切法再算；算完以前旧的照样搜得到
        let longer = try database.rows("PRAGMA user_version")[0][0].integer ?? 0 < cut
        // 数有几条能搜图片、视频用：新加的列在向量后面，不走索引就得把每段的向量都读一遍
        try database.execute("CREATE INDEX IF NOT EXISTS passages_media ON passages (kind, comment, item_id) WHERE kind > 0")
        let hadDone = try database.rows("SELECT 1 FROM sqlite_master WHERE type = 'table' AND name = 'done'").first != nil
        try database.script("""
            CREATE INDEX IF NOT EXISTS queue_urgent ON queue (urgent, turn);
            CREATE INDEX IF NOT EXISTS queue_later ON queue (urgent, failed, saved DESC, item_id DESC);
            CREATE TABLE IF NOT EXISTS done (
              item_id INTEGER PRIMARY KEY  -- 算过的（一段都没有的也在）
            );
            """)
        // 第 05 张算好的：有段的就是算过的
        if !hadDone { try database.execute("INSERT OR IGNORE INTO done (item_id) SELECT DISTINCT item_id FROM passages") }
        // 第 07 张以前算过的只算了字：都当没算过，补队伍时排成不急的，夜里照新的再算一遍（字照用不重算，只现算本机已有的图片、视频）
        if withoutMedia || longer { try database.execute("DELETE FROM done") }
        if longer { try database.execute("PRAGMA user_version = \(cut)") }
        return database
    }

    private static func delete(_ path: URL) {
        for suffix in ["", "-wal", "-shm"] { try? FileManager.default.removeItem(at: URL(filePath: path.path + suffix)) }
    }

    // MARK: 排队

    /// 这几条要（重新）算；已经排着的照新的排（算不成过的也从头来），马上算的不会变成不马上。saved 是保存时间（不急的照它从新到旧）
    func enqueue(_ items: [Int64], urgent: Bool, saved: [Int64: String] = [:]) throws {
        guard !items.isEmpty else { return }
        try database.transaction {
            for item in items {
                turn += 1
                try database.execute("""
                    INSERT INTO queue (item_id, urgent, turn, saved) VALUES (?, ?, ?, ?)
                    ON CONFLICT (item_id) DO UPDATE SET urgent = max(urgent, excluded.urgent), turn = excluded.turn, failed = 0,
                      saved = CASE excluded.saved WHEN '' THEN saved ELSE excluded.saved END
                    """, [.integer(item), .integer(urgent ? 1 : 0), .integer(turn), .text(saved[item] ?? "")])
            }
        }
    }

    /// 下一条：urgent 是马上算的（先排的先算）；不然是不急的（保存时间从新到旧，算不成过的最后）。没有是 nil
    func next(urgent: Bool = true) throws -> Job? {
        let sql = urgent ? "SELECT item_id, turn FROM queue WHERE urgent = 1 ORDER BY turn LIMIT 1"
            : "SELECT item_id, turn FROM queue WHERE urgent = 0 ORDER BY failed, saved DESC, item_id DESC LIMIT 1"
        return try database.rows(sql).first.flatMap { row in
            guard let item = row[0].integer, let turn = row[1].integer else { return nil }
            return Job(item: item, turn: turn)
        }
    }

    /// 排着的几条（检查、设置页看）
    func queued(urgent: Bool) throws -> Int {
        Int(try database.rows("SELECT COUNT(*) FROM queue WHERE urgent = ?", [.integer(urgent ? 1 : 0)])[0][0].integer ?? 0)
    }

    /// 排着的一共几条（急的、不急的都算）
    func queued() throws -> Int {
        Int(try database.rows("SELECT COUNT(*) FROM queue")[0][0].integer ?? 0)
    }

    /// 排着的是哪几条（面板数「还在算」的）
    func queuedItems() throws -> Set<Int64> {
        Set(try database.rows("SELECT item_id FROM queue").compactMap { $0[0].integer })
    }

    /// 编号在 from...to 里的、算过的或排着的（补队伍时跳过它们）
    func known(_ range: ClosedRange<Int64>) throws -> Set<Int64> {
        let bounds: [SQLite.Value] = [.integer(range.lowerBound), .integer(range.upperBound)]
        var known = Set<Int64>()
        for table in ["done", "queue"] {
            try database.each("SELECT item_id FROM \(table) WHERE item_id BETWEEN ? AND ?", bounds) { row in
                if let item = row[0].integer { known.insert(item) }
            }
        }
        return known
    }

    /// 这几条变了，可这会儿没开语义搜索、不排：不算「算过的」了，打开以后补队伍时照新的再算
    func forget(_ items: [Int64]) throws {
        guard !items.isEmpty else { return }
        let marks = Array(repeating: "?", count: items.count).joined(separator: ",")
        try database.execute("DELETE FROM done WHERE item_id IN (\(marks))", items.map { .integer($0) })
    }

    // MARK: 存

    func passages(of item: Int64) throws -> [Stored] {
        try database.rows("SELECT seq, comment, text, vector FROM passages WHERE item_id = ? ORDER BY seq", [.integer(item)]).compactMap { row in
            guard let seq = row[0].integer, let text = row[2].text else { return nil }
            return Stored(seq: seq, comment: row[1].integer == 1, text: text, vector: row[3].blob)
        }
    }

    /// 这条收藏现在切成这几段、各自的向量：整条换掉，从队伍里拿掉。算的时候它又排了一回（job 的先后不对了）不存、回 false，回头照新的再算
    @discardableResult
    func store(_ job: Job, _ passages: [(passage: Contents.Passage, vector: Data)]) throws -> Bool {
        try database.transaction {
            guard try database.rows("SELECT 1 FROM queue WHERE item_id = ? AND turn = ?", [.integer(job.item), .integer(job.turn)]).first != nil else { return false }
            try database.execute("DELETE FROM passages WHERE item_id = ?", [.integer(job.item)])
            for (seq, one) in passages.enumerated() {
                let media = one.passage.media
                try database.execute("INSERT INTO passages (item_id, seq, comment, text, vector, kind, media, second, page) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?)",
                                     [.integer(job.item), .integer(Int64(seq)), .integer(one.passage.comment ? 1 : 0), .text(one.passage.text), .blob(one.vector),
                                      .integer(Int64(Contents.Media.Kind.code(media?.kind))), media.map { .text($0.path) } ?? .null,
                                      media?.second.map { .integer(Int64($0)) } ?? .null, one.passage.page.map { .integer(Int64($0)) } ?? .null])
            }
            try database.execute("DELETE FROM queue WHERE item_id = ?", [.integer(job.item)])
            try database.execute("INSERT OR IGNORE INTO done (item_id) VALUES (?)", [.integer(job.item)])
            changed(job.item)
            return true
        }
    }

    /// 这条没了、没有内容（只存了链接）：几段都删掉，从队伍里拿掉
    func drop(_ job: Job) throws {
        try database.transaction {
            try database.execute("DELETE FROM passages WHERE item_id = ?", [.integer(job.item)])
            try database.execute("DELETE FROM queue WHERE item_id = ? AND turn = ?", [.integer(job.item), .integer(job.turn)])
            try database.execute("DELETE FROM done WHERE item_id = ?", [.integer(job.item)])
            changed(job.item)
        }
    }

    /// 这几条收藏没了（彻底删除、并进了别的一条）：几段、排着的、算过的记号都删掉。正在算的那条算完不存（store 在队伍里找不到它）
    func remove(_ items: [Int64]) throws {
        guard !items.isEmpty else { return }
        try database.transaction {
            for item in items {
                for table in ["passages", "queue", "done"] { try database.execute("DELETE FROM \(table) WHERE item_id = ?", [.integer(item)]) }
                changed(item)
            }
        }
    }

    /// 这几个文件不在本机了（删已下载的）：它们的画面那几段删掉，字的、别的文件的照旧。files 是哪条收藏、文件在这条里的位置
    func removeMedia(_ files: [(item: Int64, path: String)]) throws {
        guard !files.isEmpty else { return }
        try database.transaction {
            for file in files { try database.execute("DELETE FROM passages WHERE item_id = ? AND kind > 0 AND media = ?", [.integer(file.item), .text(file.path)]) }
            // 正在算的那条还拿着删掉的图：先后换一个，算完不作数，回头照新的再算
            for item in Set(files.map(\.item)) {
                turn += 1
                try database.execute("UPDATE queue SET turn = ? WHERE item_id = ?", [.integer(turn), .integer(item)])
                changed(item)
            }
        }
    }

    /// 编号比 after 大、到 last 为止，索引里有它的段、排着它、记着算过它的是哪几条
    func items(after: Int64, through last: Int64) throws -> Set<Int64> {
        var items = Set<Int64>()
        for table in ["passages", "queue", "done"] {
            try database.each("SELECT DISTINCT item_id FROM \(table) WHERE item_id > ? AND item_id <= ?", [.integer(after), .integer(last)]) { row in
                if let item = row[0].integer { items.insert(item) }
            }
        }
        return items
    }

    /// 这一回算不成：不马上算了，放到夜里那一遍（搜索第 06 张），排在不急的最后
    func postpone(_ job: Job) throws {
        try database.execute("UPDATE queue SET urgent = 0, failed = failed + 1 WHERE item_id = ? AND turn = ?", [.integer(job.item), .integer(job.turn)])
    }

    /// 排着马上要算的是哪几条
    func urgentItems() throws -> [Int64] {
        try database.rows("SELECT item_id FROM queue WHERE urgent = 1").compactMap { $0[0].integer }
    }

    /// 这几条不马上算了（点了「暂停」）：排进来的先后不变，正在算的那条算完照样存得进去
    func makeLater(_ items: [Int64], saved: [Int64: String]) throws {
        try database.transaction {
            for item in items {
                try database.execute("UPDATE queue SET urgent = 0, saved = CASE ?1 WHEN '' THEN saved ELSE ?1 END WHERE item_id = ?2",
                                     [.text(saved[item] ?? ""), .integer(item)])
            }
        }
    }

    /// 关掉语义搜索时选了删掉：整个库删了重建（腾出地方）
    func removeAll() throws {
        try rebuild()
    }

    /// 整个删掉、建个空的。删完建不起来（磁盘满了这类）：先用一个内存里的空库顶着，不至于一直报「没有这张表」，下回开后台再建
    private func rebuild() throws {
        database = try Self.open(":memory:")
        Self.delete(path)
        do {
            database = try Self.open(path.path)
        } catch {
            AgentLog.write("语义索引删掉以后建不起来，先用内存里的空库，下回开后台再建：\(error)")
        }
        // 排的先后接着数，不从头来：重建前拿走、还在算的那条对不上新的，算完不作数
        generation += 1
        changes = []
        forgotten = generation
    }

    /// 改过一条：记一笔
    private func changed(_ item: Int64) {
        generation += 1
        changes.append((generation, item))
        if changes.count > Self.changeLog {
            changes.removeFirst(changes.count - Self.changeLog / 2)
            forgotten = changes[0].generation - 1
        }
    }

    /// 第 since 回以后改过的几条；记不到那么早是 nil（整块重读）
    func changed(since: Int) -> Set<Int64>? {
        guard since >= forgotten else { return nil }
        return Set(changes.lazy.filter { $0.generation > since }.map(\.item))
    }

    /// 读的时候 SQLite 说库坏了：整个删掉重建，这一回当它是空的（已经算的要重新算：只花时间，不丢东西）
    private func healing<T>(_ empty: T, _ body: () throws -> T) throws -> T {
        do {
            return try body()
        } catch let failure as SQLite.Failure where failure.corrupt {
            AgentLog.write("语义索引坏了，删掉重建（向量要重新算）：\(failure)")
            try rebuild()
            return empty
        }
    }

    /// 这个库在磁盘上占多少（连 -wal）
    var bytes: Int64 {
        ["", "-wal"].reduce(0) { total, suffix in
            total + Int64((try? FileManager.default.attributesOfItem(atPath: path.path + suffix)[.size] as? NSNumber)?.int64Value ?? 0)
        }
    }

    // MARK: 搜

    /// 算好的全部几段，整块读进内存（dimensions 个数一段，不是这么长的不要：换过模型、坏了的）
    func matrix(dimensions: Int) throws -> SemanticMatrix {
        try healing(.empty) { try load("WHERE vector IS NOT NULL", [], dimensions: dimensions) }
    }

    /// 这几条现在算好的几段（只换改过的那几条时用）
    func matrix(of items: Set<Int64>, dimensions: Int) throws -> SemanticMatrix {
        try load(items, Self.picking(items.count), dimensions: dimensions)
    }

    /// 这几条各自最前面的那一段字（相近的项目照它比）
    func heads(of items: Set<Int64>, dimensions: Int) throws -> SemanticMatrix {
        try load(items, Self.pickingHeads(items.count), dimensions: dimensions)
    }

    private static func picking(_ count: Int) -> String {
        "WHERE vector IS NOT NULL AND item_id IN (\(Array(repeating: "?", count: count).joined(separator: ",")))"
    }

    static func pickingHeads(_ count: Int) -> String { picking(count) + " AND seq = 0 AND kind = 0 AND comment = 0" }

    private func load(_ items: Set<Int64>, _ filter: String, dimensions: Int) throws -> SemanticMatrix {
        guard !items.isEmpty else { return SemanticMatrix(dimensions: dimensions, items: [], seqs: [], comments: [], kinds: [], vectors: [], generation: generation) }
        return try healing(.empty) { try load(filter, items.map { .integer($0) }, dimensions: dimensions) }
    }

    private func load(_ filter: String, _ values: [SQLite.Value], dimensions: Int) throws -> SemanticMatrix {
        var items: [Int64] = []
        var seqs: [Int32] = []
        var comments: [Bool] = []
        var kinds: [UInt8] = []
        var vectors: [Float16] = []
        let width = dimensions * MemoryLayout<Float16>.size
        try database.each("SELECT item_id, seq, comment, vector, kind FROM passages \(filter)", values) { row in
            guard let item = row[0].integer, let seq = row[1].integer, let data = row[3].blob, data.count == width else { return }
            items.append(item)
            seqs.append(Int32(clamping: seq))
            comments.append(row[2].integer == 1)
            kinds.append(UInt8(clamping: row[4].integer ?? 0))
            // 照字节拷过去：库里读出来的字节不一定按半精度对齐，不能直接当半精度数组读
            let start = vectors.count
            vectors.append(contentsOf: repeatElement(Float16(0), count: dimensions))
            vectors.withUnsafeMutableBufferPointer { buffer in _ = data.copyBytes(to: UnsafeMutableBufferPointer(rebasing: buffer[start...])) }
        }
        return SemanticMatrix(dimensions: dimensions, items: items, seqs: seqs, comments: comments, kinds: kinds, vectors: vectors, generation: generation)
    }

    /// 搜到的是哪一段：它的字（图片、视频画面是记号）、是不是评论、是哪张图、视频第几秒、PDF 第几页
    func passage(item: Int64, seq: Int64) throws -> Contents.Passage? {
        guard let row = try database.rows("SELECT text, comment, kind, media, second, page FROM passages WHERE item_id = ? AND seq = ?",
                                          [.integer(item), .integer(seq)]).first,
              let text = row[0].text else { return nil }
        let media = Contents.Media.Kind(code: row[2].integer ?? 0).flatMap { kind in
            row[3].text.map { Contents.Media(kind: kind, path: $0, second: row[4].integer.map(Int.init)) }
        }
        return Contents.Passage(text: text, comment: row[1].integer == 1, media: media, page: row[5].integer.map(Int.init))
    }

    /// 哪几条收藏有算好的图片、哪几条有视频画面（存进来的段都带着向量）；comments 不给时评论区里的不算
    func mediaItems(comments: Bool) throws -> [Contents.Media.Kind: Set<Int64>] {
        var items: [Contents.Media.Kind: Set<Int64>] = [:]
        try database.each("SELECT DISTINCT kind, item_id FROM passages WHERE kind > 0\(comments ? "" : " AND comment = 0")") { row in
            guard let kind = Contents.Media.Kind(code: row[0].integer ?? 0), let item = row[1].integer else { return }
            items[kind, default: []].insert(item)
        }
        return items
    }

    /// 这个文件（图片/2.webp）自己有一段：是要算的图片，不是视频的封面（封面不单独算）
    func hasMedia(item: Int64, path: String) throws -> Bool {
        try database.rows("SELECT 1 FROM passages WHERE item_id = ? AND media = ? LIMIT 1", [.integer(item), .text(path)]).first != nil
    }

    /// 有没有算好的（一段就算有）：每搜一回都问，不数一遍
    func anyComputed() throws -> Bool {
        try database.rows("SELECT 1 FROM passages WHERE vector IS NOT NULL LIMIT 1").first != nil
    }

    /// 建好索引的有几条（设置「统计」，统计页第 03 张）：算过的（一段都没有的也算），except 里的（废纸篓里的）不算
    func indexed(except: Set<Int64>) throws -> Int {
        var count = 0
        try database.each("SELECT item_id FROM done") { row in
            if let item = row[0].integer, !except.contains(item) { count += 1 }
        }
        return count
    }

    /// 算好向量的有几段（检查用）
    func computed() throws -> Int {
        Int(try database.rows("SELECT COUNT(*) FROM passages WHERE vector IS NOT NULL")[0][0].integer ?? 0)
    }

    // MARK: 向量怎么存

    static func encode(_ vector: [Float]) -> Data {
        vector.map { Float16($0) }.withUnsafeBufferPointer { Data(buffer: $0) }
    }

    /// 反过来：照字节拷出来（库里读出来的不一定按半精度对齐）
    static func decode(_ data: Data) -> [Float] {
        var half = [Float16](repeating: 0, count: data.count / MemoryLayout<Float16>.size)
        _ = half.withUnsafeMutableBytes { data.copyBytes(to: $0) }
        return half.map(Float.init)
    }
}

extension Contents.Media.Kind {
    /// 语义索引 kind 列、内存里那一整块（SemanticMatrix.kinds）的写法：字 0、图片 1、视频画面 2
    static func code(_ kind: Self?) -> UInt8 { UInt8(kind?.rawValue ?? 0) }

    /// 反过来：0 是字（nil）
    init?(code: Int64) { self.init(rawValue: Int(code)) }
}
