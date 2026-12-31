import Foundation
import Shared

// 语义搜索的向量找谁算（待定第 303 张；用户 2026-12-31：设置里要能接向量模型）：用户在「功能分配」里选，不使用、本机那个、加过的向量模型（接口）三选一。
// - 没选过的照旧：本机那个下好、开着就用它。以前开着的升级以后什么都不变，不重算。
// - 两家算的向量不能混着比：记着眼下的索引是谁算的，换了人（换了接口、换了模型名）整个作废，照新的重算。「不使用」的留着，换回来接着用。
// - 接口的那个另记一份选上时量的（几个数一段、分数怎么换算，VectorTrial）。改了接口地址、模型名的，和量的对不上，当没选。
// - 送给接口的，标了「不给 AI 看」的收藏不算；知识库里引自它们的条目、说法、主题也不算（ReaderGate 圈的）。以后去掉标记再补上。
enum VectorSource: Sendable, Equatable {
    case none, local
    case online(OnlineVectorModel)

    /// 是谁算的，记在索引旁边
    var maker: String? {
        switch self {
        case .none: nil
        case .local: Self.localMaker
        case .online(let model): "\(model.url) \(model.model) \(model.dimensions)"
        }
    }

    static let localMaker = "local"

    var online: OnlineVectorModel? {
        guard case .online(let model) = self else { return nil }
        return model
    }
}

/// 选给语义搜索的接口向量模型，和选上时量的
struct OnlineVectorModel: Codable, Sendable, Equatable {
    var id: String
    var name: String
    var url: String
    var model: String
    /// 一段几个数
    var dimensions: Int
    /// 问话比内容、内容比内容，两种分数各怎么换算到本机模型那把尺子上
    var asked: VectorScale
    var alike: VectorScale
}

/// 一家的分数换算到本机模型那把尺子上（「对得上」「比较接近」那几条线都照本机的量）：times 倍再加 plus
struct VectorScale: Codable, Sendable, Equatable {
    var times: Float
    var plus: Float

    static let same = VectorScale(times: 1, plus: 0)

    func callAsFunction(_ score: Float) -> Float { score * times + plus }
}

extension Library {
    private static let onlineVectorsKey = "online_vectors", vectorMakerKey = "vectors_made_by"

    func vectorSource() throws -> VectorSource {
        let stored = try storedAIModels()
        guard let chosen = stored.uses[AIModelAPI.Feature.semanticSearch.rawValue] else { return try storedModel(.semantic).on ? .local : .none }
        guard let model = stored.models.first(where: { $0.id == chosen }), let text = try database.setting(Self.onlineVectorsKey),
              var measured = try? JSONDecoder().decode(OnlineVectorModel.self, from: Data(text.utf8)),
              (measured.id, measured.url, measured.model) == (model.id, model.url, model.model) else { return .none }
        measured.name = model.name
        return .online(measured)
    }

    /// 选上之前量好的先记下：选上那一刻就照它来
    func keepMeasured(_ model: OnlineVectorModel) throws {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        try database.setSetting(Self.onlineVectorsKey, String(decoding: try encoder.encode(model), as: UTF8.self))
    }

    /// 可能换了人算（改过模型设置、开关过本机那个）：真换了的，以前算好的都不要了
    func vectorSourceMoved() {
        do {
            guard let maker = try vectorSource().maker else { return }
            if try maker != database.setting(Self.vectorMakerKey) ?? VectorSource.localMaker {
                try removeSemanticIndex()
                try database.setSetting(Self.vectorMakerKey, maker)
            }
            vectorBell.ring()
        } catch {
            AgentLog.write("语义搜索换了模型，以前算好的没清掉：\(error)")
        }
    }

    /// 眼下的索引是不是本机那个模型算的
    func vectorsAreLocal() throws -> Bool { try (database.setting(Self.vectorMakerKey) ?? VectorSource.localMaker) == VectorSource.localMaker }

    // MARK: - 送给接口的

    /// 去掉「不给 AI 看」以后，这几条和知识库里引自它们的补上；还标着的、算过的不动
    func vectorsAllowed(_ items: [Int64]) {
        do {
            guard try vectorSource().online != nil else { return }
            let open = try database.marks.states(items).filter { !$0.value.withheld }.map(\.key)
            queueSemantic(try open.filter { try semanticIndex.known($0...$0).isEmpty })
            knowledgeBell.ring()
        } catch {
            AgentLog.write("语义搜索：给 AI 看了的几条没排上，下回开后台再补：\(error)")
        }
    }

    /// 知识库里还没算的几小段；送给接口的，引自「不给 AI 看」那些收藏的不算
    func knowledgeWaiting(_ limit: Int) throws -> [KnowledgeIndex.Waiting] {
        guard try vectorSource().online != nil else { return try knowledgeIndex.waiting(limit) }
        let gate = try knowledge.readerGate()
        let secret = gate.entries.map { KnowledgeIndex.Key(kind: .entry, id: $0) } + gate.claims.map { .init(kind: .claim, id: $0) }
            + gate.topics.map { .init(kind: .topic, id: $0) }
        return try knowledgeIndex.waiting(limit, except: secret.compactMap { try knowledgeIndex.number(of: $0) })
    }

    /// 全部收藏和知识库里会送出去的大约多少个字，选用前写给用户看
    func vectorLetters() throws -> Int {
        try database.search.letters() + knowledgeIndex.letters()
    }
}
