// AVFoundation 的替身。Linux 上没有苹果的音视频那一套：时间照样算；视频文件只读得懂外壳（ClipShell.swift），
// 检查里的假视频按那个外壳造，取声音、切段、截画面、合成都走得通；真的解码、转码在 Mac 上查。
@_exported import CoreGraphics
import Foundation

public typealias CMTimeValue = Int64
public typealias CMTimeScale = Int32
public typealias CMPersistentTrackID = Int32
public let kCMPersistentTrackID_Invalid: CMPersistentTrackID = 0

public struct CMTime: Hashable, Sendable {
    public var value: CMTimeValue
    public var timescale: CMTimeScale
    public static let zero = CMTime(value: 0, timescale: 1)

    public init(value: CMTimeValue, timescale: CMTimeScale) { (self.value, self.timescale) = (value, timescale) }

    public init(seconds: Double, preferredTimescale: CMTimeScale) {
        self.init(value: CMTimeValue((seconds * Double(preferredTimescale)).rounded()), timescale: preferredTimescale)
    }

    public var seconds: Double { Double(value) / Double(timescale) }
}

public func CMTimeMinimum(_ one: CMTime, _ other: CMTime) -> CMTime { one.seconds <= other.seconds ? one : other }

public struct CMTimeRange: Hashable, Sendable {
    public var start: CMTime
    public var duration: CMTime
    public init(start: CMTime, duration: CMTime) { (self.start, self.duration) = (start, duration) }
    public init(start: CMTime, end: CMTime) {
        self.init(start: start, duration: CMTime(seconds: end.seconds - start.seconds, preferredTimescale: max(start.timescale, end.timescale)))
    }
}

public struct AVMediaType: Hashable, Sendable {
    let name: String
    public static let video = AVMediaType(name: "vide")
    public static let audio = AVMediaType(name: "soun")
}

public struct AVFileType: Hashable, Sendable {
    let name: String
    public static let mp4 = AVFileType(name: "public.mpeg-4")
    public static let m4a = AVFileType(name: "com.apple.m4a-audio")
}

public struct AVError: Error, Hashable, Sendable {
    public enum Code: Int, Sendable { case unknown = -11800, decoderNotFound = -11833, decoderTemporarilyUnavailable = -11839 }
    public let code: Code
    public init(_ code: Code) { self.code = code }
}
