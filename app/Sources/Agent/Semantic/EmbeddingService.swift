import Foundation

// 向量服务（搜索第 04 张，规格 .scratch/搜索/spec.md「向量服务是后台管着的一个子进程」）：用资料库里装好的 Python 跑 embedding_service.py。
// 起停、闲 10 分钟叫它退出（省下约 5 GB 内存）、后台没了它自己退，都归 ModelService；这里只管算向量：交几句字或几张图的路径过去，读回每条一段向量。
struct EmbeddingService: Sendable {
    typealias Failure = ModelService.Failure
    typealias Launch = ModelService.Launch

    /// 应用里带的那份脚本（打包时放进 Contents/Resources，工具/打包应用.sh）
    static var bundledScript: URL? { Bundle.main.url(forResource: "embedding_service", withExtension: "py") }

    private let service: ModelService

    /// memory：内存统筹（检查里不写的，不看内存）
    init(idle: Duration = .seconds(600), startLimit: Duration = .seconds(180), memory: MemoryGate? = nil) {
        service = ModelService(name: "向量服务", owner: "语义搜索", idle: idle, startLimit: startLimit,
                               memory: memory.map { .init(gate: $0, key: .semantic, work: SemanticSetup.work, need: SemanticSetup.memory,
                                                                urgentWork: SemanticSetup.searchWork) })
    }

    /// 一件活（建索引的一条收藏）：中间不让给别的模型，见 ModelService.session
    func session<T: Sendable>(_ body: @Sendable () async throws -> T) async throws -> T {
        try await service.session(body)
    }

    func waitingFor() async -> String? { await service.waitingFor() }
    /// 按意思搜要用：马上腾地方，回让路的那几个干活时叫什么（见 ModelService.makeRoom）
    func makeRoom() async -> [String] { await service.makeRoom() }
    func wouldWait() async -> String? { await service.wouldWait() }

    var running: Bool {
        get async { await service.running }
    }

    /// 向量模型的队里排着几回（检查看排上了没有）
    var queued: Int {
        get async { await service.queued }
    }

    /// 算一批向量（一条一条算，规格：批量对长文字和原图更慢、更占内存）；instruction 是检索指令（查询带，内容不带）；
    /// who：谁交的（按意思搜的那一句、himind 自己的别的活、外来的），在向量模型的队里照它排（见 ModelService.Who）
    func embed(_ texts: [String], instruction: String?, using launch: Launch, who: ModelService.Who = .himind) async throws -> [[Float]] {
        let vectors = try await post(EmbedBody(texts: texts, instruction: instruction, images: nil), count: texts.count, using: launch, who: who)
        let all = vectors.compactMap { $0 }
        guard all.count == texts.count else { throw Failure(description: "部分内容的向量计算失败") }
        return all
    }

    /// 外来的算一段（共享给本机其他程序，docs/adr/0018）：在向量模型的队里排在 himind 的活后面；
    /// 连检索说明超过 limit 个 token 的抛 SharedTooLong，不截断。回向量和这段字自己有几个 token
    func embedOutside(_ text: String, instruction: String?, limit: Int, using launch: Launch) async throws -> (vector: [Float], tokens: Int) {
        let body = EmbedBody(texts: [text], instruction: instruction, images: nil, limit: limit)
        let data = try await service.post("/embed", body, using: launch, failed: "向量计算失败", who: .outside)
        guard let reply = try? JSONDecoder().decode(Measured.self, from: data) else {
            throw Failure(description: "向量计算失败：\(String(decoding: data.prefix(300), as: UTF8.self))")
        }
        if let long = reply.tooLong { throw SharedTooLong(tokens: long.tokens, limit: long.limit) }
        guard let vector = reply.vectors.first ?? nil, let tokens = reply.tokens?.first else {
            throw Failure(description: "向量计算失败：\(String(decoding: data.prefix(300), as: UTF8.self))")
        }
        return (vector, tokens)
    }

    /// 算几张图（下到本机的图片、视频截下的画面，搜索第 07 张）的向量，照文件路径读，一张一张算；读不出来的那张是 nil（坏图不挡着别的）
    func embed(images: [URL], using launch: Launch) async throws -> [[Float]?] {
        try await post(EmbedBody(texts: [], instruction: nil, images: images.map(\.path)), count: images.count, using: launch)
    }

    /// 叫它退出（关掉语义搜索、删模型、后台退出时）
    func stop() async {
        await service.stop()
    }

    private func post(_ body: EmbedBody, count: Int, using launch: Launch, who: ModelService.Who = .himind) async throws -> [[Float]?] {
        let data = try await service.post("/embed", body, using: launch, failed: "向量计算失败", who: who)
        guard let vectors = try? JSONDecoder().decode(Vectors.self, from: data).vectors, vectors.count == count else {
            throw Failure(description: "向量计算失败：\(String(decoding: data.prefix(300), as: UTF8.self))")
        }
        return vectors
    }

    private struct EmbedBody: Encodable, Sendable {
        let texts: [String]
        let instruction: String?
        /// 图片文件的路径（不写就是只算字）
        let images: [String]?
        /// 最多多少个 token（只有外来的写，见 embedOutside）
        var limit: Int?
    }

    private struct Vectors: Decodable { let vectors: [[Float]?] }

    /// 写了 limit 时回的：每段几个 token，或者哪一段太长
    private struct Measured: Decodable {
        struct TooLong: Decodable { let tokens: Int, limit: Int }
        let vectors: [[Float]?]
        let tokens: [Int]?
        let tooLong: TooLong?
        enum CodingKeys: String, CodingKey { case vectors, tokens, tooLong = "too_long" }
    }
}
