import Foundation

// 从备份恢复时要整个读大文件的那几样（备份整理待定第 209、211 张）：本机那份原件读不读得出、和取回来的一不一样，取回来这份的校验值，
// 一样大的别的原件内容一不一样。几个 G 要好几秒，超过 10 秒窗口会当后台卡住了重启，所以在资料库那条线外面读好再回来写。
// 读过以后本机那份又变了、又多了要比的，这一条这回不动，下一回重来。
extension Library {
    /// 一个文件读的那一刻什么样子
    struct Stamp: Sendable, Equatable {
        var bytes: Int64
        var modified: Date

        /// 没有这个文件是 nil
        init?(_ file: URL) {
            guard let found = try? FileManager.default.attributesOfItem(atPath: file.path),
                  let bytes = found[.size] as? Int64, let modified = found[.modificationDate] as? Date else { return nil }
            (self.bytes, self.modified) = (bytes, modified)
        }
    }

    /// 取回来的一处先读好的结果
    struct TidyRead: Sendable {
        /// 取回来这一份的校验值
        var hash: String?
        /// 本机那份原件读的时候什么样子；不在是 nil
        var local: Stamp?
        /// 本机那份的修改时间和备份里的一样不一样；一样才比内容（equal），不一样才看读不读得出（readable）
        var sameTime = false
        var equal = false
        var readable = true
        /// 一样大、没记校验值的那几条：内容和取回来的一不一样
        var same: [Int64: Bool] = [:]

        static func original(local: URL, staged: URL) -> TidyRead {
            var read = TidyRead(local: Stamp(local))
            if let mine = read.local, let theirs = Stamp(staged) {
                read.sameTime = BackupCompare.sameTime(mine.modified, theirs.modified)
                if read.sameTime { read.equal = FileContents.equal(local, staged) } else { read.readable = (try? FileDownload.hash(local)) != nil }
            }
            // 本机那份留着的用不上
            if read.local == nil || read.sameTime { read.hash = try? FileDownload.hash(staged) }
            return read
        }

        static func whole(staged: URL, others: [(item: Int64, file: URL)], hashed: Bool) -> TidyRead {
            let same = Dictionary(uniqueKeysWithValues: others.map { ($0.item, FileContents.equal(staged, $0.file)) })
            var read = TidyRead(same: same)
            if hashed { read.hash = try? FileDownload.hash(staged) }
            return read
        }
    }

    /// 一样大、两边没都记校验值的那几条原件：要看内容才知道是不是同一个
    func uncompared(_ record: String) throws -> [(item: Int64, file: URL)] {
        guard let saved = try database.purged.original(record) else { return [] }
        return try database.localFiles.sameSize(saved.bytes).filter { saved.sha256 == nil || $0.sha256 == nil }.map { ($0.item, url(of: $0)) }
    }

    /// taken：取回来的几处。回：第几处 → 读好的结果（只有拖进来的原件、带原件的整条收藏有）
    func readStaged(_ taken: [(id: Int64, file: URL)]) async throws -> [Int64: TidyRead] {
        // 刚彻底删除的，它的校验值可能还在后台算着
        await finishDiscarding()
        var reads: [Int64: TidyRead] = [:]
        for (id, file) in taken {
            guard let spot = try database.tidy.spot(id) else { continue }
            switch spot.place {
            case .original:
                let local = root.appending(path: spot.folder).appending(path: spot.file)
                reads[id] = await Task.detached(priority: .utility) { TidyRead.original(local: local, staged: file) }.value
            case .whole(let record, _):
                guard let saved = try database.purged.original(record) else { continue }
                let staged = file.appending(path: saved.name), others = try uncompared(record)
                // 并过来的：这台彻底删除过一样大的，拿校验值认
                let hashed = try MergeRecords.isMerge(record) && database.purged.holds(bytes: saved.bytes, except: id)
                reads[id] = await Task.detached(priority: .utility) { TidyRead.whole(staged: staged, others: others, hashed: hashed) }.value
            case .none, .newer, .file, .media: continue
            }
        }
        return reads
    }
}
