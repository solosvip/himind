import Foundation

// 照 OpenAI 写法的 POST /v1/embeddings（docs/adr/0018）：别的程序交一段或几段字，每段拿回一个向量。
// - input 是一段字或几段字（一回最多 maxInputs 段，不能是空的）；照 token 编号交的不收（himind 不对外说它的分词）。
// - encoding_format 收 float 和 base64（OpenAI 的 Python 开发库默认要 base64：小端的 float32 拼起来）。
// - dimensions 只收和模型一样的维数。多收一个可选的 instruction（检索说明，和 himind 按意思搜时一样交给模型）。
// - 一段一段排进这个模型的队（himind 的活能插在中间）；有一段太长整回回错、写明第几段，不截断。
// - 回话照 OpenAI 的样子，多带 version（模型的版本：变了说明旧向量要重建）。
struct EmbeddingsRoute: Sendable {
    static let maxInputs = 64

    struct Asked: Equatable {
        var model: String
        var input: [String]
        var base64: Bool
        var dimensions: Int?
        var instruction: String?
    }

    /// 读正文；不对的照 OpenAI 的样子回 400
    static func read(_ body: Data) throws(OpenAIReply.Failure) -> Asked {
        guard let object = try? JSONSerialization.jsonObject(with: body) as? [String: Any] else {
            throw .badRequest("正文要是 JSON：{\"model\": 模型名, \"input\": 一段字或几段字}")
        }
        guard let model = object["model"] as? String, !model.isEmpty else { throw .badRequest("要写 model（模型名，GET /v1/models 看有哪些）") }
        let input: [String]
        switch object["input"] {
        case let one as String: input = [one]
        case let many as [Any] where many.allSatisfy({ $0 is String }): input = many.compactMap { $0 as? String }
        case is [Any]: throw .badRequest("input 只收文字（一段字或几段字），不收 token 编号")
        default: throw .badRequest("要写 input（一段字或几段字）")
        }
        guard !input.isEmpty else { throw .badRequest("input 是空的") }
        guard input.count <= maxInputs else { throw .badRequest("一回最多交 \(maxInputs) 段，这回有 \(input.count) 段：分几回交") }
        if let empty = input.firstIndex(where: { $0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }) {
            throw .badRequest("input 第 \(empty) 段是空的")
        }
        let format = object["encoding_format"] as? String ?? "float"
        guard ["float", "base64"].contains(format) else { throw .badRequest("encoding_format 只收 float 或 base64") }
        if let instruction = object["instruction"], !(instruction is String) && !(instruction is NSNull) {
            throw .badRequest("instruction 要写一句字（检索说明）")
        }
        return Asked(model: model, input: input, base64: format == "base64", dimensions: object["dimensions"] as? Int,
                     instruction: (object["instruction"] as? String).flatMap { $0.isEmpty ? nil : $0 })
    }

    /// 一段一段算；回话和这回算了几段（记用量）
    static func answer(_ asked: Asked, with model: any SharedEmbedder, card: SharedCard) async throws(OpenAIReply.Failure) -> Response {
        if let dimensions = asked.dimensions, dimensions != card.dimensions {
            throw .badRequest("\(model.id) 的向量是 \(card.dimensions ?? 0) 维，dimensions 只能写这个数或者不写")
        }
        var data: [Item] = []
        var tokens = 0
        for (index, text) in asked.input.enumerated() {
            do {
                let (vector, used) = try await model.embed(text, instruction: asked.instruction)
                data.append(Item(index: index, embedding: asked.base64 ? .base64(Self.base64(vector)) : .floats(vector)))
                tokens += used
            } catch let long as SharedTooLong {
                throw .badRequest("input 第 \(index) 段太长：连检索说明和格式有 \(long.tokens) 个 token，最多 \(long.limit) 个；切短了再交",
                                  code: "context_length_exceeded")
            } catch is CancellationError {
                throw OpenAIReply.Failure(status: 499, message: "请求断开了", type: "invalid_request_error", code: nil)
            } catch let gone as SharedUnavailable {
                throw OpenAIReply.Failure.unavailable(model.id, gone.availability)
            } catch {
                throw OpenAIReply.Failure(status: 500, message: "\(error)", type: "server_error", code: nil)
            }
        }
        return OpenAIReply.encoded(Reply(data: data, model: model.id, usage: .init(promptTokens: tokens, totalTokens: tokens), version: card.version))
    }

    /// 小端的 float32 拼起来再转 base64（OpenAI 开发库照这个解）
    static func base64(_ vector: [Float]) -> String {
        var bytes = Data(capacity: vector.count * 4)
        for value in vector { withUnsafeBytes(of: value.bitPattern.littleEndian) { bytes.append(contentsOf: $0) } }
        return bytes.base64EncodedString()
    }

    private struct Reply: Encodable {
        var object = "list"
        let data: [Item]
        let model: String
        let usage: Usage
        let version: String
    }

    private struct Usage: Encodable {
        let promptTokens: Int
        let totalTokens: Int
    }

    private struct Item: Encodable {
        var object = "embedding"
        let index: Int
        let embedding: Embedding
    }

    private enum Embedding: Encodable {
        case floats([Float])
        case base64(String)

        func encode(to encoder: any Encoder) throws {
            var container = encoder.singleValueContainer()
            switch self {
            case .floats(let values): try container.encode(values)
            case .base64(let text): try container.encode(text)
            }
        }
    }
}
