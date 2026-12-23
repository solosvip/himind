import Foundation

// 一条收藏里图片、视频那几段的向量（搜索第 07 张）：图片一张一段，原图交给模型（超过约 131 万像素的模型自己缩到这么多）；视频、动图截帧（VideoFrames），一帧一段、记着第几秒。
// 算过的照记号认（Library.mediaKey：位置加大小），文件没换就不再算；视频照它的记号找回上回截的那几帧（Library.frameKey）。
// 读不出来的图、截不出画面的视频这一回不算（记日志），这条收藏别的段照存；向量服务出错整条算不成（SemanticWorker 放到夜里）。
enum MediaVectors {
    typealias Embed = @Sendable ([URL]) async throws -> [[Float]?]

    /// 交给向量服务一回最多几张：几百帧一回交过去，慢的电脑上会等到超时
    static let batch = 50

    /// work 的几段换成最后要存的：字的照 known 拿向量（SemanticWorker 已经算好），图片照记号拿、没有的现算，视频换成一帧一段
    static func expand(_ work: Library.SemanticWork, known: [String: Data], embed: Embed) async throws -> [(passage: Contents.Passage, vector: Data)] {
        var vectors = known
        var seen: Set<String> = []
        let fresh = work.passages.filter { $0.media?.kind == .image && known[$0.text] == nil && seen.insert($0.text).inserted }
        let copies = Scratch.path("原图")
        defer { try? FileManager.default.removeItem(at: copies) }
        let computed = try await inBatches(readable(fresh.map { work.folder.appending(path: $0.media!.path) }, copies: copies), embed)
        for (passage, vector) in zip(fresh, computed) {
            guard let vector else {
                AgentLog.write("语义搜索：第 \(work.job.item) 条的 \(passage.media!.path) 读不出来，这张先不算")
                continue
            }
            vectors[passage.text] = SemanticIndex.encode(vector)
        }
        var result: [(passage: Contents.Passage, vector: Data)] = []
        for passage in work.passages {
            switch passage.media?.kind {
            case nil:
                guard let vector = vectors[passage.text] else { throw Missing(item: work.job.item) }
                result.append((passage, vector))
            case .image:
                if let vector = vectors[passage.text] { result.append((passage, vector)) }
            case .video:
                result += try await frames(of: passage, item: work.job.item, in: work.folder, known: known, embed: embed)
            }
        }
        return result
    }

    struct Missing: Error, CustomStringConvertible {
        let item: Int64
        var description: String { "第 \(item) 条有一段文字的向量计算失败" }
    }

    /// 一个视频的几帧：上回截过、算过的（记号一样）照用，不然截好、算好；截下的画面用完就删
    private static func frames(of video: Contents.Passage, item: Int64, in folder: URL, known: [String: Data],
                               embed: Embed) async throws -> [(passage: Contents.Passage, vector: Data)] {
        guard let media = video.media else { return [] }
        func frame(_ second: Int) -> Contents.Passage {
            Contents.Passage(text: Library.frameKey(video.text, second: second), comment: video.comment,
                             media: Contents.Media(kind: .video, path: media.path, second: second))
        }
        let had = known.compactMap { key, vector in Library.frameSecond(key, of: video.text).map { ($0, vector) } }
        if !had.isEmpty { return had.sorted { $0.0 < $1.0 }.map { (frame($0.0), $0.1) } }

        let work = Scratch.path("画面")
        try FileManager.default.createDirectory(at: work, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: work) }
        let shots: [VideoFrames.Frame]
        do {
            shots = try await VideoFrames.extract(folder.appending(path: media.path), into: work)
        } catch let failure as VideoFrames.Failure {
            AgentLog.write("语义搜索：第 \(item) 条的 \(media.path) 这一回不算画面：\(failure)")
            return []
        }
        let vectors = try await inBatches(shots.map(\.file), embed)
        return zip(shots, vectors).compactMap { shot, vector in vector.map { (frame(shot.second), SemanticIndex.encode($0)) } }
    }

    /// 向量服务读图用 Pillow，读不了苹果的 HEIC，AVIF 看它装的版本：这两种（用户拖进来的照片，电脑上的文件第 02 张）
    /// 先照转正的方向缩成一张 JPEG 交给它。转不出来的照原样交，读不出来走上面「这张先不算」
    private static func readable(_ files: [URL], copies: URL) -> [URL] {
        files.enumerated().map { index, file in
            guard ["heic", "avif"].contains(file.pathExtension.lowercased()) else { return file }
            let copy = copies.appending(path: "\(index).jpg")
            do {
                try FileManager.default.createDirectory(at: copies, withIntermediateDirectories: true)
                try ImageCoder.modelCopy(of: file, to: copy)
                return copy
            } catch {
                AgentLog.write("语义搜索：\(file.lastPathComponent) 转不成模型读得了的图：\(error)")
                return file
            }
        }
    }

    private static func inBatches(_ files: [URL], _ embed: Embed) async throws -> [[Float]?] {
        var all: [[Float]?] = []
        for start in stride(from: 0, to: files.count, by: batch) {
            try Task.checkCancellation()
            all += try await embed(Array(files[start..<min(start + batch, files.count)]))
        }
        return all
    }
}
