import Foundation
import Shared

// 语义搜索用谁算向量（待定第 303 张）：不使用、本机下载的那个、加过的向量模型。
// 选接口的：全部收藏和知识库的文字都要发过去，先要用户点过同意（发给谁按域名记，换回来不再问；内容不出这台电脑的不用）；
// 再拿编的句子试一回（VectorTrial），连不上、不适合的说清原因，什么都不改。选上了，以前别家算的作废重算（Library.vectorSourceMoved）。
extension AIModelBook {
    static let noLocalVectors = Rejection(status: 409, message: "本地模型尚未下载，请先在「模型」中下载语义搜索的模型")

    /// local：本机那个下好了的打开它；没下好的报 noLocalVectors
    func useVectors(_ use: AIModelAPI.Use, local: @Sendable () async throws -> Void) async throws -> AIModelAPI.Models {
        let seek = AIModelAPI.Feature.semanticSearch.rawValue
        guard use.effort == nil else { throw Rejection.badRequest("这个模型不能选择思考深度") }
        guard let id = use.model else { return try await present(try await library.updateAIModels { $0.uses[seek] = AIModelAPI.unused }) }
        if id == AIModelAPI.localVectors {
            try await local()
            return try await present(try await library.updateAIModels { $0.uses[seek] = nil })
        }
        let stored = try await library.storedAIModels()
        guard let model = stored.models.first(where: { $0.id == id }) else { throw Self.gone }
        guard model.embedding == true else { throw Rejection.badRequest("语义搜索只能使用本地模型或向量模型") }
        guard use.agree || !stored.needsAgreement(for: id, in: stored.agreedVectors) else {
            throw Rejection(status: 409, message: "语义搜索会把全部收藏和知识库的文字发给它，需要你先同意")
        }
        let key = try keychain { try secrets.key(for: id) }, measured: VectorTrial.Measured
        do {
            measured = try await VectorTrial.run(.init(client: client.paced(.test), url: model.url, model: model.model, key: key))
        } catch {
            AgentLog.write("选用向量模型「\(model.name)」没成：\(error.message)")
            throw Rejection(status: 400, message: error.message)
        }
        try await library.keepMeasured(.init(id: id, name: model.name, url: model.url, model: model.model, dimensions: measured.dimensions,
                                             asked: measured.asked, alike: measured.alike))
        return try await present(try await library.updateAIModels { stored in
            guard stored.models.contains(where: { $0.id == id }) else { throw Self.gone }
            if use.agree, let recipient = stored.recipient(id), !stored.agreedVectors.contains(recipient) { stored.agreedVectors.append(recipient) }
            stored.uses[seek] = id
        })
    }

    /// 设置里点「测试」：拿一句话算一回
    func tryVectors(_ filled: Filled) async -> AIModelAPI.Tested {
        let start = ContinuousClock.now
        do {
            _ = try await OnlineVectors(client: client.paced(.test), url: filled.url, model: filled.model, key: filled.key).once([Self.testQuestion], nil)
            return .init(ok: true, seconds: AIClient.seconds(since: start), message: "")
        } catch {
            return .init(ok: false, seconds: AIClient.seconds(since: start), message: error.message)
        }
    }

    /// 选上的那一个，密钥现从钥匙串取。hurry：有人在搜，等着看结果
    func vectors(_ model: OnlineVectorModel, hurry: Bool) throws -> OnlineVectors {
        OnlineVectors(client: hurry ? client.paced(.search) : client, url: model.url, model: model.model,
                      key: try keychain { try secrets.key(for: model.id) }, dimensions: model.dimensions)
    }
}
