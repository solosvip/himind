import Foundation
import Shared

// 语义搜索在资料库这边的几件事（搜索第 05 张）：内容变了排进语义索引的队伍，给算向量的那件活（SemanticWorker）一条条拿出来、存回去，
// 给搜索（SemanticSearch）读出算好的（整块、或者只读改过的几条）、范围里有哪几条。语义索引本身在 SemanticIndex。
extension Library {
    /// 要算的一条：照原始数据切好的几段，和这条已经算过的（字一样的那段向量照用；图片、视频画面照记号认，文件换了记号就变）。
    /// 图片、视频只有下到本机的才在里面（搜索第 07 张）；视频先占一段，算的时候（SemanticWorker）才截帧，一帧一段
    struct SemanticWork: Sendable {
        let job: SemanticIndex.Job
        let passages: [Contents.Passage]
        let known: [String: Data]
        /// 这条收藏的文件夹：图片、视频照 media.path 在这里找
        let folder: URL

        /// 还要算的几段字（同样的字只算一回）
        var missing: [String] {
            var seen: Set<String> = []
            return passages.filter { $0.media == nil }.map(\.text).filter { known[$0] == nil && seen.insert($0).inserted }
        }
    }

    /// 图片、视频画面那几段的记号都用它开头，字的不会有
    nonisolated static let mediaMark = "\u{1}"

    /// 认一张图、一个视频用的记号：位置加大小，文件换了（另挑了一档清晰度、重新下了）记号就变，要重算
    nonisolated static func mediaKey(_ media: Contents.Media, bytes: Int64) -> String {
        mediaMark + "\(media.kind):\(media.path)@\(bytes)"
    }

    /// 视频里一帧的记号：视频的记号、#、第几秒
    nonisolated static func frameKey(_ video: String, second: Int) -> String {
        video + "#\(second)"
    }

    /// 反过来：key 是 video 这个视频的哪一帧（第几秒）；不是它的帧回 nil
    nonisolated static func frameSecond(_ key: String, of video: String) -> Int? {
        let prefix = video + "#"
        return key.hasPrefix(prefix) ? Int(key.dropFirst(prefix.count)) : nil
    }

    /// 内容变了（新存的、重新抓取的、翻过的、转好文字的、删了评论的）：开着语义搜索就排进马上算的队伍，叫算向量的那件活起来；
    /// later 给了的（导入的旧推文：编号 → 保存时间）排成不急的，本地处理队列夜里分批算（搜索第 06 张）。
    /// 没开着不排，只把它们记成没算过（打开以后补队伍时照新的算）；排不上只记日志，不挡着存收藏
    func queueSemantic(_ ids: [Int64], later: [Int64: String]? = nil) {
        guard !ids.isEmpty else { return }
        do {
            guard try vectorSource() != .none else { return try semanticIndex.forget(ids) }
            try semanticIndex.enqueue(ids, urgent: later == nil, saved: later ?? [:])
            if later == nil { semanticBell.ring() }
        } catch {
            AgentLog.write("语义搜索：第 \(ids.map(String.init).joined(separator: "、")) 条没排上，夜里那一遍再算：\(error)")
        }
    }

    /// 收藏没了（彻底删除、并进了别的一条）：语义索引里它的几段、排着的一起删掉。删不成只记日志，不挡着删收藏，下回补队伍时再清
    func removeSemantic(_ ids: [Int64]) {
        do {
            try semanticIndex.remove(ids)
        } catch {
            AgentLog.write("语义搜索：第 \(ids.map(String.init).joined(separator: "、")) 条没了，它的段没删掉，下回补队伍时再清：\(error)")
        }
    }

    /// 删了已下载的图片、视频：它们的画面那几段当场删掉，开没开着语义搜索都删（下载与导出第 01 张）——开着的等重新算完也会没，
    /// 可算完之前还搜得到；没开着的要等到再打开。删不成只记日志，不挡着删文件：开着的照新的重算时会没，没开着的再打开时补队伍会没
    func removeMediaSemantic(_ files: [(item: Int64, path: String)]) {
        do {
            try semanticIndex.removeMedia(files)
        } catch {
            AgentLog.write("语义搜索：删了 \(files.count) 个图片、视频，它们的画面没从索引里删掉，重新算的时候再清：\(error)")
        }
    }

