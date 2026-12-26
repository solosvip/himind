import Foundation
import Shared

// 共享给本机其他程序的那个服务（docs/adr/0018，本地模型共享第 02 张）：后台在 127.0.0.1 的固定端口（正式的 17862）照 OpenAI 的写法收发，
// 别的程序填地址、钥匙、模型名就能用 himind 下好、开着的本地模型。规矩（SharingServer.rules）和本地接口不一样：
// 带 Origin 的（网页里发的）一律不收；收全以后一直等回话（外来的排着可能要很久）；对方断开了，排着的不再算。
// 每个请求先认钥匙（Authorization: Bearer），再看开没开共享，再照路径分：
//   GET /v1/models、GET /v1/models/<模型名>：下好、开着的本地模型，多带哪一类、版本、在不在内存里、约占多少内存，向量模型再带维数、最长多少个 token；
//   POST /v1/embeddings：向量一类（EmbeddingsRoute）；
//   POST /v1/audio/transcriptions：语音识别一类，交音频文件拿回文字（TranscriptionsRoute，本地模型共享第 04 张）。
//   POST /mcp：给其他 AI 看收藏和知识库（MCPDoor，知识库第 07 张），密钥另有一份名单，和用模型的不通用。
// 模型没有、没下载、在 himind 里关着回 404 并说清楚；每回算成了给那个程序记一笔用量。
final class SharingServer: Sendable {
    /// 一回最多收多大的正文：交音频的最多 maxAudioBytes（约 8 小时的 mp3），别的最多 maxBodyBytes（几十段长文字）
    static let maxBodyBytes = 32 << 20
    static let maxAudioBytes = 512 << 20
    static let audioPath = "/v1/audio/transcriptions"

    /// cap 是 HTTPServer 收的上限（正式的是 maxAudioBytes）：交音频的照它，别的再压到 maxBodyBytes
    static let rules = ServerRules(early: { head, cap in
        guard HTTPServer.isLocalName(head.headers["host"]) else { return OpenAIReply.error("himind 只收发给本机（127.0.0.1）的请求", status: 403) }
        if head.headers["origin"] != nil { return OpenAIReply.error("himind 不收网页里发来的请求，只收本机程序的", status: 403) }
        switch head.length {
        case .invalid: return OpenAIReply.error("请求写的正文长度不对", status: 400)
        case .none where head.method == "POST": return OpenAIReply.error("请求没写正文有多长", status: 411)
        case .bytes(let bytes) where bytes > (head.path == audioPath ? cap : min(cap, maxBodyBytes)):
            let most = head.path == audioPath ? "音频一回最多 \(cap >> 20) MB，切成几段交" : "一回最多 \(min(cap, maxBodyBytes) >> 20) MB，分几回交"
            return OpenAIReply.error("正文太大：\(most)", status: 413)
        default: return nil
        }
    }, reject: { message, status in OpenAIReply.error(message, status: status) }, cancelsOnHangUp: true)

    let port: UInt16
    private let server: HTTPServer

    /// 开起来；端口被占着时没有服务，说为什么（后台照常开，设置里写着）
    static func open(port: UInt16, sharing: ModelSharing, models: [any SharedModel], readers: ModelSharing, door: MCPDoor) -> (SharingServer?, String?) {
        do { return (try SharingServer(port: port, sharing: sharing, models: models, readers: readers, door: door), nil) } catch {
            let why = "端口 \(port) 被别的程序占着，别的程序暂时用不了 himind 的本地模型（\(error)）"
            AgentLog.write("共享给本机其他程序：\(why)")
            return (nil, why)
        }
    }

    /// 马上占住端口开始听；端口被占着时报错（HTTPServer.Failure）
    init(port: UInt16, sharing: ModelSharing, models: [any SharedModel], readers: ModelSharing, door: MCPDoor) throws {
        let router = Router(sharing: sharing, models: models, readers: readers, door: door)
        server = try HTTPServer(port: port, maxBodyBytes: Self.maxAudioBytes, rules: Self.rules) { request in await router.handle(request) }
        self.port = server.port
        server.start()
    }

    func stop() {
        server.stop()
    }

    private struct Router: Sendable {
        let sharing: ModelSharing
        let models: [any SharedModel]
        let readers: ModelSharing
        let door: MCPDoor

