import AVFoundation
import Foundation
import Shared

// 本机模型转文字（视频转文字第 03 张，照 实验/转文字测评 三回测下来定的转法）：Transcriber 交来的每一段声音（AudioChunks 切的 10 分钟 .m4a）——
//   1 转成 16000 Hz 单声道的裸数据，交给语音识别服务（speech_service.py，Qwen3-ASR 1.7B）
//   2 这个视频还不知道语言时：先不告诉它语言，转到头一段有人说话的（最多看 2 分钟）拿它报的语言，记下来，这个视频后面几段照用
//     （一个视频只听一回：中间某段开头引了一句英文，那十分钟也照中文转）；不告诉它语言时会把中文翻成英文、听错的也多 15%
//   3 带上这个语言把整段转一遍；报不出来（2 分钟里都没人说话）就不带，下一段再听。每 30 秒一段，在安静的地方下刀，时间戳照这一段算。
//     一回只交一段（piece：服务每回照同样的切法切、只转第几段，回一共几段）：按意思搜要用内存、叫它停下让路时（本地模型统一管理第 04 张），
//     轮到了只重交停下的那一段，前面转好的不重做
//   4 每段最多 400 个字词单位、加「少重复」，转完把长的复读收成一回（有音乐、尖叫时会复读出几万字；「谢谢谢谢」这种短的不动）
// 每段转之前看一眼本地语音识别还开着没有：转到一半关掉、删掉了，就停在这里说清楚（不把服务又拉起来接着转）。
// 不告诉它视频讲什么、不几段一起转：测下来没好处（实验/转文字测评 第三回）。
struct LocalSpeech: SpeechEngine {
    /// 和设置「模型」里写的同一个名字
    static let label = "Qwen3-ASR 1.7B（本机）"
    var label: String { Self.label }

    /// 每段最长几秒、每段最多出多少个字词单位、少重复多少（第二回：限 400 以后一段都没顶到上限）
    static let chunkSeconds = 30.0
    static let maxTokens = 400
    static let repetitionPenalty = 1.1
    /// 判断语言时最多看几段（2 分钟里没人说话就不告诉它语言）
    static let lookForSpeech = 4

    struct Heard: Decodable, Equatable {
        var start: Double
        var end: Double
        var text: String
        /// 它报的语言（「Chinese」）；这段没人说话是 nil
        var language: String?
    }

    /// 转到一半关掉、删掉了本地语音识别时这个视频怎么说
    static let off = ModelService.Failure(description: "本地语音识别已关闭或删除，未能完成。请在设置的「模型」中开启后重试")

    let service: ModelService
    /// 怎么起语音识别服务，每交一回要一回：本地语音识别关掉、删掉了是 nil
    let launch: @Sendable () async -> ModelService.Launch?
    /// 转之前先照新的版本单补装库（ModelSetup.updateIfNeeded；本地模型统一管理第 02 张）、要不要先补装
    let update: @Sendable () async throws -> Void
    let updateNeeded: @Sendable () async -> Bool

    func session<T: Sendable>(waiting: @escaping @Sendable (String?) async -> Void, _ body: @Sendable () async throws -> T) async throws -> T {
        try await service.session(waiting: waiting, body)
    }

    var wouldWait: String? {
        get async { await service.wouldWait() }
    }

    var needsUpdate: Bool {
        get async { await updateNeeded() }
    }

    func updateIfNeeded() async throws {
        try await update()
    }

    func transcribe(_ audio: URL, language: inout String?) async throws -> [ItemDetail.TranscriptSegment] {
        try await transcribe(audio, language: &language, who: .himind)
    }

    /// 同上，who 是谁交的：别的程序交来的（.outside）每段排在 himind 自己的活后面（本地模型共享第 04 张）
    func transcribe(_ audio: URL, language: inout String?, who: ModelService.Who) async throws -> [ItemDetail.TranscriptSegment] {
        let pcm = audio.deletingPathExtension().appendingPathExtension("f32")
        defer { try? FileManager.default.removeItem(at: pcm) }
        try SpeechAudio.write(audio, to: pcm)
        // 一共几段：交第一回才知道
        var pieces = Int.max
        if language == nil {
            var index = 0
            while index < min(pieces, Self.lookForSpeech), language == nil {
                let probe = try await heard(pcm, piece: index, language: nil, who: who)
                pieces = probe.pieces
                language = probe.heard.first { $0.language != nil && !$0.text.isEmpty }?.language
                index += 1
            }
        }
        var segments: [ItemDetail.TranscriptSegment] = []
        var index = 0
        while index < pieces {
            let reply = try await heard(pcm, piece: index, language: language, who: who)
            pieces = reply.pieces
            segments += reply.heard.compactMap { said in
                let text = Self.collapse(said.text).trimmingCharacters(in: .whitespacesAndNewlines)
                return text.isEmpty ? nil : ItemDetail.TranscriptSegment(start: said.start, end: said.end, text: text)
            }
            index += 1
        }
        return segments
    }

