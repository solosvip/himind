import Foundation

// 照 OpenAI 写法的 POST /v1/audio/transcriptions（docs/adr/0018，本地模型共享第 04 张）：别的程序交一个音频文件，拿回文字。
// - 正文是 multipart/form-data（FormData）：file（音频，带文件名，照扩展名认格式）、model；可选 language（两个字母，SpeechLanguages 换成模型认的）、
//   response_format。prompt、temperature 收下不用（本机模型不吃这两样）；timestamp_granularities 只收 segment（不给每个词的时间）；
//   stream 写 true 的回 400（不一边转一边回：照样回整段，开发库会当成一边回的读坏）。
// - response_format：json（默认：text，多带 model、version）、text、verbose_json（语言、时长、带时间的分段）、srt、vtt。
// - 音频写进临时文件夹交给 SpeechShare（照 himind 转视频那一套切段、排队），转完删掉；回话一律带 usage（几秒）。
struct TranscriptionsRoute: Sendable {
    enum Format: String, Sendable {
        case json, text, srt, vtt
        case verboseJSON = "verbose_json"
    }

    struct Asked: Equatable {
        var model: String
        var audio: Data
        /// 存成临时文件时用的扩展名（照文件名、没有再照类型；都看不出是空的）
        var ending: String
        /// 模型认的写法（Chinese）；nil 由模型自己听
        var language: String?
        var format: Format
    }

    /// 读正文；不对的照 OpenAI 的样子回 400
    static func read(_ body: Data, contentType: String?) throws(OpenAIReply.Failure) -> Asked {
        guard let parts = FormData.parse(body, contentType: contentType) else {
            throw .badRequest("正文要照 multipart/form-data 交：file 是音频文件，model 是模型名（和 OpenAI 的转文字接口一样）")
        }
        let field = { (name: String) in parts.first { $0.name == name }.flatMap { String(data: $0.data, encoding: .utf8) } }
        guard let model = field("model"), !model.isEmpty else { throw .badRequest("要写 model（模型名，GET /v1/models 看有哪些）") }
        guard let file = parts.first(where: { $0.name == "file" }), !file.data.isEmpty else { throw .badRequest("要交 file（音频文件）") }
        var language: String?
        if let asked = field("language"), !asked.trimmingCharacters(in: .whitespaces).isEmpty {
            guard let name = SpeechLanguages.name(for: asked) else {
                let codes = SpeechLanguages.codes.joined(separator: "、")
                throw .badRequest("language 写的 \(asked) 认不出：写两个字母的语言代码（\(codes)；粤语写 yue），或者不写由模型自己听")
            }
            language = name
        }
        let formatText = field("response_format").flatMap { $0.isEmpty ? nil : $0 } ?? Format.json.rawValue
        guard let format = Format(rawValue: formatText) else { throw .badRequest("response_format 只收 json、text、verbose_json、srt、vtt") }
        if field("stream")?.lowercased() == "true" { throw .badRequest("himind 不一边转一边回：stream 不写或者写 false，转完一回给全") }
        let granularities = parts.filter { $0.name.hasPrefix("timestamp_granularities") }.compactMap { String(data: $0.data, encoding: .utf8) }
        if granularities.contains(where: { $0 != "segment" }) {
            throw .badRequest("himind 只给每段的时间、不给每个词的：timestamp_granularities 只收 segment")
        }
        return Asked(model: model, audio: file.data, ending: ending(file.filename, file.contentType), language: language, format: format)
    }

    /// 存下来交给模型转；回回话和音频一共几秒（记用量）
    static func answer(_ asked: Asked, with model: any SharedTranscriber, card: SharedCard) async throws(OpenAIReply.Failure)
        -> (response: Response, seconds: Double) {
        let folder = Scratch.path("外来音频")
        defer { try? FileManager.default.removeItem(at: folder) }
        let transcript: SharedTranscript
        do {
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            let file = folder.appending(path: asked.ending.isEmpty ? "音频" : "音频.\(asked.ending)")
            try asked.audio.write(to: file)
            transcript = try await model.transcribe(file, language: asked.language)
        } catch let bad as SharedBadAudio {
            throw .badRequest("\(bad.reason)。himind 认得 mp3、m4a、aac、wav、aiff、caf、flac 和带声音的 mp4、mov；文件名要带扩展名", code: "invalid_audio")
        } catch is CancellationError {
            throw OpenAIReply.Failure(status: 499, message: "请求断开了", type: "invalid_request_error", code: nil)
        } catch let gone as SharedUnavailable {
            throw OpenAIReply.Failure.unavailable(model.id, gone.availability)
        } catch {
            throw OpenAIReply.Failure(status: 500, message: "\(error)", type: "server_error", code: nil)
        }
        return (TranscriptFormats.response(transcript, as: asked.format, model: model.id, version: card.version), transcript.duration)
    }

    /// 文件名里的扩展名（只留字母数字、最多 5 个字）；没有再照类型猜几种常见的
    static func ending(_ filename: String?, _ contentType: String?) -> String {
        if let name = filename, let dot = name.lastIndex(of: "."), case let ext = name[name.index(after: dot)...].lowercased(),
           (1...5).contains(ext.count), ext.allSatisfy({ $0.isASCII && ($0.isLetter || $0.isNumber) }) { return ext }
        let types = ["audio/mpeg": "mp3", "audio/mp3": "mp3", "audio/mp4": "m4a", "audio/x-m4a": "m4a", "audio/m4a": "m4a", "audio/aac": "aac",
                     "audio/wav": "wav", "audio/x-wav": "wav", "audio/wave": "wav", "audio/flac": "flac", "audio/x-flac": "flac",
                     "audio/aiff": "aiff", "audio/x-aiff": "aiff", "video/mp4": "mp4", "video/quicktime": "mov"]
        let type = contentType?.split(separator: ";").first.map { $0.trimmingCharacters(in: .whitespaces).lowercased() }
        return type.flatMap { types[$0] } ?? ""
    }
}
