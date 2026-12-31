import Foundation
import Shared

// 问接口要向量（待定第 303 张）：OpenAI 通用格式的 POST <接口地址>/embeddings，一段字换回一串数。接哪家都行，断了、嫌快了的由 AIClient 自己再问。
// - 一回最多十段：阿里云百炼一回只收十行。只发 model 和 input：encoding_format、dimensions 有的家不认（Voyage 不收 float）。
// - 问话和收藏的内容，几家要分开写才找得准（Way），照各家官方说明写（2026-12-31 查）；别的家原样送。
// - 回来的照 index 排好，长度自己化成 1：有的家回的不是。
// - 接口不收：先问一句「你好」。你好也不收，是模型名、写法的事，整回算没成；你好收，对半分着送，找出是哪一段。
//   太长的那段截短再送；怎么都不收的（多半是内容不让过）记成一串 0，和谁都不像，不一遍遍送。
struct OnlineVectors: Sendable {
    typealias Failure = AIClient.Failure

    static let batch = 10
    /// 截到这么短还说太长的，不再截
    static let shortest = 200

    let client: AIClient
    let url: String
    let model: String
    let key: String?
    /// 一段该是几个数；还没量过的不知道
    var dimensions: Int?

    /// 几段字各一串数。asking 是拿问话去找（检索说明），nil 是收藏、知识库的内容
    func vectors(_ texts: [String], asking: String?) async throws(Failure) -> [[Float]] {
        var all: [[Float]] = [], proven = false
        for start in stride(from: 0, to: texts.count, by: Self.batch) {
            all += try await some(Array(texts[start..<min(start + Self.batch, texts.count)]), asking, &proven)
        }
        return all
    }

    private func some(_ texts: [String], _ asking: String?, _ proven: inout Bool) async throws(Failure) -> [[Float]] {
        let failure: Failure
        do { return try await once(texts, asking) } catch { failure = error }
        guard let dimensions, failure.temporary == nil, failure.reach != .everything, !Task.isCancelled else { throw failure }
        if !proven {
            _ = try await once(["你好"], asking)
            proven = true
        }
        if texts.count > 1 {
            let half = texts.count / 2
            return try await some(Array(texts[..<half]), asking, &proven) + some(Array(texts[half...]), asking, &proven)
        }
        if failure.reach != .thisOne, texts[0].count > Self.shortest { return try await some([String(texts[0].prefix(texts[0].count / 2))], asking, &proven) }
        AgentLog.write("问接口要向量：有一段（\(texts[0].count) 个字）不收，记成和谁都不像：\(failure.message)")
        return [[Float](repeating: 0, count: dimensions)]
    }

    /// 送一回，一段都不能少
    func once(_ texts: [String], _ asking: String?) async throws(Failure) -> [[Float]] {
        guard let endpoint = AIClient.endpoint(url, ending: "/embeddings") else { throw AIClient.badAddress }
        let way = Way(model)
        var body: [String: JSONValue] = ["model": .string(model), "input": .array(texts.map { .string(way.write($0, asking)) })]
        if let (name, value) = way.field(asking != nil) { body[name] = .string(value) }
        let reply = try await client.post(endpoint, headers: AIClient.bearer(key), body: .object(body)).get()
        guard let rows = reply?["data"].array, rows.count == texts.count else {
            throw Failure(message: "接口返回的内容不是 OpenAI 兼容的向量格式，请检查接口地址，以及所选的是否为向量模型")
        }
        var found = [[Float]?](repeating: nil, count: rows.count)
        for (place, row) in rows.enumerated() {
            let at = row["index"].int.flatMap { Int(exactly: $0) } ?? place
            guard found.indices.contains(at), let numbers = row["embedding"].array?.map({ Float($0.number ?? .nan) }), !numbers.isEmpty,
                  let unit = Self.unit(numbers) else { throw Failure(message: "接口返回的向量无法使用") }
            found[at] = unit
        }
        let all = found.compactMap { $0 }
        guard all.count == texts.count, Set(all.map(\.count)).count == 1 else { throw Failure(message: "接口返回的向量数量或长度不一致") }
        if let dimensions, all[0].count != dimensions {
            throw Failure(message: "所选模型返回的向量长度变了（\(all[0].count)，原来是 \(dimensions)），请重新选择一次")
        }
        return all
    }

    /// 长度化成 1；有一个不是数的、全是 0 的不要
    static func unit(_ numbers: [Float]) -> [Float]? {
        let length = numbers.reduce(0) { $0 + $1 * $1 }.squareRoot()
        return length.isFinite && length > 0 ? numbers.map { $0 / length } : nil
    }

    /// 各家怎么分清问话和内容，照模型名认
    enum Way: Equatable {
        /// 另带一个字段：voyageai.com 的 input_type、jina.ai v3 起的 task
        case voyage, jina
        /// 写在字前面：谷歌 gemini-embedding-2 起、通义千问 qwen3-embedding、E5
        case gemini, qwen, e5
        case plain

        init(_ model: String) {
            let name = model.lowercased()
            self = if name.contains("voyage") { .voyage }
            else if name.contains(/jina-embeddings-v([3-9]|\d\d)/) { .jina }
            else if name.contains(/gemini-embedding-([2-9]|\d\d)/), !name.contains(/gemini-embedding-0/) { .gemini }
            else if name.contains("qwen3-embedding") { .qwen }
            else if name.contains(/(^|[\/_-])e5-/), !name.contains("mistral") { .e5 }
            else { .plain }
        }

        func field(_ asking: Bool) -> (String, String)? {
            switch self {
            case .voyage: ("input_type", asking ? "query" : "document")
            case .jina: ("task", asking ? "retrieval.query" : "retrieval.passage")
            default: nil
            }
        }

        func write(_ text: String, _ asking: String?) -> String {
            switch self {
            case .gemini: asking == nil ? "title: none | text: " + text : "task: search result | query: " + text
            case .qwen: asking.map { "Instruct: \($0)\nQuery: \(text)" } ?? text
            case .e5: (asking == nil ? "passage: " : "query: ") + text
            case .voyage, .jina, .plain: text
            }
        }
    }
}

extension AskPace {
    /// 有人在搜：他等着看结果，只再试一下
    static let search = AskPace(blip: [0.5], busy: [1])
}