    /// 交给语音识别服务转第 piece 段：language 是 nil 时它自己判断；回这一段转出来的、这个声音一共切成几段
    func heard(_ pcm: URL, piece: Int, language: String?, who: ModelService.Who = .himind) async throws -> (heard: [Heard], pieces: Int) {
        let body = Body(audio: pcm.path, language: language, chunk_seconds: Self.chunkSeconds, max_tokens: Self.maxTokens,
                        repetition_penalty: Self.repetitionPenalty, piece: piece)
        guard let launch = await launch() else { throw Self.off }
        let data: Data
        do {
            data = try await service.post("/transcribe", body, using: launch, failed: "语音识别失败", who: who)
        } catch {
            // 转着的时候关掉了：服务是被停掉的，照实说关掉了
            if await self.launch() == nil { throw Self.off }
            throw error
        }
        guard let reply = try? JSONDecoder().decode(Reply.self, from: data) else {
            throw ModelService.Failure(description: "无法读取语音识别服务返回的内容：\(String(decoding: data.prefix(300), as: UTF8.self))")
        }
        return (reply.segments, reply.pieces)
    }

    /// 复读收成一回：1～20 个字连着重复 4 回以上、合起来超过 30 个字的，只留一回（实验/转文字测评 第二回定的；短的叠字照留）。
    /// 每个位置都找最短的那个复读单位（实验里用的正则先撞上「哈哈哈哈」这种短叠字就跳过去，「哈哈哈哈好」念七遍收不掉）
    static func collapse(_ text: String) -> String {
        let chars = Array(text)
        var kept: [Character] = []
        var at = 0
        while at < chars.count {
            if let (length, times) = loop(chars, at: at) {
                kept += chars[at..<at + length]
                at += length * times
            } else {
                kept.append(chars[at])
                at += 1
            }
        }
        return String(kept)
    }

    /// 从 at 起最短的复读：几个字一回、连着几回；没有是 nil
    private static func loop(_ chars: [Character], at: Int) -> (length: Int, times: Int)? {
        for length in 1...20 where at + length * 4 <= chars.count {
            let unit = chars[at..<at + length]
            var times = 1
            while at + (times + 1) * length <= chars.count, chars[at + times * length..<at + (times + 1) * length] == unit { times += 1 }
            if times >= 4 && times * length > 30 { return (length, times) }
        }
        return nil
    }

    private struct Body: Encodable, Sendable {
        // 服务那边（Python）照这几个名字读
        let audio: String
        let language: String?
        let chunk_seconds: Double
        let max_tokens: Int
        let repetition_penalty: Double
        let piece: Int
    }

    private struct Reply: Decodable {
        let segments: [Heard]
        let pieces: Int
    }
}

/// 声音转成语音识别服务要的样子：16000 Hz、单声道、float32 的裸数据（不带文件头，服务照这个读）
enum SpeechAudio {
    static let sampleRate = 16000.0

    struct Failure: Error, CustomStringConvertible {
        let description: String
    }

    /// 读 audio（AudioChunks 切出来的 .m4a，别的 AVFoundation 读得了的也行），转好写进 output；回有几秒
    @discardableResult
    static func write(_ audio: URL, to output: URL) throws -> Double {
        let file: AVAudioFile
        do { file = try AVAudioFile(forReading: audio) } catch { throw Failure(description: "无法读取音频：\(error.localizedDescription)") }
        let target = AVAudioFormat(commonFormat: .pcmFormatFloat32, sampleRate: sampleRate, channels: 1, interleaved: false)!
        guard let converter = AVAudioConverter(from: file.processingFormat, to: target),
              let input = AVAudioPCMBuffer(pcmFormat: file.processingFormat, frameCapacity: 32_768),
              let piece = AVAudioPCMBuffer(pcmFormat: target, frameCapacity: 16_384) else {
            throw Failure(description: "无法转换音频格式")
        }
        converter.downmix = true
        FileManager.default.createFile(atPath: output.path, contents: nil)
        let out = try FileHandle(forWritingTo: output)
        defer { try? out.close() }
        let reader = Reader(file: file, buffer: input)
        var frames = 0
        while true {
            var problem: NSError?
            let status = converter.convert(to: piece, error: &problem) { _, said in reader.next(said) }
            if status == .error { throw Failure(description: "无法转换音频格式：\(problem?.localizedDescription ?? "")") }
            if piece.frameLength > 0, let samples = piece.floatChannelData?[0] {
                out.write(Data(bytes: samples, count: Int(piece.frameLength) * MemoryLayout<Float>.size))
                frames += Int(piece.frameLength)
            }
            if status == .endOfStream { break }
        }
        return Double(frames) / sampleRate
    }

    /// 一块一块从文件里读给转换器，读完了说「没了」
    private final class Reader {
        let file: AVAudioFile
        let buffer: AVAudioPCMBuffer
        var done = false

        init(file: AVAudioFile, buffer: AVAudioPCMBuffer) {
            self.file = file
            self.buffer = buffer
        }

        func next(_ said: UnsafeMutablePointer<AVAudioConverterInputStatus>) -> AVAudioBuffer? {
            if !done {
                do { try file.read(into: buffer) } catch { done = true }
                if buffer.frameLength == 0 { done = true }
            }
            if done {
                said.pointee = .endOfStream
                return nil
            }
            said.pointee = .haveData
            return buffer
        }
    }
}