    /// 补队伍的一小段（本地处理队列，搜索第 06 张）：核心库里编号 after 之后的 limit 条里，有内容（不是只存了链接）、不在废纸篓里、
    /// 没算过也没排着的，排成不急的。回这一段看到的最后一条的编号，看完了是 nil。一小段一小段来，中间收件、取列表照常。
    /// 顺带清掉这一段编号里收藏已经没了、语义索引里还留着的（搜索第 09 张；废纸篓里的还在核心库里，不清）
    func topUpSemantic(after: Int64, limit: Int) throws -> Int64? {
        let rows = try database.semanticCandidates(after: after, limit: limit, open: try vectorSource().online != nil)
        let end = rows.count < limit ? Int64.max : rows.last?.id ?? .max
        let gone = try semanticIndex.items(after: after, through: end).subtracting(database.existingItems(after: after, through: end))
        if !gone.isEmpty {
            AgentLog.write("语义搜索：清掉收藏已经没了、索引里还留着的 \(gone.count) 条：第 \(gone.sorted().prefix(20).map(String.init).joined(separator: "、")) 条")
            try semanticIndex.remove(gone.sorted())
        }
        guard let first = rows.first, let last = rows.last else { return nil }
        let known = try semanticIndex.known(first.id...last.id)
        let missing = rows.filter { !known.contains($0.id) }
        try semanticIndex.enqueue(missing.map(\.id), urgent: false, saved: Dictionary(missing.map { ($0.id, $0.saved) }, uniquingKeysWith: { a, _ in a }))
        return rows.count < limit ? nil : last.id
    }

    /// 处理进度：一共几条要算（有内容、不在废纸篓里的），还剩几条（排着的）
    func semanticProgress() throws -> (total: Int, left: Int) {
        let total = try database.semanticCandidateCount(open: try vectorSource().online != nil)
        return (total, min(total, try semanticIndex.queued()))
    }

    /// 排着不急的几条（检查用）
    func semanticLater() throws -> Int {
        try semanticIndex.queued(urgent: false)
    }

    /// 下一条要算的：urgent 是马上要算的，不然是不急的（本地处理队列，搜索第 06 张）。没了、只存了链接的从队伍里拿掉，接着看下一条；
    /// 原始数据读不出来的先放到夜里那一遍（排到最后）
    func nextSemantic(urgent: Bool = true) throws -> SemanticWork? {
        let online = try vectorSource().online != nil
        while let job = try semanticIndex.next(urgent: urgent) {
            // 送给接口算的：标了「不给 AI 看」的不送，图片、视频画面它看不了
            guard let item = try database.detailItem(job.item), !item.needsCompletion,
                  try !online || database.marks.states([job.item])[job.item]?.withheld == false, let source = self.source(item.source) else {
                try semanticIndex.drop(job)
                continue
            }
            let folder = root.appending(path: item.folder, directoryHint: .isDirectory)
            do {
                guard let raw = try existingRawData(in: folder) else {
                    try semanticIndex.drop(job)
                    continue
                }
                let cut = try source.adapter.contents(raw, saved: item.savedAt, timeZone: timeZone, annotations: Annotations.read(in: folder)).passages
                var known: [String: Data] = [:]
                for stored in try semanticIndex.passages(of: job.item) { if let vector = stored.vector { known[stored.text] = vector } }
                let short = Passages.shortened(cut)
                return SemanticWork(job: job, passages: online ? short.filter { $0.media == nil } : Self.downloaded(short, in: folder), known: known,
                                    folder: folder)
            } catch {
                AgentLog.write("语义搜索：第 \(job.item) 条没切成几段，放到夜里那一遍：\(error)")
                try semanticIndex.postpone(job)
            }
        }
        return nil
    }

