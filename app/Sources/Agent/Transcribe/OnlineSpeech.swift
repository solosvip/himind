import Foundation
import Shared

/// 转文字的引擎（视频转文字第 01 张）：给一段声音，回带时间戳的分段（秒，从这一段开头算）。
/// 网上的服务（OnlineSpeech）、本机模型（第 03 张）各一种，排队、存法、内容.md 都不管是哪种。
protocol SpeechEngine: Sendable {
    /// 转好了记下是谁转的（待定第 29 张，详情卡片底下写着）：本机模型「Qwen3-ASR 1.7B（本机）」，网上的服务是填的模型名
    var label: String { get }
    /// 转一段声音（一个视频切成的几段按先后交来）。language 是这个视频前面几段听出来的语言，每个视频从 nil 起：
    /// 本机模型还不知道时自己听出来、写回去，后面几段照用（第 03 张）；网上的服务不管它
    func transcribe(_ audio: URL, language: inout String?) async throws -> [ItemDetail.TranscriptSegment]
    /// 一个视频从头转到尾算一件活：本机模型照它和内存统筹打交道（MemoryGate：不在一个视频中间被停掉；内存不够排着时 waiting 说在等谁、轮到了说 nil）
    func session<T: Sendable>(waiting: @escaping @Sendable (String?) async -> Void, _ body: @Sendable () async throws -> T) async throws -> T
    /// 现在开始转的话要不要因为内存排着、等谁做完
    var wouldWait: String? { get async }
    /// 要不要先照新的版本单补装库（himind 升级以后头一回用；本地模型统一管理第 02 张）：视频下面写「在更新库」
    var needsUpdate: Bool { get async }
    /// 转之前：本机模型版本单改过的先补装库，在补装的等它装完；没装成照没转成说
    func updateIfNeeded() async throws
}

/// 网上的服务不占本机内存：直接做，不用等
extension SpeechEngine {
    func session<T: Sendable>(waiting: @escaping @Sendable (String?) async -> Void, _ body: @Sendable () async throws -> T) async throws -> T {
        try await body()
    }

    var wouldWait: String? {
        get async { nil }
    }

    var needsUpdate: Bool {
        get async { false }
    }

    func updateIfNeeded() async throws {}
}

// 网上的语音识别服务：OpenAI 通用格式，POST <接口地址>/audio/transcriptions，multipart 表单交声音文件，
// 要 verbose_json 带分段时间戳的回法（OpenAI、Groq 这些都认）；密钥放在 Authorization: Bearer 里。不通的原因照 AIClient 的说法，另外说是哪一项不对。
// 检查里后台带 --offline 启动，只连得上本机（检查自己开的假服务）。
struct OnlineSpeech: SpeechEngine {
    let url: String
    let model: String
    let key: String?
    let session: URLSession
    /// 一时不通的自己再问
    var again = AskAgain()

    var label: String { model }

    struct Failure: Error, Equatable, CustomStringConvertible {
        let message: String
        var field: TranscribeAPI.Tested.Field?
        /// 是不是暂时的、等多久
        var cause: AIClient.Failure?
        var description: String { message }
    }

    /// 一段十分钟的声音传上去、等它转完可能要好几分钟
    static func session(_ network: URLSessionConfiguration) -> URLSession {
        let configuration = network.copy() as? URLSessionConfiguration ?? network
        configuration.timeoutIntervalForRequest = 300
        configuration.timeoutIntervalForResource = 900
        return URLSession(configuration: configuration)
    }

    /// 接口地址写到 /v1 为止，也认写到 /audio/transcriptions 的；不是 http、https 的不认（照 AIClient 的认法）
    static func endpoint(_ url: String) -> URL? {
        AIClient.endpoint(url, ending: "/audio/transcriptions")
    }

    /// 接口地址不像地址时说的（测试时、存设置时都这么说）
    static let badURL = "接口地址应以 http:// 或 https:// 开头，例如 https://api.openai.com/v1"

    func transcribe(_ audio: URL, language: inout String?) async throws -> [ItemDetail.TranscriptSegment] {
        try await send(try Data(contentsOf: audio), name: audio.lastPathComponent, type: "audio/mp4")
    }

    /// 设置里的「测试」：交一秒钟没声音的 WAV，回得来就算通（转出来是空的也算）
    func test() async -> TranscribeAPI.Tested {
        let started = Date()
        do {
            _ = try await send(Self.silence, name: "test.wav", type: "audio/wav")
            return TranscribeAPI.Tested(ok: true, seconds: Date().timeIntervalSince(started), message: "")
        } catch let failure as Failure {
            return TranscribeAPI.Tested(ok: false, seconds: Date().timeIntervalSince(started), message: failure.message, field: failure.field)
        } catch {
            return TranscribeAPI.Tested(ok: false, seconds: Date().timeIntervalSince(started), message: error.localizedDescription)
        }
    }

