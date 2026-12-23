import Foundation
import Shared

// 转出来的字照 OpenAI 的 response_format 写成回话（本地模型共享第 04 张）：
// - json：{"text", "usage"}，多带 model、version；
// - verbose_json：{"task", "language"（小写的英文名）, "duration", "text", "segments": [{id, seek, start, end, text}], "usage"}，多带 model、version；
// - text：整段字；srt、vtt：字幕，一段一条，时间写到毫秒。text、srt、vtt 照 OpenAI 回 text/plain。
// 整段字照 SpeechLanguages.joined 拼（中文、日语之间不加空格）。
enum TranscriptFormats {
    static func response(_ transcript: SharedTranscript, as format: TranscriptionsRoute.Format, model: String, version: String) -> Response {
        let text = SpeechLanguages.joined(transcript.segments.map(\.text), language: transcript.language)
        let usage = Usage(seconds: Int(transcript.duration.rounded(.up)))
        switch format {
        case .json:
            return OpenAIReply.encoded(Plain(text: text, usage: usage, model: model, version: version))
        case .verboseJSON:
            let segments = transcript.segments.enumerated().map { Segment(id: $0.offset, start: $0.element.start, end: $0.element.end, text: $0.element.text) }
            return OpenAIReply.encoded(Verbose(language: transcript.language?.lowercased() ?? "", duration: transcript.duration, text: text,
                                               segments: segments, usage: usage, model: model, version: version))
        case .text:
            return plain(text.isEmpty ? "" : text + "\n")
        case .srt:
            return plain(srt(transcript.segments))
        case .vtt:
            return plain(vtt(transcript.segments))
        }
    }

    /// 1↵00:00:01,500 --> 00:00:03,000↵说的话↵↵
    static func srt(_ segments: [ItemDetail.TranscriptSegment]) -> String {
        segments.enumerated().map { "\($0.offset + 1)\n\(time($0.element.start, ",")) --> \(time($0.element.end, ","))\n\($0.element.text)\n\n" }.joined()
    }

    /// WEBVTT↵↵00:00:01.500 --> 00:00:03.000↵说的话↵↵
    static func vtt(_ segments: [ItemDetail.TranscriptSegment]) -> String {
        "WEBVTT\n\n" + segments.map { "\(time($0.start, ".")) --> \(time($0.end, "."))\n\($0.text)\n\n" }.joined()
    }

    /// 时:分:秒加毫秒，srt 用逗号、vtt 用点隔开毫秒
    static func time(_ seconds: Double, _ mark: String) -> String {
        let total = Int((max(seconds, 0) * 1000).rounded())
        let (hours, minutes, secs, millis) = (total / 3_600_000, total / 60_000 % 60, total / 1000 % 60, total % 1000)
        return String(format: "%02d:%02d:%02d%@%03d", hours, minutes, secs, mark, millis)
    }

    private static func plain(_ text: String) -> Response {
        Response(status: 200, headers: [("Content-Type", "text/plain; charset=utf-8")], body: Data(text.utf8))
    }

    /// 照 OpenAI：转文字按时长记，type 写 duration
    private struct Usage: Encodable {
        var type = "duration"
        let seconds: Int
    }

    private struct Plain: Encodable {
        let text: String
        let usage: Usage
        let model: String
        let version: String
    }

    private struct Verbose: Encodable {
        var task = "transcribe"
        let language: String
        let duration: Double
        let text: String
        let segments: [Segment]
        let usage: Usage
        let model: String
        let version: String
    }

    private struct Segment: Encodable {
        let id: Int
        var seek = 0
        let start: Double
        let end: Double
        let text: String
    }
}
