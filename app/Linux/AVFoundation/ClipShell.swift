// AVFoundation 的替身：视频文件的「外壳」。Linux 上解不开画面和声音，但 MP4 的外壳读得懂：多长、有几条画面和声音、多宽多高。
// 检查里的假视频照同一种外壳造，画面只记每一帧是什么颜色，声音只记哪几段不出声（记在 himd 那一格里），
// 所以「取声音、切段、截画面、合成」这些事在 Linux 上走得通；真的解码、转码留在 Mac 上查。
import Foundation

public struct ClipShell: Sendable {
    struct Track: Sendable {
        var type: AVMediaType
        var seconds: Double
        var size = CGSize.zero
        var transform = CGAffineTransform.identity
    }
    /// 假视频另记的：每帧从第几秒开始、什么颜色；不出声的几段
    struct Content: Codable, Sendable {
        struct Frame: Codable, Sendable { var at: Double, red: UInt8, green: UInt8, blue: UInt8 }
        var frames: [Frame] = []
        var quiet: [[Double]] = []
    }

    var seconds = 0.0
    var tracks: [Track] = []
    var content: Content?

    /// 只有画面的一段
    public static func picture(width: Int, height: Int, frames: Int, perSecond: Int, color: (Int) -> (red: UInt8, green: UInt8, blue: UInt8)) -> Data {
        var shell = ClipShell()
        shell.seconds = Double(frames) / Double(perSecond)
        shell.tracks = [Track(type: .video, seconds: shell.seconds, size: CGSize(width: width, height: height))]
        shell.content = Content(frames: (0..<frames).map {
            let (red, green, blue) = color($0)
            return .init(at: Double($0) / Double(perSecond), red: red, green: green, blue: blue)
        })
        return shell.data()
    }

    /// 只有声音的一段
    public static func sound(seconds: Double, quiet: [Range<Double>]) -> Data {
        var shell = ClipShell()
        shell.seconds = seconds
        shell.tracks = [Track(type: .audio, seconds: seconds)]
        shell.content = Content(quiet: quiet.map { [$0.lowerBound, $0.upperBound] })
        return shell.data()
    }

    /// 只留声音，截中间一段
    func sound(from start: Double, seconds length: Double) -> ClipShell {
        var part = ClipShell()
        part.seconds = max(0, min(length, seconds - start))
        part.tracks = tracks.filter { $0.type == .audio }.map { Track(type: .audio, seconds: min(part.seconds, max(0, $0.seconds - start))) }
        let quiet = (content?.quiet ?? []).map { [max(0, $0[0] - start), min(part.seconds, $0[1] - start)] }.filter { $0[0] < $0[1] }
        part.content = Content(quiet: quiet)
        return part
    }
}

// MARK: - 读

extension ClipShell {
    init(reading url: URL) throws {
        guard let data = try? Data(contentsOf: url, options: .mappedIfSafe),
              let moov = Self.boxes([UInt8](data)).first(where: { $0.name == "moov" }) else { throw noVideo }
        for box in Self.boxes(moov.body) {
            switch box.name {
            case "mvhd": seconds = Self.length(box.body)
            case "trak": if let track = Self.track(box.body) { tracks.append(track) }
            case "himd": content = try? JSONDecoder().decode(Content.self, from: Data(box.body))
            default: break
            }
        }
        if tracks.isEmpty { throw noVideo }
    }

    private struct Box { let name: String, body: [UInt8] }

    private static func number(_ bytes: [UInt8], _ at: Int, _ count: Int) -> Int {
        at + count <= bytes.count ? bytes[at..<(at + count)].reduce(0) { $0 << 8 | Int($1) } : 0
    }

    private static func boxes(_ bytes: [UInt8]) -> [Box] {
        var found: [Box] = [], at = 0
        while at + 8 <= bytes.count {
            var size = number(bytes, at, 4), head = 8
            if size == 1 { (size, head) = (number(bytes, at + 8, 8), 16) }
            if size == 0 { size = bytes.count - at }
            guard size >= head, at + size <= bytes.count else { break }
            found.append(Box(name: String(decoding: bytes[(at + 4)..<(at + 8)], as: UTF8.self), body: Array(bytes[(at + head)..<(at + size)])))
            at += size
        }
        return found
    }

    /// mvhd、mdhd：一秒分几格、一共几格
    private static func length(_ body: [UInt8]) -> Double {
        let long = body.first == 1
        let scale = number(body, long ? 20 : 12, 4)
        return scale > 0 ? Double(number(body, long ? 24 : 16, long ? 8 : 4)) / Double(scale) : 0
    }

    private static func track(_ body: [UInt8]) -> Track? {
        let parts = boxes(body)
        guard let head = parts.first(where: { $0.name == "tkhd" })?.body, let media = parts.first(where: { $0.name == "mdia" }).map({ boxes($0.body) }),
              let kind = media.first(where: { $0.name == "hdlr" })?.body, let length = media.first(where: { $0.name == "mdhd" })?.body else { return nil }
        let name = String(decoding: kind.dropFirst(8).prefix(4), as: UTF8.self)
        guard let type = [AVMediaType.video, .audio].first(where: { $0.name == name }) else { return nil }
        var track = Track(type: type, seconds: Self.length(length))
        let matrix = head.first == 1 ? 52 : 40
        func fixed(_ index: Int) -> Double { Double(Int32(truncatingIfNeeded: number(head, matrix + index * 4, 4))) / 65536 }
        (track.transform.a, track.transform.b, track.transform.c, track.transform.d) = (fixed(0), fixed(1), fixed(3), fixed(4))
        track.size = CGSize(width: fixed(9), height: fixed(10))
        return track
    }
}

// MARK: - 写

extension ClipShell {
    func data() -> Data {
        var moov = Self.box("mvhd", Self.bytes(0, 0, 0, 1000, Int((seconds * 1000).rounded())) + [UInt8](repeating: 0, count: 80))
        for (index, track) in tracks.enumerated() {
            let length = Int((track.seconds * 1000).rounded()), turn = track.transform
            let matrix = [turn.a, turn.b, 0, turn.c, turn.d, 0, 0, 0, 16384].map { Int(Int32($0 * 65536)) }
            let head = Self.bytes(7, 0, 0, index + 1, 0, length, 0, 0, 0, 0) + matrix.flatMap { Self.bytes($0) }
                + Self.bytes(Int(track.size.width) << 16, Int(track.size.height) << 16)
            let media = Self.box("mdhd", Self.bytes(0, 0, 0, 1000, length, 0))
                + Self.box("hdlr", Self.bytes(0, 0) + Array(track.type.name.utf8) + [UInt8](repeating: 0, count: 13))
            moov += Self.box("trak", Self.box("tkhd", head) + Self.box("mdia", media))
        }
        if let content, let json = try? JSONEncoder().encode(content) { moov += Self.box("himd", [UInt8](json)) }
        let filler = [UInt8](repeating: 0x5A, count: 1500)
        return Data(Self.box("ftyp", Array("mp42".utf8) + Self.bytes(1) + Array("mp41mp42isom".utf8)) + Self.box("moov", moov) + Self.box("mdat", filler))
    }

    private static func bytes(_ numbers: Int...) -> [UInt8] {
        numbers.flatMap { number in withUnsafeBytes(of: UInt32(truncatingIfNeeded: number).bigEndian, Array.init) }
    }

    private static func box(_ name: String, _ body: [UInt8]) -> [UInt8] { bytes(body.count + 8) + Array(name.utf8) + body }
}