        func handle(_ request: Request) async -> Response {
            do {
                if request.path == MCPDoor.path { return try await read(request) }
                let program = try await admit(request, to: sharing, off: .sharingOff)
                switch (request.method, request.path) {
                case ("GET", "/v1/models"): return OpenAIReply.encoded(ModelList(data: await listed()))
                case ("GET", let path) where path.hasPrefix("/v1/models/"):
                    let one = try await usable(String(path.dropFirst("/v1/models/".count)))
                    return OpenAIReply.encoded(await Entry(one))
                case ("POST", "/v1/embeddings"):
                    let asked = try EmbeddingsRoute.read(request.body)
                    guard let model = try await usable(asked.model) as? any SharedEmbedder else {
                        throw OpenAIReply.Failure.badRequest("\(asked.model) 不是向量模型", code: "model_not_found")
                    }
                    let reply = try await EmbeddingsRoute.answer(asked, with: model, card: await model.card())
                    try? await sharing.used(program, texts: asked.input.count)
                    return reply
                case ("POST", SharingServer.audioPath):
                    let asked = try TranscriptionsRoute.read(request.body, contentType: request.head.headers["content-type"])
                    guard let model = try await usable(asked.model) as? any SharedTranscriber else {
                        throw OpenAIReply.Failure.badRequest("\(asked.model) 不是语音识别模型", code: "model_not_found")
                    }
                    let (reply, seconds) = try await TranscriptionsRoute.answer(asked, with: model, card: await model.card())
                    try? await sharing.used(program, seconds: Int(seconds.rounded(.up)))
                    return reply
                default:
                    throw OpenAIReply.Failure(status: 404, message: "himind 没有这个接口：\(request.method) \(request.path)", type: "not_found_error",
                                              code: "unknown_url")
                }
            } catch let failure as OpenAIReply.Failure {
                return OpenAIReply.error(failure)
            } catch {
                AgentLog.write("共享给本机其他程序：\(request.method) \(request.path) 出错：\(error)")
                return OpenAIReply.error("himind 出错了，详细信息已记录在后台日志中", status: 500)
            }
        }

        /// 其他 AI 看收藏和知识库（知识库第 07 张）：认它自己那份名单里的密钥，看了一回记一笔
        private func read(_ request: Request) async throws -> Response {
            let reader = try await admit(request, to: readers, off: .readingOff)
            let (reply, used) = await door.answer(request)
            if used { try? await readers.used(reader) }
            return reply
        }

        /// 认钥匙、看开没开：回是哪个程序
        private func admit(_ request: Request, to sharing: ModelSharing, off: OpenAIReply.Failure) async throws -> String {
            let said = request.head.headers["authorization"] ?? ""
            guard said.lowercased().hasPrefix("bearer "), case let key = said.dropFirst("bearer ".count).trimmingCharacters(in: .whitespaces),
                  let program = try await sharing.program(forKey: key) else { throw OpenAIReply.Failure.badKey }
            guard try await sharing.on else { throw off }
            return program
        }

        /// 下好、开着的（模型列表照它列）
        private func listed() async -> [Entry] {
            var entries: [Entry] = []
            for model in models where await model.availability() == .ready { entries.append(await Entry(model)) }
            return entries
        }

        /// 照名字找，下好、开着才算；不然照实说为什么用不了
        private func usable(_ id: String) async throws -> any SharedModel {
            guard let model = models.first(where: { $0.id == id }) else {
                let names = await listed().map(\.id)
                let list = names.isEmpty ? "现在一个都没有：在 himind 的设置「模型」里下载、打开" : "现在能用的：\(names.joined(separator: "、"))"
                throw OpenAIReply.Failure(status: 404, message: "himind 没有叫 \(id) 的模型（\(list)）", type: "not_found_error", code: "model_not_found")
            }
            let availability = await model.availability()
            guard availability == .ready else { throw OpenAIReply.Failure.unavailable(id, availability) }
            return model
        }
    }

    /// 模型列表里的一个（照 OpenAI 的 model 写，多带的几样一般的程序会忽略）
    private struct Entry: Encodable {
        var object = "model"
        let id: String
        let created: Int
        var ownedBy = "himind"
        let kind: String
        let version: String
        let loaded: Bool
        let memoryBytes: Int64
        let dimensions: Int?
        let maxInputTokens: Int?

        init(_ model: any SharedModel) async {
            let card = await model.card()
            id = model.id
            created = card.created
            kind = model.kind.rawValue
            version = card.version
            loaded = card.loaded
            memoryBytes = card.memory
            dimensions = card.dimensions
            maxInputTokens = card.maxInputTokens
        }
    }

    private struct ModelList: Encodable {
        var object = "list"
        let data: [Entry]
    }
}
