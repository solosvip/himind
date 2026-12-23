import AVFoundation
import Foundation

// 从视频里取出声音、切成几段（视频转文字第 01 张）：网上的语音识别服务一次最多收 25 MB，一小时的声音存成 AAC 约 60 MB，
// 所以每 chunk 秒切一段（默认 10 分钟，约 10 MB），一段一段交出去，转到几成照转完的时长算。
// 每段是一个 .m4a，写在给的文件夹里，由叫的地方用完删掉。
// 切点不硬切在整 10 分钟上：在它前面 quietWithin 秒（默认 10 秒）里找最安静的那一刻（说话的停顿）下刀，只往前挪、不往后，中间各段照样不超过上限；
// 这一截里没有明显轻下来的（一直有音乐、一直一样响、一直不出声），照原来的点切（待定第 13 张：切在一句话中间，前后两段各剩半个词，都可能听错、漏掉）。
enum AudioChunks {
    struct Chunk: Sendable, Equatable {
        let file: URL
        /// 这一段从视频的第几秒起（转回来的时间戳加上它）
        let offset: Double
        let duration: Double
    }

    struct Failure: Error, CustomStringConvertible, Equatable {
        let description: String
    }

    /// what：读不出来时说的是什么（himind 转视频是「视频」，别的程序交来的是「音频文件」，本地模型共享第 04 张）
    static func split(_ video: URL, every chunk: Double = 600, quietWithin: Double = 10, into folder: URL, what: String = "视频") async throws -> [Chunk] {
        let asset = AVURLAsset(url: video)
        let tracks: [AVAssetTrack]
        let total: Double
        do {
            tracks = try await asset.loadTracks(withMediaType: .audio)
            total = try await asset.load(.duration).seconds
        } catch {
            throw Failure(description: "无法读取\(what)，文件可能已损坏")
        }
        guard !tracks.isEmpty else { throw Failure(description: "此\(what)没有声音") }
        guard total.isFinite, total > 0 else { throw Failure(description: "无法读取\(what)时长，文件可能已损坏") }
        var chunks: [Chunk] = []
        var start = 0.0
        while start < total {
            try Task.checkCancellation()
            // 最后剩不到半秒的并进前一段（AAC 结尾会多出零点几秒，单切一段几乎是空的）
            let last = total - start - chunk < 0.5
            var length = last ? total - start : chunk
            // 最后一段不找（剩下的正好一段长时也是最后一段：找了会在结尾切出零点几秒的一小段）
            if !last, let quiet = quietest(asset, tracks, from: start + chunk - min(quietWithin, chunk / 4), to: start + chunk) {
                length = quiet - start
            }
            let file = folder.appending(path: "\(chunks.count + 1).m4a")
            guard let session = AVAssetExportSession(asset: asset, presetName: AVAssetExportPresetAppleM4A) else {
                throw Failure(description: "无法提取此\(what)的音频")
            }
            session.timeRange = CMTimeRange(start: CMTime(seconds: start, preferredTimescale: 600), duration: CMTime(seconds: length, preferredTimescale: 600))
            do {
                try await session.export(to: file, as: .m4a)
            } catch is CancellationError {
                throw CancellationError()
            } catch {
                throw Failure(description: "无法提取此\(what)的音频：\(error.localizedDescription)")
            }
            chunks.append(Chunk(file: file, offset: start, duration: length))
            start += length
        }
        return chunks
    }

    /// from 到 to 这一截里最安静的那一刻：每 20 毫秒量一回响度（能量），连着 200 毫秒最轻的那一截的正中。
    /// 要比这一截里响的时候（最响的一成那一档）轻十倍以上（能量，约 10 分贝）才算停顿，不然回 nil（照原来的点切）；读不出声音也回 nil。
    /// 不拿中位数比：这一截大半是停顿时，中位数就是安静，停顿反而认不出来。几条声音照导出时那样混成一条再量
    private static func quietest(_ asset: AVAsset, _ tracks: [AVAssetTrack], from: Double, to: Double) -> Double? {
        let rate = 16_000, block = rate / 50, span = 10  // 20 毫秒一块，连着 10 块是 200 毫秒
        guard to - from >= Double(2 * span * block) / Double(rate), let reader = try? AVAssetReader(asset: asset) else { return nil }
        let output = AVAssetReaderAudioMixOutput(audioTracks: tracks, audioSettings: [
            AVFormatIDKey: kAudioFormatLinearPCM, AVSampleRateKey: rate, AVNumberOfChannelsKey: 1,
            AVLinearPCMBitDepthKey: 32, AVLinearPCMIsFloatKey: true, AVLinearPCMIsBigEndianKey: false, AVLinearPCMIsNonInterleaved: false,
        ])
        guard reader.canAdd(output) else { return nil }
        reader.add(output)
        reader.timeRange = CMTimeRange(start: CMTime(seconds: from, preferredTimescale: 600), end: CMTime(seconds: to, preferredTimescale: 600))
        guard reader.startReading() else { return nil }
        defer { reader.cancelReading() }
        var samples: [Float] = []
        var begins: Double?
        while let buffer = output.copyNextSampleBuffer() {
            if begins == nil { begins = CMSampleBufferGetPresentationTimeStamp(buffer).seconds }
            guard let block = CMSampleBufferGetDataBuffer(buffer) else { continue }
            let count = CMBlockBufferGetDataLength(block) / MemoryLayout<Float>.size
            var piece = [Float](repeating: 0, count: count)
            piece.withUnsafeMutableBytes { _ = CMBlockBufferCopyDataBytes(block, atOffset: 0, dataLength: $0.count, destination: $0.baseAddress!) }
            samples += piece
        }
        guard reader.status == .completed, let begins, begins.isFinite else { return nil }
        let loudness = stride(from: 0, to: samples.count - block + 1, by: block).map { offset in
            samples[offset..<(offset + block)].reduce(Float(0)) { $0 + $1 * $1 } / Float(block)
        }
        guard loudness.count >= span else { return nil }
        let loudest = loudness.sorted()[loudness.count * 9 / 10]
        var sum = loudness[0..<span].reduce(0, +), best = sum, at = 0
        for i in span..<loudness.count {
            sum += loudness[i] - loudness[i - span]
            if sum < best { (best, at) = (sum, i - span + 1) }
        }
        guard best / Float(span) < loudest / 10 else { return nil }
        return begins + Double(at * block + span * block / 2) / Double(rate)
    }
}
