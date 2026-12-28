import AVFoundation
import Foundation
import Shared

/// 视频提示词摊成一条胶片，要一格格的画面（提示词第 03 张）：要哪几格照它写的时间段和有多长算好，写在名单里；
/// 窗口要到哪格才从视频里截，和墙上的小图存在一起（PromptPictures.folder）。
enum PromptFrames {
    /// 一格从第几毫秒到第几毫秒
    typealias Span = Range<Int>

    /// 画面多高：墙上最高 164，两倍屏上够清楚
    private static let height = 360
    /// 解视频费事：同时只截这么几格
    private static let gate = Gate(3)

    /// 墙上一格 16:9 是 5 秒，太长的整条也只分 18 格；点开以后那条矮一半，整条要够六格。竖的画面窄，格子跟着多
    static func spans(seconds: Double, width: Int, height: Int, segments: [PromptAPI.Segment]) -> [Span] {
        guard seconds > 0, width > 0, height > 0 else { return [] }
        let one = max(5, seconds / 18), wide = 16.0 / 9 * Double(height) / Double(width)
        return cuts(seconds, segments).flatMap { cut in
            let long = cut.upperBound - cut.lowerBound
            let count = max(1, Int((max(long / one, long / seconds * 6) * wide).rounded()))
            return (0..<count).map { n in
                func edge(_ n: Int) -> Int { Int(((cut.lowerBound + long * Double(n) / Double(count)) * 1000).rounded()) }
                return edge(n)..<max(edge(n) + 1, edge(n + 1))
            }
        }
    }

    /// 照时间段剪成几截，从头接到尾：开头落在视频外面的不算，剩不到两段就不剪；写着的没到头，后面另剪一截。窗口照同一个剪法（web/src/prompt-page/lib/filmCuts.ts）
    static func cuts(_ seconds: Double, _ segments: [PromptAPI.Segment]) -> [Range<Double>] {
        let inside = segments.filter { $0.start < seconds - 0.2 }
        guard inside.count > 1, let first = inside.first, let last = inside.last else { return [0..<seconds] }
        var edges = inside.map(\.start)
        if first.start > 0.3 { edges.insert(0, at: 0) } else { edges[0] = 0 }
        if last.end > last.start, seconds - last.end > 1.5 { edges.append(last.end) }
        return zip(edges, edges.dropFirst() + [seconds]).filter { $0 < $1 }.map { $0..<$1 }
    }

    /// 没有这一格、版本对不上、视频没了是 nil
    static func open(_ id: Int64, _ n: Int, _ span: Span, version: String?, library: Library) async throws -> (file: FileHandle, type: String)? {
        guard let place = try await library.promptFrame(id, n, span, version: version) else { return nil }
        if let made = try? FileHandle(forReadingFrom: place.small) { return (made, "image/webp") }
        return await gate.run {
            // 等的时候别人可能已经截好了
            if let made = try? FileHandle(forReadingFrom: place.small) { return (made, "image/webp") }
            do {
                let frame = try await patiently { try await take(place.file, span) }
                try FileManager.default.createDirectory(at: place.small.deletingLastPathComponent(), withIntermediateDirectories: true)
                try frame.write(to: place.small, options: .atomic)
                return (try FileHandle(forReadingFrom: place.small), "image/webp")
            } catch {
                AgentLog.write("提示词第 \(id) 条第 \(span.lowerBound) 毫秒的画面没截出来：\(error)")
                return nil
            }
        }
    }

    /// 电脑忙的时候，视频解码器一时都占着，过一会儿又截得出（VideoFrames 也碰到过）：隔一会儿再来两回，不然那一格就一直空着。别的毛病再试也一样
    static func patiently<Made>(_ waits: [Duration] = [.zero, .seconds(1), .seconds(4)], _ work: () async throws -> Made) async throws -> Made {
        var problem: any Error = CancellationError()
        for wait in waits {
            try await Task.sleep(for: wait)
            do { return try await work() } catch {
                problem = error
                guard (error as? AVError)?.code == .decoderTemporarilyUnavailable else { break }
            }
        }
        throw problem
    }

    /// 在这一格中间截三张，留编出来最大的那张：糊的、正在换镜头的编出来小
    static func take(_ video: URL, _ span: Span) async throws -> Data {
        let generator = AVAssetImageGenerator(asset: AVURLAsset(url: video))
        generator.appliesPreferredTrackTransform = true
        generator.maximumSize = CGSize(width: height * 8, height: height)
        // 差多少算这一刻：短的格子也不许跑到旁边那格去
        let slack = CMTime(value: CMTimeValue(min(100, span.count / 10)), timescale: 1000)
        (generator.requestedTimeToleranceBefore, generator.requestedTimeToleranceAfter) = (slack, slack)
        var best: Data?, problem: (any Error)?
        for part in [0.35, 0.5, 0.68] {
            do {
                let at = CMTime(value: CMTimeValue(span.lowerBound + Int(Double(span.count) * part)), timescale: 1000)
                let made = try ImageCoder.encode(try await generator.image(at: at).image, quality: ImageCoder.thumbnailQuality)
                if made.count > best?.count ?? 0 { best = made }
            } catch { problem = error }
        }
        guard let best else { throw problem ?? ImageCoder.Failure(description: "截不出画面") }
        return best
    }
}

extension Library {
    /// 只给名单里写着的那几格，别的一律没有
    func promptFrame(_ id: Int64, _ n: Int, _ span: PromptFrames.Span, version: String?) throws -> PromptPictures.Place? {
        guard var place = try promptPicture(id, n, version: version), try database.prompts.frames(of: id, n).contains(span) else { return nil }
        let name = place.small.deletingPathExtension().lastPathComponent + "-\(span.lowerBound)-\(span.upperBound).webp"
        place.small = place.small.deletingLastPathComponent().appending(path: name)
        return place
    }
}
