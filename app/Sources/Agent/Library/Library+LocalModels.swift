import Foundation
import Shared

// 本地模型（搜索第 04 张起）在资料库这边的：每个模型点没点「下载」、暂停着没有、下好以后开着没有，记在核心库的设置里（跟着资料库走）。
// 下没下好不记在这里，看磁盘上的记号文件（LocalModels/ModelSetup）：模型和运行环境在不在，以文件为准。
extension Library {
    /// 每个模型记在设置里的哪一项（语义搜索那项的名字是搜索第 04 张起就用着的，不改）
    private static func storedKey(_ key: LocalModelAPI.Key) -> String {
        switch key {
        case .semantic: "semantic_search"
        case .asr: "local_speech"
        case .pictures: "local_pictures"
        }
    }

    struct StoredModel: Codable, Sendable, Equatable {
        /// 点了「下载」、还没下好：后台重开时接着下
        var wanted = false
        var paused = false
        /// 下好以后开着没有
        var on = false
    }

    func storedModel(_ key: LocalModelAPI.Key) throws -> StoredModel {
        guard let text = try database.setting(Self.storedKey(key)) else { return StoredModel() }
        return (try? JSONDecoder().decode(StoredModel.self, from: Data(text.utf8))) ?? StoredModel()
    }

    func setStoredModel(_ key: LocalModelAPI.Key, _ stored: StoredModel) throws {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        let had = try storedModel(key)
        try database.setSetting(Self.storedKey(key), String(decoding: try encoder.encode(stored), as: UTF8.self))
        guard key == .semantic, stored.on != had.on else { return }
        // 选着「不使用」又来打开它的，就是要用它
        if stored.on, try storedAIModels().uses[AIModelAPI.Feature.semanticSearch.rawValue] == AIModelAPI.unused {
            _ = try updateAIModels { $0.uses[AIModelAPI.Feature.semanticSearch.rawValue] = nil }
        }
        vectorSourceMoved()
    }

    /// 本地处理队列什么时候处理、点没点暂停（搜索第 06 张，LocalQueue）
    func storedLocalQueue() throws -> LocalQueue.Stored {
        guard let text = try database.setting(Self.localQueueKey) else { return LocalQueue.Stored() }
        return (try? JSONDecoder().decode(LocalQueue.Stored.self, from: Data(text.utf8))) ?? LocalQueue.Stored()
    }

    func setStoredLocalQueue(_ stored: LocalQueue.Stored) throws {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        try database.setSetting(Self.localQueueKey, String(decoding: try encoder.encode(stored), as: UTF8.self))
    }

    private static let localQueueKey = "local_queue"
}
