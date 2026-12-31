import Foundation
@testable import Agent

// 假 AI 服务算向量那一路（待定第 303 张）：照 OpenAI 的 /embeddings 回。模型名以 fake-embed 打头的才有；一回超过十段不收（和阿里云百炼一样）。
// 谁和谁像是定好的：VectorTrial 里那十二组，同一组的一个意思；写着 concepts 里同一维的词的，一个意思；别的各是各的。
// 每段都掺一大份一样的，两段不相干的也有 0.69：和本机那个模型的高低不一样，不换算就什么都「对得上」。长度故意不是 1。
extension FakeAIServer {
    static let embedder = "fake-embed"

    struct Embedded: Sendable {
        var model: String
        var texts: [String]
        /// input_type、task 这些另带的
        var fields: [String: String]
    }

    func embed(_ request: Request) -> Response {
        let body = (try? JSONValue.parse(request.body)) ?? .null
        let model = body["model"].string ?? "", texts = (body["input"].array ?? []).compactMap(\.string)
        guard request.head.headers["authorization"] == "Bearer \(Self.key)" else { return Self.error("Incorrect API key provided", 401) }
        if let refused = refused() { return refused }
        guard model.contains(Self.embedder) else { return Self.error("The model `\(model)` does not exist", 404) }
        guard !texts.isEmpty, texts.count <= 10 else { return Self.error("batch size is invalid, it should not be larger than 10", 400) }
        if let spurned, texts.contains(where: { $0.contains(spurned) }) {
            log(.init(model: model, texts: texts, fields: [:]))
            return Self.error("Input data may contain inappropriate content (data_inspection_failed)", 400)
        }
        var fields: [String: String] = [:]
        if case .object(let all) = body { for (name, value) in all where name != "model" { if let text = value.string { fields[name] = text } } }
        log(.init(model: model, texts: texts, fields: fields))
        // 倒着回：先后以 index 为准
        let rows = texts.enumerated().reversed().map { at, text -> JSONValue in
            .object(["object": .string("embedding"), "index": .int(Int64(at)), "embedding": .array(vector(text).map { .double($0) })])
        }
        return .json(.object(["object": .string("list"), "model": .string(model), "data": .array(rows)]))
    }

    private func vector(_ text: String) -> [Double] {
        var numbers = [Double](repeating: 0, count: 40)
        numbers[39] = 3
        guard !blind else { return numbers }
        let group = VectorTrial.cases.firstIndex { one in [one.asks, one.answer, one.again].contains { text.contains($0) } }
        let known = group ?? concepts.first { text.contains($0.key) }?.value
        numbers[known ?? 20 + text.unicodeScalars.reduce(0) { ($0 &* 31 &+ Int($1.value)) % 19 }] = 2
        return numbers
    }

    private static func error(_ said: String, _ status: Int) -> Response { .json(.object(["error": .object(["message": .string(said)])]), status: status) }
}
