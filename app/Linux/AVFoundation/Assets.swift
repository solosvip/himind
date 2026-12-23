// AVFoundation 的替身：视频文件、截一帧、导出、合成。读的是 MP4 的外壳（ClipShell），说法见 Times.swift
import Foundation

let noVideo = NotOnLinux("解这种视频和声音")

open class AVPartialAsyncProperty<Root>: @unchecked Sendable {}
public final class AVAsyncProperty<Root, Value>: AVPartialAsyncProperty<Root>, @unchecked Sendable {
    let read: (Root) throws -> Value
    init(_ read: @escaping (Root) throws -> Value) { self.read = read }
}

public protocol AVAsynchronousKeyValueLoading {}
extension AVAsynchronousKeyValueLoading {
    public func load<Value>(_ one: AVAsyncProperty<Self, Value>) async throws -> Value { try one.read(self) }
    public func load<A, B>(_ one: AVAsyncProperty<Self, A>, _ other: AVAsyncProperty<Self, B>) async throws -> (A, B) {
        (try one.read(self), try other.read(self))
    }
}

extension AVPartialAsyncProperty where Root: AVAsset {
    public static var duration: AVAsyncProperty<Root, CMTime> { .init { CMTime(seconds: try $0.shell().seconds, preferredTimescale: 1000) } }
    public static var tracks: AVAsyncProperty<Root, [AVAssetTrack]> {
        .init { asset in
            let shell = try asset.shell()
            return shell.tracks.map { AVAssetTrack($0, of: shell) }
        }
    }
    public static var isPlayable: AVAsyncProperty<Root, Bool> { .init { try !$0.shell().tracks.isEmpty } }
}

extension AVPartialAsyncProperty where Root: AVAssetTrack {
    public static var naturalSize: AVAsyncProperty<Root, CGSize> { .init { $0.inside.size } }
    public static var preferredTransform: AVAsyncProperty<Root, CGAffineTransform> { .init { $0.inside.transform } }
    public static var timeRange: AVAsyncProperty<Root, CMTimeRange> { .init { CMTimeRange(start: .zero, duration: $0.length) } }
}

open class AVAsset: AVAsynchronousKeyValueLoading, @unchecked Sendable {
    init() {}
    func shell() throws -> ClipShell { throw noVideo }
    public func loadTracks(withMediaType type: AVMediaType) async throws -> [AVAssetTrack] {
        let shell = try shell()
        return shell.tracks.filter { $0.type == type }.map { AVAssetTrack($0, of: shell) }
    }
}

public final class AVURLAsset: AVAsset, @unchecked Sendable {
    public let url: URL
    public init(url: URL) { self.url = url }
    override func shell() throws -> ClipShell { try ClipShell(reading: url) }
}

open class AVAssetTrack: AVAsynchronousKeyValueLoading, @unchecked Sendable {
    var inside: ClipShell.Track
    var whole: ClipShell
    init(_ track: ClipShell.Track, of whole: ClipShell) { (inside, self.whole) = (track, whole) }
    public var mediaType: AVMediaType { inside.type }
    var length: CMTime { CMTime(seconds: inside.seconds, preferredTimescale: 1000) }
}

public final class AVMutableCompositionTrack: AVAssetTrack, @unchecked Sendable {
    public var preferredTransform: CGAffineTransform {
        get { inside.transform }
        set { inside.transform = newValue }
    }
    public func insertTimeRange(_ range: CMTimeRange, of track: AVAssetTrack, at start: CMTime) throws {
        guard range.duration.seconds > 0 else { throw noVideo }
        inside.seconds = start.seconds + min(range.duration.seconds, track.inside.seconds)
        inside.size = track.inside.size
        whole = track.whole
    }
}

public final class AVMutableComposition: AVAsset, @unchecked Sendable {
    private var added: [AVMutableCompositionTrack] = []
    override public init() {}
    public func addMutableTrack(withMediaType type: AVMediaType, preferredTrackID: CMPersistentTrackID) -> AVMutableCompositionTrack? {
        added.append(AVMutableCompositionTrack(ClipShell.Track(type: type, seconds: 0), of: ClipShell()))
        return added.last
    }
    override func shell() throws -> ClipShell {
        var shell = ClipShell()
        shell.tracks = added.filter { $0.inside.seconds > 0 }.map(\.inside)
        shell.seconds = shell.tracks.map(\.seconds).max() ?? 0
        let contents = added.compactMap(\.whole.content)
        shell.content = ClipShell.Content(frames: contents.flatMap(\.frames), quiet: contents.flatMap(\.quiet))
        return shell
    }
}

public final class AVAssetImageGenerator: @unchecked Sendable {
    public var appliesPreferredTrackTransform = false
    public var requestedTimeToleranceBefore = CMTime.zero
    public var requestedTimeToleranceAfter = CMTime.zero
    public var maximumSize = CGSize.zero
    private let asset: AVAsset
    public init(asset: AVAsset) { self.asset = asset }

    /// 假视频那一刻是什么颜色，就回一张那个颜色的图；真视频的画面解不开
    public func image(at time: CMTime) async throws -> (image: CGImage, actualTime: CMTime) {
        let shell = try asset.shell()
        guard let track = shell.tracks.first(where: { $0.type == .video }), let frames = shell.content?.frames,
              let frame = frames.last(where: { $0.at <= time.seconds }) ?? frames.first else { throw noVideo }
        var (width, height) = (Double(track.size.width), Double(track.size.height))
        if maximumSize.width > 0, maximumSize.height > 0 {
            let scale = min(1, Double(maximumSize.width) / width, Double(maximumSize.height) / height)
            (width, height) = ((width * scale).rounded(), (height * scale).rounded())
        }
        let count = Int(width) * Int(height)
        let pixels = [UInt8](unsafeUninitializedCapacity: count * 4) { all, made in
            for at in 0..<count { (all[at * 4], all[at * 4 + 1], all[at * 4 + 2], all[at * 4 + 3]) = (frame.red, frame.green, frame.blue, 255) }
            made = count * 4
        }
        let image = CGImage(width: Int(width), height: Int(height), alphaInfo: .noneSkipLast, pixels: pixels)
        return (image, CMTime(seconds: frame.at, preferredTimescale: 600))
    }
}

public let AVAssetExportPresetAppleM4A = "AVAssetExportPresetAppleM4A"
public let AVAssetExportPresetPassthrough = "AVAssetExportPresetPassthrough"

/// 导出：只要声音时截出那一段；原样时整份换个壳。目标已经有文件就算没成，和 Mac 上一样
public final class AVAssetExportSession: @unchecked Sendable {
    public var timeRange: CMTimeRange?
    private let asset: AVAsset, onlySound: Bool
    public init?(asset: AVAsset, presetName: String) { (self.asset, onlySound) = (asset, presetName == AVAssetExportPresetAppleM4A) }

    public func export(to url: URL, as type: AVFileType) async throws {
        try Task.checkCancellation()
        var shell = try asset.shell()
        if onlySound || type == .m4a { shell = shell.sound(from: timeRange?.start.seconds ?? 0, seconds: timeRange?.duration.seconds ?? shell.seconds) }
        guard !shell.tracks.isEmpty else { throw noVideo }
        try shell.data().write(to: url, options: .withoutOverwriting)
    }
}