    /// 范围里（同搜索：来源、分类、作者、收藏时间，不含废纸篓）有几条收藏的图片、视频画面算好了、能搜；不含评论时评论区里的不算
    func semanticMediaCounts(in scope: ItemPages.Scope, comments: Bool) throws -> SemanticAPI.MediaCounts {
        let media = try semanticIndex.mediaItems(comments: comments)
        let allowed = try ids(in: scope)
        let waiting = try database.previews.storedMedia(items: semanticIndex.queuedItems().intersection(allowed))
        return SemanticAPI.MediaCounts(images: media[.image, default: []].intersection(allowed).count,
                                       videos: media[.video, default: []].intersection(allowed).count,
                                       waitingImages: waiting[.image, default: []].count, waitingVideos: waiting[.video, default: []].count)
    }

    /// 命中的那个文件在列表那一行第几张、给哪张小图（ItemPreviews.hitPlace）。视频认它的封面：X 写 内容.md 时封面紧挨在视频前面一个号
    /// （XMarkdown 的 add(media:)）；前面那个号自己有一段的是另一张要算的图、不是封面（这个视频没有封面）
    func semanticHitPlace(item: Int64, media: Contents.Media) throws -> (tile: Int?, thumb: String?) {
        let name = (media.path as NSString).lastPathComponent
        guard media.path.hasPrefix(Contents.File.Kind.video.folder + "/") else { return try database.previews.hitPlace(item: item, shown: name, video: false) }
        // 哔哩哔哩的几集合用一张封面 1.webp（视频的数字是第几集）；别的视频，封面的编号排在它前一个
        let shared = try database.detailItem(item)?.source == Source.bili.id
        let number = shared ? 2 : Int((name as NSString).deletingPathExtension) ?? 0
        guard number > 1 else { return (nil, nil) }
        let poster = "\(number - 1).webp"
        if try semanticIndex.hasMedia(item: item, path: Contents.File.Kind.image.folder + "/" + poster) { return (nil, nil) }
        return try database.previews.hitPlace(item: item, shown: poster, video: true)
    }

    /// 图片、视频只留下到本机的（没下载的不算，2026-11-25 用户定），写上记号；字的那几段照旧
    nonisolated static func downloaded(_ passages: [Contents.Passage], in folder: URL) -> [Contents.Passage] {
        passages.compactMap { passage in
            guard let media = passage.media else { return passage }
            let file = folder.appending(path: media.path)
            guard let size = (try? FileManager.default.attributesOfItem(atPath: file.path)[.size] as? NSNumber)?.int64Value, size > 0 else { return nil }
            return Contents.Passage(text: mediaKey(media, bytes: size), comment: passage.comment, media: media)
        }
    }

    /// 算好了：整条存进去（每段和它的向量，视频已经换成一帧一段）。算的时候它又改了的不存、回 false，回头照新的再算
    @discardableResult
    func storeSemantic(_ work: SemanticWork, passages: [(passage: Contents.Passage, vector: Data)]) throws -> Bool {
        let stored = try semanticIndex.store(work.job, passages)
        // 图片的画面算好了：照画面归类（Library+PhotoFiling）
        if stored, passages.contains(where: { $0.passage.media != nil }) { photoBell.ring() }
        return stored
    }

    /// 这条算不成（向量服务回错）：放到夜里那一遍，不挡着后面的
    func postponeSemantic(_ work: SemanticWork) throws {
        try semanticIndex.postpone(work.job)
    }

    /// 点了「暂停」：马上要算的都留到不急的（照保存时间排），手上在算的那条照旧算完、存进去
    func deferSemantic() throws {
        let urgent = try semanticIndex.urgentItems()
        var saved: [Int64: String] = [:]
        for id in urgent { saved[id] = try database.semanticCandidates(after: id - 1, limit: 1).first { $0.id == id }?.saved }
        try semanticIndex.makeLater(urgent, saved: saved)
    }

