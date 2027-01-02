import Foundation
@testable import Agent

// 本机的假 AI 服务（第 1 段第 22 张工单的检查）：照 OpenAI 通用格式回话，不调真接口。
//   POST /v1/chat/completions   密钥是 FakeAIServer.key、模型名是 FakeAIServer.model 才回话，别的照真接口那样回 401、404
//     带 stream 问的照 streams 回：一行行（一个字一行）、不理它照旧一次回完（平常这样）、说不收 stream（400）
//   POST /broken/v1/chat/completions   回 200 但不是 OpenAI 格式
//   POST /v1/audio/transcriptions   语音转文字（视频转文字第 01 张）：multipart 表单，密钥、模型名对了才回；第 n 回回一段「第 n 段」，从 0.25 秒到 0.75 秒
//   POST …/embeddings   把字算成向量（待定第 303 张）：FakeAIServer+Vectors
// 记下每回问了什么（带没带密钥、问的哪个模型、说了什么），检查拿来对。借后台自己的本地服务器来听（只认本机）。
final class FakeAIServer: @unchecked Sendable {
    static let key = "sk-test-0000-good"
    static let model = "fake-model"

    struct Asked: Sendable {
        var authorization: String?
        var model: String?
        var says: [String]
        /// 带的思考深度（reasoning_effort）
        var effort: String?
        /// 跟着带了几张图（写在地址里的那种）
        var pictures = 0
    }

    /// 听了一回语音转文字：带没带密钥、哪个模型、要的哪种回法、交的文件名和多大
    struct Heard: Sendable {
        var authorization: String?
        var model: String?
        var format: String?
        var file: String?
        var bytes: Int
    }

    /// 带 stream 问的怎么回
    enum Streams { case lines, ignored, refused }

    private let lock = NSLock()
    private var log: [Asked] = []
    private var heardLog: [Heard] = []
    private var inFlight = 0
    private var peakInFlight = 0
    private var server: HTTPServer?
    /// 模型照用户说的那句回什么（翻译的检查换掉它）
    var reply: @Sendable (String) -> String = { _ in "好" }
    var streams = Streams.ignored
    /// 带图的一问不收（看不了图的模型）
    var noPictures = false
    /// 语音转文字每回压着多久才回（看后台是不是一次只转一个：压着时同时来几个，peak 就记几个）
    var hold: TimeInterval = 0
    /// 语音转文字没听出话：回空的分段（整理的检查看没听出话的不整理）
    var silent = false
    /// 语音转文字第 n 回听出的那句（翻译文字稿的检查让它说英文，待定第 29 张）
    var said: @Sendable (Int) -> String = { "第 \($0) 段" }

    /// 算向量时谁和谁是一个意思：词 → 第几维（12～19）
    var concepts: [String: Int] = [:]
    /// 算向量时不管什么字都回一样的（分不清意思的模型）
    var blind = false
    /// 算向量时，写着这几个字的不收（内容不让过）
    var spurned: String?
    /// 算过哪些字、带了什么字段
    var embedded: [Embedded] { lock.withLock { embeddedLog } }
    private var embeddedLog: [Embedded] = []
    func log(_ one: Embedded) { lock.withLock { embeddedLog.append(one) } }

    /// 不收：问模型、语音转文字、算向量都回这个状态码和这句原话（服务出错、钱用完了）
    var refuses: (status: Int, said: String)? {
        get { lock.withLock { refusal } }
        set { lock.withLock { refusal = newValue } }
    }
    private var refusal: (status: Int, said: String)?

    func refused() -> Response? { refuses.map { .json(.object(["error": .object(["message": .string($0.said)])]), status: $0.status) } }

    static func start() throws -> FakeAIServer {
        let fake = FakeAIServer()
        let server = try HTTPServer(port: 0, maxBodyBytes: 1 << 20) { [fake] request in fake.answer(request) }
        server.start()
        fake.server = server
        return fake
    }

    var port: UInt16 { server?.port ?? 0 }
    /// 接口地址（写到 /v1 为止，和各家文档里给的一样）
    var base: String { "http://127.0.0.1:\(port)/v1" }
    var asked: [Asked] { lock.withLock { log } }
    var heard: [Heard] { lock.withLock { heardLog } }
    /// 语音转文字最多同时在问几个
    var peak: Int { lock.withLock { peakInFlight } }

    func stop() { server?.stop() }