    private func send(_ audio: Data, name: String, type: String) async throws -> [ItemDetail.TranscriptSegment] {
        guard let endpoint = Self.endpoint(url) else {
            throw Failure(message: Self.badURL, field: .url)
        }
        guard !model.trimmingCharacters(in: .whitespaces).isEmpty else { throw Failure(message: "请填写模型名，例如 whisper-1", field: .model) }
        let boundary = "himind-\(UUID().uuidString)"
        var request = URLRequest(url: endpoint)
        request.httpMethod = "POST"
        request.setValue("multipart/form-data; boundary=\(boundary)", forHTTPHeaderField: "Content-Type")
        if let key, !key.isEmpty { request.setValue("Bearer \(key)", forHTTPHeaderField: "Authorization") }
        var body = Data()
        func field(_ name: String, _ value: String) {
            body.append(Data("--\(boundary)\r\nContent-Disposition: form-data; name=\"\(name)\"\r\n\r\n\(value)\r\n".utf8))
        }
        field("model", model)
        field("response_format", "verbose_json")
        field("timestamp_granularities[]", "segment")
        body.append(Data("--\(boundary)\r\nContent-Disposition: form-data; name=\"file\"; filename=\"\(name)\"\r\nContent-Type: \(type)\r\n\r\n".utf8))
        body.append(audio)
        body.append(Data("\r\n--\(boundary)--\r\n".utf8))
        request.httpBody = body

        let host = endpoint.host ?? endpoint.absoluteString
        var status = 0
        let asked: Result<JSONValue?, AIClient.Failure> = await again(AskAgain.door(endpoint.host, key, model)) {
            do {
                let (data, response) = try await session.data(for: request)
                status = (response as? HTTPURLResponse)?.statusCode ?? 0
                return status == 200 ? .success(try? JSONValue.parse(data)) : .failure(AIClient.refused(response as? HTTPURLResponse, data))
            } catch {
                status = 0
                guard let error = error as? URLError else { return .failure(.init(message: error.localizedDescription)) }
                return .failure(.init(message: AIClient.reason(error, host: host), temporary: AIClient.offline.contains(error.code) ? .offline : nil,
                                      later: error.code == .timedOut))
            }
        }
        try Task.checkCancellation()
        guard case .success(let reply) = asked else {
            guard case .failure(let failure) = asked, status != 0 else {
                throw Failure(message: asked.failure?.message ?? "", field: .url, cause: asked.failure)
            }
            let aboutModel = failure.message.lowercased().contains("model")
            let field: TranscribeAPI.Tested.Field? = switch status {
            case 401, 403: .key
            case 404: aboutModel ? .model : .url
            case 400, 422: aboutModel ? .model : nil
            default: nil
            }
            throw Failure(message: failure.message, field: field, cause: failure)
        }
        if let segments = reply?["segments"].array {
            return segments.compactMap { segment in
                guard let text = segment["text"].string?.trimmingCharacters(in: .whitespacesAndNewlines), !text.isEmpty else { return nil }
                return ItemDetail.TranscriptSegment(start: segment["start"].number ?? 0, end: segment["end"].number ?? 0, text: text)
            }
        }
        // 不给分段的服务（只回 text）：整段当一段，时间戳从 0 起
        if let text = reply?["text"].string {
            let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
            return trimmed.isEmpty ? [] : [ItemDetail.TranscriptSegment(start: 0, end: 0, text: trimmed)]
        }
        throw Failure(message: "接口返回的内容不是 OpenAI 兼容格式（缺少 segments、text），接口地址通常以 /v1 结尾", field: .url)
    }

    /// 一秒钟没声音的 WAV（16 kHz、单声道、16 位）
    static let silence: Data = {
        let samples = 16_000
        var data = Data()
        func append<T: FixedWidthInteger>(_ value: T) { withUnsafeBytes(of: value.littleEndian) { data.append(contentsOf: $0) } }
        data.append(Data("RIFF".utf8)); append(UInt32(36 + samples * 2)); data.append(Data("WAVEfmt ".utf8))
        append(UInt32(16)); append(UInt16(1)); append(UInt16(1)); append(UInt32(16_000)); append(UInt32(32_000)); append(UInt16(2)); append(UInt16(16))
        data.append(Data("data".utf8)); append(UInt32(samples * 2))
        data.append(Data(count: samples * 2))
        return data
    }()
}