    /// 内存里那一整块（读出来时改到第 since 回、一段 dimensions 个数）怎么跟上语义索引：没改过、只换改过的几条、整块重读
    func semanticRefresh(since: Int, had dimensions: Int, want wanted: Int) throws -> SemanticMatrix.Refresh {
        if since == semanticIndex.generation, dimensions == wanted { return .same }
        if dimensions == wanted, let changed = semanticIndex.changed(since: since) {
            return .changed(changed, try semanticIndex.matrix(of: changed, dimensions: wanted))
        }
        return .whole(try semanticIndex.matrix(dimensions: wanted))
    }

    /// 这条收藏切好的几段字和向量，图片、视频画面的不算
    func semanticPassages(of item: Int64) throws -> [SemanticIndex.Stored] {
        try semanticIndex.passages(of: item).filter { !$0.text.hasPrefix(Self.mediaMark) }
    }

    /// 搜到的那一段：字、是不是评论
    func semanticPassage(item: Int64, seq: Int64) throws -> Contents.Passage? {
        try semanticIndex.passage(item: item, seq: seq)
    }

    /// 这一小段连同挨着它的几小段，一共最多 Passages.maxCharacters 个字：查证要看前后文，单看一小段会断章取义
    func semanticAround(item: Int64, seq: Int64) throws -> String? {
        guard let own = try semanticIndex.passage(item: item, seq: seq) else { return nil }
        var parts = [own.text], count = own.text.count, sides = [(seq, Int64(1)), (seq, Int64(-1))]
        while !sides.isEmpty {
            var (at, step) = sides.removeFirst()
            at += step
            guard let next = try semanticIndex.passage(item: item, seq: at), next.media == nil, next.comment == own.comment, next.page == own.page,
                  next.text.count <= Passages.short, count + next.text.count < Passages.maxCharacters else { continue }
            if step > 0 { parts.append(next.text) } else { parts.insert(next.text, at: 0) }
            count += next.text.count + 1
            sides.append((at, step))
        }
        return parts.joined(separator: "\n")
    }

    /// 照一句话拆开的几截找到的，最对得上的在前（搜索第 10 张）
    func asked(_ asked: AskedWords, in scope: ItemPages.Scope) throws -> [ItemPages.Asked] {
        try database.pages.asked(asked, in: scope)
    }

    /// 这几条收藏要搜的全部字
    func searchBodies(_ ids: [Int64]) throws -> [Int64: String] {
        try database.search.bodies(ids)
    }

    /// 有没有算好的（一段就算）
    func semanticReady() throws -> Bool {
        try semanticIndex.anyComputed()
    }

    /// 算好向量的有几段
    func semanticComputed() throws -> Int {
        try semanticIndex.computed()
    }

    /// 排着马上算的几条（检查用）
    func semanticQueued() throws -> Int {
        try semanticIndex.queued(urgent: true)
    }

    /// 关掉语义搜索时选了删掉：算好的向量一起删
    func removeSemanticIndex() throws {
        try semanticIndex.removeAll()
        try knowledgeIndex.dropVectors(otherThan: nil)
    }

    /// 删掉了本机那个模型：它算好的一起删，接口算的留着
    func localModelRemoved() throws {
        if try vectorsAreLocal() { try removeSemanticIndex() }
    }

    /// 算好的向量占多少（删掉模型时连它一起腾出来）；一段都没算的空库（几 KB）不算，没下模型时说 0，接口算的不算在本机那个模型头上
    var semanticIndexBytes: Int64 {
        guard (try? vectorsAreLocal()) != false else { return 0 }
        let computed = (try? semanticIndex.computed()) ?? 0
        return computed > 0 ? semanticIndex.bytes : 0
    }

    /// 这个范围里的全部编号（来源、分类、作者、收藏时间、不在废纸篓里；搜索的词不管）
    func ids(in scope: ItemPages.Scope) throws -> Set<Int64> {
        try database.pages.ids(in: scope)
    }
}