    private func answer(_ request: Request) -> Response {
        if request.path == "/v1/audio/transcriptions" { return transcribe(request) }
        if request.path.hasSuffix("/embeddings") { return embed(request) }
        let body = (try? JSONValue.parse(request.body)) ?? .null
        let contents = (body["messages"].array ?? []).map { $0["content"] }, parts = contents.flatMap { $0.array ?? [] }
        let says = contents.compactMap { $0.string ?? $0.array?.first?["text"].string }
        let pictures = parts.filter { $0["image_url"]["url"].string?.hasPrefix("data:image/") == true }.count
        let authorization = request.head.headers["authorization"]
        lock.withLock { log.append(Asked(authorization: authorization, model: body["model"].string, says: says, effort: body["reasoning_effort"].string,
                                       pictures: pictures)) }
        guard request.method == "POST" else { return .json(.object(["error": .object(["message": .string("Method Not Allowed")])]), status: 405) }
        if request.path == "/broken/v1/chat/completions" { return .json(.object(["hello": .string("world")])) }
        guard request.path == "/v1/chat/completions" else { return .json(.object(["error": .string("Not Found")]), status: 404) }
        guard authorization == "Bearer \(Self.key)" else {
            return .json(.object(["error": .object(["message": .string("Incorrect API key provided"), "code": .string("invalid_api_key")])]), status: 401)
        }
        if let refused = refused() { return refused }
        if pictures > 0, noPictures { return .json(.object(["error": .object(["message": .string("image input is not supported")])]), status: 400) }
        guard let model = body["model"].string, model == Self.model else {
            return .json(.object(["error": .object(["message": .string("The model `\(body["model"].string ?? "")` does not exist")])]), status: 404)
        }
        // 和 OpenAI 一样：不收的那一档回 400，原话里说是哪一项
        if body["reasoning_effort"].string == "xhigh" {
            let said = "Unsupported value: 'reasoning_effort' does not support 'xhigh' with this model."
            return .json(.object(["error": .object(["message": .string(said)])]), status: 400)
        }
        let streaming = body["stream"] == .bool(true)
        if streaming, streams == .refused {
            return .json(.object(["error": .object(["message": .string("stream is not supported by this model")])]), status: 400)
        }
        let text = reply(says.last ?? "")
        if streaming, streams == .lines { return Self.lines(text) }
        return .json(.object([
            "id": .string("chatcmpl-test"), "object": .string("chat.completion"), "model": .string(model),
            "choices": .array([.object(["index": .int(0), "finish_reason": .string("stop"),
                                        "message": .object(["role": .string("assistant"), "content": .string(text)])])]),
        ]))
    }
}

extension FakeAIServer {
    /// 一个字一行，最后报用了多少、[DONE]（和 OpenAI 的 stream 一样）
    private static func lines(_ text: String) -> Response {
        func event(_ value: JSONValue) -> String { "data: " + String(decoding: (try? value.encoded()) ?? Data(), as: UTF8.self) + "\n\n" }
        let pieces = text.map { event(.object(["choices": .array([.object(["index": .int(0), "delta": .object(["content": .string(String($0))])])])])) }
        let all = pieces.joined() + event(.object(["choices": .array([]), "usage": .object(["total_tokens": .int(9)])])) + "data: [DONE]\n\n"
        return Response(status: 200, headers: [("Content-Type", "text/event-stream")], body: Data(all.utf8))
    }

    /// 语音转文字：照 OpenAI 的格式回 verbose_json（text + segments）
    private func transcribe(_ request: Request) -> Response {
        let form = Self.form(request.body)
        let authorization = request.head.headers["authorization"]
        let heard = Heard(authorization: authorization, model: form["model"], format: form["response_format"], file: form["filename"],
                          bytes: request.body.count)
        let count = lock.withLock { () -> Int in
            heardLog.append(heard)
            inFlight += 1
            peakInFlight = max(peakInFlight, inFlight)
            return heardLog.count
        }
        if hold > 0 { Thread.sleep(forTimeInterval: hold) }
        defer { lock.withLock { inFlight -= 1 } }
        guard authorization == "Bearer \(Self.key)" else {
            return .json(.object(["error": .object(["message": .string("Incorrect API key provided"), "code": .string("invalid_api_key")])]), status: 401)
        }
        guard form["model"] == Self.model else {
            return .json(.object(["error": .object(["message": .string("The model `\(form["model"] ?? "")` does not exist")])]), status: 404)
        }
        if let refused = refused() { return refused }
        guard form["filename"] != nil else { return .json(.object(["error": .object(["message": .string("No file")])]), status: 400) }
        if silent { return .json(.object(["text": .string(""), "segments": .array([])])) }
        let text = said(count)
        return .json(.object([
            "text": .string(text),
            "segments": .array([.object(["id": .int(0), "start": .double(0.25), "end": .double(0.75), "text": .string(" " + text)])]),
        ]))
    }

    /// multipart 表单里的各项（文字的那几项照原样，文件那一项只记文件名，记成 filename）
    private static func form(_ body: Data) -> [String: String] {
        let text = String(decoding: body, as: UTF8.self)
        var fields: [String: String] = [:]
        for part in text.components(separatedBy: "Content-Disposition: form-data; ").dropFirst() {
            guard let name = part.firstMatch(of: /^name="([^"]+)"/)?.1 else { continue }
            if let file = part.firstMatch(of: /filename="([^"]+)"/)?.1 {
                fields["filename"] = String(file)
            } else if let range = part.range(of: "\r\n\r\n") {
                // Swift 把 \r\n 算成一个字，按整个 \r\n 切
                fields[String(name)] = String(part[range.upperBound...]).components(separatedBy: "\r\n").first
            }
        }
        return fields
    }
}

/// 检查用的密钥簿：记在内存里，不碰钥匙串。同一个交给重开的后台，就像钥匙串一直在
final class MemorySecrets: AISecrets, @unchecked Sendable {
    private let lock = NSLock()
    private var keys: [String: String] = [:]

    var all: [String: String] { lock.withLock { keys } }

    func key(for id: String) throws -> String? { lock.withLock { keys[id] } }
    func hasKey(for id: String) throws -> Bool { lock.withLock { keys[id] != nil } }
    func setKey(_ key: String, for id: String) throws { lock.withLock { keys[id] = key } }
    func removeKey(for id: String) throws { _ = lock.withLock { keys.removeValue(forKey: id) } }
}
