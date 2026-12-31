import Foundation
import Shared

// 语义搜索的向量模型共享出去（docs/adr/0018）：向量一类，模型名照下的那个模型（Qwen3-VL-Embedding-2B），
// 算的是 himind 自己按意思搜用的同一个向量服务、同一种算法，同样的字和检索说明算出来一样。
struct SemanticShare: SharedEmbedder {
    let setup: SemanticSetup
    let id: String
    let dimensions: Int
    var kind: ModelSharingAPI.Kind { .embedding }

    init(setup: SemanticSetup, sources: SemanticSources) {
        self.setup = setup
        id = sources.downloads.modelFolder
        dimensions = sources.dimensions
    }

    func availability() async -> SharedAvailability {
        guard let model = try? await setup.model() else { return .notDownloaded }
        switch model.state {
        case .ready: return model.on ? .ready : .off
        case .none: return .notDownloaded
        case .downloading, .paused, .failed: return .downloading
        }
    }

    func card() async -> SharedCard {
        let folder = setup.modelFolder
        return SharedCard(version: ModelFingerprint.version(of: folder, revision: SemanticSources.revision), created: ModelFingerprint.created(folder),
                          loaded: await setup.localLoaded, memory: SemanticSetup.memory, dimensions: dimensions, maxInputTokens: SemanticSources.maxTokens)
    }

    /// 没算成时再看一眼：是用户在 himind 里关掉、删掉了（排着时关掉的，排着的那些一起作废），照「用不了」说，不当成出错
    func embed(_ text: String, instruction: String?) async throws -> (vector: [Float], tokens: Int) {
        do {
            return try await setup.outsideVector(text, instruction: instruction)
        } catch let error where !(error is SharedTooLong) && !(error is CancellationError) {
            let now = await availability()
            if now != .ready { throw SharedUnavailable(availability: now) }
            throw error
        }
    }
}
