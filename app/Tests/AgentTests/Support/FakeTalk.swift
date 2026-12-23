import AVFoundation
import Foundation

// 检查用的「有声音的视频」（视频转文字第 01 张）：一段真的 MP4，只有一条 3 秒的声音（AAC，一个 440Hz 的音），
// 转文字的检查拿它取声音、切段。假图片服务在 /talk/…/a.mp4 回它（FakeImageServer）。
// 所有检查共用这一份、只写一次（和 FakeImageServer 的 clip 一样：并行的检查各写各的，就对不上自己下到的那份了）。
// paused 是另一段：9 秒，第 7.2～7.9 秒不出声（像说话停了一下），看切段时在停顿里下刀；结尾 8.4～8.7 秒又停一下，看最后一段不找停顿。
enum FakeTalk {
    static let seconds = 3
    static let clip = Task { try await make(seconds: seconds) }
    static let pause = 7.2..<7.9
    static let paused = Task { try await make(seconds: 9, quiet: [pause, 8.4..<8.7]) }

    private static let rate = 44_100

    #if os(Linux)
    /// Linux 上编不出真声音：造一个外壳一样、只记哪几段不出声的（app/Linux/AVFoundation/ClipShell.swift）
    private static func make(seconds: Int, quiet: [Range<Double>] = []) async throws -> Data { ClipShell.sound(seconds: Double(seconds), quiet: quiet) }
    #else
    private static func make(seconds: Int, quiet: [Range<Double>] = []) async throws -> Data {
        let file = TestTemp.root.appending(path: "himind-fake-talk-\(UUID().uuidString).mp4")
        defer { try? FileManager.default.removeItem(at: file) }
        let writer = try AVAssetWriter(outputURL: file, fileType: .mp4)
        let input = AVAssetWriterInput(mediaType: .audio, outputSettings: [
            AVFormatIDKey: kAudioFormatMPEG4AAC, AVSampleRateKey: rate, AVNumberOfChannelsKey: 1, AVEncoderBitRateKey: 64_000,
        ])
        writer.add(input)
        writer.startWriting()
        writer.startSession(atSourceTime: .zero)
        var description = AudioStreamBasicDescription(mSampleRate: Double(rate), mFormatID: kAudioFormatLinearPCM,
                                                      mFormatFlags: kLinearPCMFormatFlagIsSignedInteger | kLinearPCMFormatFlagIsPacked,
                                                      mBytesPerPacket: 2, mFramesPerPacket: 1, mBytesPerFrame: 2, mChannelsPerFrame: 1,
                                                      mBitsPerChannel: 16, mReserved: 0)
        var format: CMAudioFormatDescription?
        CMAudioFormatDescriptionCreate(allocator: nil, asbd: &description, layoutSize: 0, layout: nil, magicCookieSize: 0, magicCookie: nil,
                                       extensions: nil, formatDescriptionOut: &format)
        guard let format else { throw Failure() }
        for second in 0..<seconds {
            while !input.isReadyForMoreMediaData { try await Task.sleep(for: .milliseconds(5)) }
            guard let sample = sample(second, format, quiet: quiet) else { throw Failure() }
            input.append(sample)
        }
        input.markAsFinished()
        await writer.finishWriting()
        guard writer.status == .completed else { throw writer.error ?? Failure() }
        return try Data(contentsOf: file)
    }

    /// 第 second 秒的那一秒声音（落在 quiet 里的不出声）
    private static func sample(_ second: Int, _ format: CMAudioFormatDescription, quiet: [Range<Double>]) -> CMSampleBuffer? {
        var samples = (0..<rate).map { at in
            let time = Double(second * rate + at) / Double(rate)
            return quiet.contains { $0.contains(time) } ? 0 : Int16(sin(time * 2 * .pi * 440) * 8000)
        }
        var block: CMBlockBuffer?
        let bytes = rate * 2
        CMBlockBufferCreateWithMemoryBlock(allocator: nil, memoryBlock: nil, blockLength: bytes, blockAllocator: nil, customBlockSource: nil,
                                           offsetToData: 0, dataLength: bytes, flags: kCMBlockBufferAssureMemoryNowFlag, blockBufferOut: &block)
        guard let block else { return nil }
        samples.withUnsafeMutableBytes { _ = CMBlockBufferReplaceDataBytes(with: $0.baseAddress!, blockBuffer: block, offsetIntoDestination: 0, dataLength: bytes) }
        var sample: CMSampleBuffer?
        CMAudioSampleBufferCreateReadyWithPacketDescriptions(allocator: nil, dataBuffer: block, formatDescription: format, sampleCount: rate,
                                                             presentationTimeStamp: CMTime(value: CMTimeValue(second * rate), timescale: CMTimeScale(rate)),
                                                             packetDescriptions: nil, sampleBufferOut: &sample)
        return sample
    }
    #endif

    struct Failure: Error {}
}
