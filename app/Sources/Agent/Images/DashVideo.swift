import AVFoundation
import Foundation

// DASH 清单的视频（Reddit这条线第 04 张）：Reddit 的视频画面和声音分开放（v.redd.it/<编号>/DASHPlaylist.mpd 列着各档，
// 画面 CMAF_720.mp4 这样、声音 CMAF_AUDIO_128.mp4 这样，都不带签名、不登录取得到；2026-12-17 在一条公开视频上核对过，都是 H.264 和 AAC）。
// 下的时候（MediaFetcher）先要清单，这里挑一档画面、一档声音，各下一份以后原样合成一个 mp4（不重新压，几秒就好），在别处也能直接放。
// 没有声音的视频清单里只有画面那组，只下画面。挑档：平时要最清楚的；只为转文字临时拿一份的（地址后面带 #smallest）要最小的。
// 画面只挑 mp4 能原样装下、Mac 放得了的（H.264、HEVC；VP9、AV1 这种跳过），一档都没有就算没下成。
enum DashVideo {
    static let manifestName = "DASHPlaylist.mpd"
    /// 地址后面带这个：只为转文字临时拿，要最小的那档（SpeechVideo.smallest）
    static let smallestMark = "smallest"

    /// 要下的那份清单：地址（去掉 # 后面）、要不要最小的；不是 DASH 清单是 nil
    struct Manifest: Equatable {
        let url: URL
        let smallest: Bool

        init?(_ address: String) {
            guard var parts = URLComponents(string: address), ["http", "https"].contains(parts.scheme),
                  parts.path.hasSuffix("/" + DashVideo.manifestName) else { return nil }
            smallest = parts.fragment == DashVideo.smallestMark
            parts.fragment = nil
            guard let url = parts.url else { return nil }
            self.url = url
        }
    }

    /// 挑好的两份：画面、声音（没有声音的视频是 nil）
    struct Pick: Equatable {
        let video: URL
        let audio: URL?
    }

    /// 清单里挑一档画面、一档声音；读不懂、没有能用的画面是 nil
    static func pick(_ listing: Data, base: URL, smallest: Bool) -> Pick? {
        let reader = Reader()
        let parser = XMLParser(data: listing)
        parser.delegate = reader
        guard parser.parse() else { return nil }
        let ordered = { (one: Reader.Representation, other: Reader.Representation) in
            (one.height, one.bandwidth) < (other.height, other.bandwidth)
        }
        let pictures = reader.found.filter { $0.isVideo && playable($0.codecs) }
        let sounds = reader.found.filter { $0.isAudio }
        let video = smallest ? pictures.min(by: ordered) : pictures.max(by: ordered)
        let audio = smallest ? sounds.min(by: ordered) : sounds.max(by: ordered)
        guard let video, let videoURL = URL(string: video.file, relativeTo: base)?.absoluteURL else { return nil }
        return Pick(video: videoURL, audio: audio.flatMap { URL(string: $0.file, relativeTo: base)?.absoluteURL })
    }

    /// mp4 原样装得下、Mac 放得了的画面：H.264、HEVC；清单没写是哪种的也试试
    private static func playable(_ codecs: String) -> Bool {
        codecs.isEmpty || ["avc1", "avc3", "hvc1", "hev1"].contains { codecs.hasPrefix($0) }
    }

    struct Failure: Error, CustomStringConvertible {
        let description: String
    }

    /// 画面那份和声音那份原样合成一个 mp4（不重新压）：时长照画面，声音长出来的截掉。
    /// length 是画面最多要多长：YouTube 的画面文件头上的时长是错的（YouTubeVideoFile），照声音的真实时长截
    static func mux(video: URL, audio: URL, to output: URL, length: CMTime? = nil) async throws {
        let picture = AVURLAsset(url: video)
        let sound = AVURLAsset(url: audio)
        guard let visual = try await picture.loadTracks(withMediaType: .video).first else { throw Failure(description: "画面那份里没有画面") }
        let whole = try await visual.load(.timeRange)
        let span = length.map { CMTimeRange(start: whole.start, duration: CMTimeMinimum(whole.duration, $0)) } ?? whole
        let composition = AVMutableComposition()
        guard let track = composition.addMutableTrack(withMediaType: .video, preferredTrackID: kCMPersistentTrackID_Invalid) else {
            throw Failure(description: "合成时加不进画面")
        }
        try track.insertTimeRange(span, of: visual, at: .zero)
        track.preferredTransform = try await visual.load(.preferredTransform)
        if let audible = try await sound.loadTracks(withMediaType: .audio).first {
            let heard = try await audible.load(.timeRange)
            let length = CMTimeMinimum(span.duration, heard.duration)
            let voice = composition.addMutableTrack(withMediaType: .audio, preferredTrackID: kCMPersistentTrackID_Invalid)
            try voice?.insertTimeRange(CMTimeRange(start: heard.start, duration: length), of: audible, at: .zero)
        }
        guard let export = AVAssetExportSession(asset: composition, presetName: AVAssetExportPresetPassthrough) else {
            throw Failure(description: "合成不了这种视频")
        }
        try await export.export(to: output, as: .mp4)
    }

    /// 读清单：每个 Representation 记下是画面还是声音（它自己或外面 AdaptationSet 写的）、高、码率、编码、BaseURL
    private final class Reader: NSObject, XMLParserDelegate {
        struct Representation {
            var kind = ""
            var height = 0
            var bandwidth = 0
            var codecs = ""
            var file = ""

            var isVideo: Bool { kind.hasPrefix("video") && !file.isEmpty }
            var isAudio: Bool { kind.hasPrefix("audio") && !file.isEmpty }
        }

        var found: [Representation] = []
        private var setKind = ""
        private var current: Representation?
        private var text = ""

        func parser(_ parser: XMLParser, didStartElement name: String, namespaceURI: String?, qualifiedName: String?,
                    attributes: [String: String] = [:]) {
            switch name {
            case "AdaptationSet":
                setKind = attributes["contentType"] ?? attributes["mimeType"] ?? ""
            case "Representation":
                current = Representation(kind: attributes["mimeType"] ?? attributes["contentType"] ?? setKind,
                                         height: Int(attributes["height"] ?? "") ?? 0, bandwidth: Int(attributes["bandwidth"] ?? "") ?? 0,
                                         codecs: attributes["codecs"] ?? "")
            case "BaseURL":
                text = ""
            default:
                break
            }
        }

        func parser(_ parser: XMLParser, foundCharacters string: String) { text += string }

        func parser(_ parser: XMLParser, didEndElement name: String, namespaceURI: String?, qualifiedName: String?) {
            switch name {
            case "BaseURL":
                current?.file = text.trimmingCharacters(in: .whitespacesAndNewlines)
            case "Representation":
                if let current { found.append(current) }
                current = nil
            case "AdaptationSet":
                setKind = ""
            default:
                break
            }
        }
    }
}
