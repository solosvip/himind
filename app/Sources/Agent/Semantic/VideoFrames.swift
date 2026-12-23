import AVFoundation
import Foundation
import ImageIO
import UniformTypeIdentifiers

// 视频、动图的画面拿去算向量（搜索第 07 张，推特这条线第 20 张测的：每 2 秒截一张、每张当一张图片算最准，还知道是第几秒）：
// 截每 2 秒正中那一下，记成这 2 秒的开头（搜到从这一秒放，那个画面就在眼前这两秒里）；不到 2 秒的动图截一张，记成第 0 秒。
// 长视频也照每 2 秒（实测每 4 秒一张漏掉一闪而过的），M1 Max 上一分钟的视频约算 54～65 秒。
// 最长的一边不超过 1280：下的视频多是 720p，等于不缩。缩到 960 快约 1.7 倍，可画面上的小字搜得差（待定第 61 张，别只为了快再改小）。
// 截下的存成 JPEG 放在给的文件夹里（向量服务照路径读），由叫的地方用完删掉。
// 电脑忙的时候一张都截不出来、过一会儿又截得出（系统的视频解码器一时都占着，AVError.decoderTemporarilyUnavailable）：有画面的视频隔一会儿再截两回。
// 原来一回没截出就算了，这个视频从此按画面搜不到，也不会再补（2026-12-23 CI 忙得厉害时碰到）。
enum VideoFrames {
    struct Frame: Sendable, Equatable {
        let second: Int
        let file: URL
    }

    struct Failure: Error, CustomStringConvertible {
        let description: String
    }

    static let every = 2
    /// 截下来最长的一边多少像素（原来就小的不放大）
    static let side = 1280

    /// 截哪几下：截的那一下（秒）、记成第几秒
    static func times(duration: Double) -> [(at: Double, second: Int)] {
        guard duration.isFinite, duration > 0 else { return [] }
        return stride(from: 0, to: duration, by: Double(every)).map { start in
            (at: (start + min(start + Double(every), duration)) / 2, second: Int(start))
        }
    }

    /// 一张都没截出来时，隔多久再截（截几回就是这里几个加一）
    static let retries: [Duration] = [.seconds(2), .seconds(10)]

    /// 截好放进 folder；截不出来的那一下跳过，一张都截不出来报错。image 是怎么截一下（检查里换成头几回截不出的）
    static func extract(_ video: URL, into folder: URL, retries: [Duration] = retries, image: Take? = nil) async throws -> [Frame] {
        let asset = AVURLAsset(url: video)
        let duration: Double, hasPicture: Bool
        do {
            duration = try await asset.load(.duration).seconds
            hasPicture = try await !asset.loadTracks(withMediaType: .video).isEmpty
        } catch {
            throw Failure(description: "无法读取视频 \(video.lastPathComponent)，文件可能已损坏")
        }
        let times = times(duration: duration)
        guard hasPicture, !times.isEmpty else { throw Failure(description: "视频 \(video.lastPathComponent) 只有声音，没有画面") }
        var tried = 0, why: (any Error)?
        for wait in [.zero] + retries {
            try await Task.sleep(for: wait)
            let (frames, problem) = try await once(times, into: folder, image: image ?? taking(asset))
            if !frames.isEmpty { return frames }
            (tried, why) = (tried + 1, problem)
            if (problem as? AVError)?.code == .decoderNotFound { break }  // 这台 Mac 解不了这种编码（比如 M1 上的 AV1）：再截也一样
        }
        throw Failure(description: "无法从视频 \(video.lastPathComponent) 中截取画面（已尝试 \(tried) 次）：\(why.map { "\($0)" } ?? "存不成图片")")
    }

    /// 截视频里某一秒的画面
    typealias Take = (_ at: CMTime) async throws -> CGImage

    private static func taking(_ asset: AVAsset) -> Take {
        let generator = AVAssetImageGenerator(asset: asset)
        generator.appliesPreferredTrackTransform = true
        // 不要求正好那一下：前后半秒里最近的一帧就行（快得多，还是这 2 秒里的画面）
        generator.requestedTimeToleranceBefore = CMTime(seconds: 0.5, preferredTimescale: 600)
        generator.requestedTimeToleranceAfter = CMTime(seconds: 0.5, preferredTimescale: 600)
        generator.maximumSize = CGSize(width: side, height: side)
        return { try await generator.image(at: $0).image }
    }

    /// 从头截一遍：截出来的，和最后一下没截出是为什么
    private static func once(_ times: [(at: Double, second: Int)], into folder: URL, image take: Take) async throws -> ([Frame], (any Error)?) {
        var frames: [Frame] = [], problem: (any Error)?
        for time in times {
            try Task.checkCancellation()
            let image: CGImage
            do { image = try await take(CMTime(seconds: time.at, preferredTimescale: 600)) } catch {
                problem = error
                continue
            }
            let file = folder.appending(path: "\(time.second).jpg")
            guard let destination = CGImageDestinationCreateWithURL(file as CFURL, UTType.jpeg.identifier as CFString, 1, nil) else { continue }
            CGImageDestinationAddImage(destination, image, [kCGImageDestinationLossyCompressionQuality: 0.9] as CFDictionary)
            if CGImageDestinationFinalize(destination) { frames.append(Frame(second: time.second, file: file)) }
        }
        return (frames, problem)
    }
}
