// AVFoundation 的替身：声音那几样。说法见 Times.swift
import Foundation

public let AVFormatIDKey = "AVFormatIDKey"
public let AVSampleRateKey = "AVSampleRateKey"
public let AVNumberOfChannelsKey = "AVNumberOfChannelsKey"
public let AVLinearPCMBitDepthKey = "AVLinearPCMBitDepthKey"
public let AVLinearPCMIsFloatKey = "AVLinearPCMIsFloatKey"
public let AVLinearPCMIsBigEndianKey = "AVLinearPCMIsBigEndianKey"
public let AVLinearPCMIsNonInterleaved = "AVLinearPCMIsNonInterleaved"
public let kAudioFormatLinearPCM: UInt32 = 0x6C70_636D

/// 一段声音：不出声的地方是 0，别的地方是一个固定的音（440 Hz）
func tone(_ shell: ClipShell, from start: Double, count: Int, rate: Double) -> [Float] {
    let quiet = (shell.content?.quiet ?? []).map { $0[0]..<$0[1] }
    return (0..<count).map { index in
        let time = start + Double(index) / rate
        return quiet.contains { $0.contains(time) } ? 0 : Float(sin(time * 2 * .pi * 440) * 0.25)
    }
}

public final class CMSampleBuffer: Sendable {
    let start: Double, samples: [Float]
    init(start: Double, samples: [Float]) { (self.start, self.samples) = (start, samples) }
}
public typealias CMBlockBuffer = CMSampleBuffer
public func CMSampleBufferGetPresentationTimeStamp(_ buffer: CMSampleBuffer) -> CMTime { CMTime(seconds: buffer.start, preferredTimescale: 16_000) }
public func CMSampleBufferGetDataBuffer(_ buffer: CMSampleBuffer) -> CMBlockBuffer? { buffer }
public func CMBlockBufferGetDataLength(_ block: CMBlockBuffer) -> Int { block.samples.count * MemoryLayout<Float>.size }
public func CMBlockBufferCopyDataBytes(_ block: CMBlockBuffer, atOffset: Int, dataLength: Int, destination: UnsafeMutableRawPointer) -> OSStatus {
    block.samples.withUnsafeBytes { destination.copyMemory(from: $0.baseAddress! + atOffset, byteCount: dataLength) }
    return 0
}

public final class AVAssetReaderAudioMixOutput {
    let rate: Double
    var left: [CMSampleBuffer] = []
    public init(audioTracks: [AVAssetTrack], audioSettings: [String: Any]?) { rate = Double(audioSettings?[AVSampleRateKey] as? Int ?? 44_100) }
    public func copyNextSampleBuffer() -> CMSampleBuffer? { left.isEmpty ? nil : left.removeFirst() }
}

public final class AVAssetReader {
    public enum Status: Sendable { case unknown, reading, completed, failed, cancelled }
    public var timeRange: CMTimeRange?
    public private(set) var status = Status.unknown
    private let shell: ClipShell
    private var output: AVAssetReaderAudioMixOutput?
    public init(asset: AVAsset) throws { shell = try asset.shell() }
    public func canAdd(_ output: AVAssetReaderAudioMixOutput) -> Bool { true }
    public func add(_ output: AVAssetReaderAudioMixOutput) { self.output = output }
    public func startReading() -> Bool {
        guard let output else { return false }
        let start = timeRange?.start.seconds ?? 0, length = min(timeRange?.duration.seconds ?? .infinity, shell.seconds - start)
        output.left = [CMSampleBuffer(start: start, samples: tone(shell, from: start, count: max(0, Int(length * output.rate)), rate: output.rate))]
        status = .completed
        return true
    }
    public func cancelReading() {}
}

public typealias AVAudioFrameCount = UInt32
public enum AVAudioCommonFormat: Sendable { case otherFormat, pcmFormatFloat32 }
public enum AVAudioConverterInputStatus: Sendable { case haveData, noDataNow, endOfStream }
public enum AVAudioConverterOutputStatus: Sendable { case haveData, inputRanDry, endOfStream, error }

public final class AVAudioFormat: Sendable {
    let rate: Double
    public init?(commonFormat: AVAudioCommonFormat, sampleRate: Double, channels: UInt32, interleaved: Bool) { rate = sampleRate }
}

open class AVAudioBuffer { init() {} }

public final class AVAudioPCMBuffer: AVAudioBuffer {
    public var frameLength: AVAudioFrameCount = 0
    let capacity: Int
    let samples: UnsafeMutablePointer<Float>
    private let channels: UnsafeMutablePointer<UnsafeMutablePointer<Float>>
    public var floatChannelData: UnsafePointer<UnsafeMutablePointer<Float>>? { UnsafePointer(channels) }

    public init?(pcmFormat: AVAudioFormat, frameCapacity: AVAudioFrameCount) {
        capacity = Int(frameCapacity)
        samples = .allocate(capacity: capacity)
        samples.initialize(repeating: 0, count: capacity)
        channels = .allocate(capacity: 1)
        channels.initialize(to: samples)
    }

    deinit {
        samples.deallocate()
        channels.deallocate()
    }

    func fill(_ values: ArraySlice<Float>) {
        for (at, value) in values.enumerated() { samples[at] = value }
        frameLength = AVAudioFrameCount(values.count)
    }
}

public final class AVAudioFile {
    public let processingFormat = AVAudioFormat(commonFormat: .pcmFormatFloat32, sampleRate: 44_100, channels: 1, interleaved: false)!
    private var left: ArraySlice<Float>
    public init(forReading url: URL) throws {
        let shell = try ClipShell(reading: url)
        guard shell.tracks.contains(where: { $0.type == .audio }) else { throw noVideo }
        left = tone(shell, from: 0, count: Int(shell.seconds * 44_100), rate: 44_100)[...]
    }
    public func read(into buffer: AVAudioPCMBuffer) throws {
        buffer.fill(left.prefix(buffer.capacity))
        left = left.dropFirst(buffer.capacity)
    }
}

/// 换采样率：隔几个取一个，够检查看「多长、有没有声音」
public final class AVAudioConverter {
    public var downmix = false
    private let step: Double
    private var waiting: [Float] = [], next = 0.0, ended = false
    public init?(from: AVAudioFormat, to: AVAudioFormat) { step = from.rate / to.rate }

    public func convert(to buffer: AVAudioBuffer, error: UnsafeMutablePointer<NSError?>?,
                        withInputFrom input: (UInt32, UnsafeMutablePointer<AVAudioConverterInputStatus>) -> AVAudioBuffer?) -> AVAudioConverterOutputStatus {
        guard let out = buffer as? AVAudioPCMBuffer else { return .error }
        var made: [Float] = []
        while made.count < out.capacity {
            if Int(next) < waiting.count {
                made.append(waiting[Int(next)])
                next += step
                continue
            }
            if ended { break }
            next -= Double(waiting.count)
            waiting = []
            var said = AVAudioConverterInputStatus.haveData
            guard let more = input(UInt32(out.capacity), &said) as? AVAudioPCMBuffer, said == .haveData else {
                ended = true
                break
            }
            waiting = Array(UnsafeBufferPointer(start: more.samples, count: Int(more.frameLength)))
        }
        out.fill(made[...])
        return ended && made.count < out.capacity ? .endOfStream : .haveData
    }
}
