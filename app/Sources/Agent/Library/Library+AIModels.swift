import Foundation
import Shared

// AI 模型名单和功能分配记在核心库的设置里（第 1 段第 22 张工单）：关掉再开还在，跟着资料库备份走。
// 名单和分配放在同一项里一起写，改一回只写一回（删模型时名单和分配同时变，不会只变了一半）。密钥不在这里，在钥匙串里（AISecrets）。
extension Library {
    private static let aiModelsKey = "ai_models"

    struct StoredAIModel: Codable, Sendable, Equatable {
        var id: String
        var name: String
        var url: String
        var model: String
        /// 决策模型照哪一家的写法问（快速决策和技能第 10 张）；接口模型、第 10 张以前记的没有
        var format: AIModelAPI.DecisionFormat?
        /// 画图的模型才有（GitHub这条线第 09 张）
        var image: AIModelAPI.Drawing?
        /// 向量模型写 true（待定第 303 张）
        var embedding: Bool?

        /// 问一句回一段话的：不是决策模型、画图的、向量模型
        var talks: Bool { format == nil && image == nil && embedding != true }
    }

    struct StoredAIModels: Codable, Sendable, Equatable {
        var models: [StoredAIModel] = []
        /// 功能 → 模型的 id
        var uses: [String: String] = [:]
        /// 功能 → 分给本机 AI 工具时用它的哪个模型（本机 AI 工具第 07 张，2026-12-04 用户定模型跟着功能走）；用默认的、分给网上模型的不写。
        /// 工具卸掉了也留着，装回来照旧
        var toolModels: [String: String] = [:]
        /// 功能 → 思考深度（AIModelAPI.Effort 的名字；本机 AI 工具第 12 张）；用默认的不写
        var efforts: [String: String] = [:]
        /// 第 07 张头一版按工具记的（工具编号 → 模型），改成跟着功能走以后不再读；照「只增不删」留着、原样写回
        var localModels: [String: String] = [:]
        /// 用户点过同意、新收藏的文字可以发给谁（快速决策和技能第 10 张）：接口地址的域名，或者本机 AI 工具、订阅账号的编号。换走了也留着，换回来不再问
        var agreed: [String] = []
        /// 同意过把收藏原因的名称也发给谁（第 14 张，Library+Reasons）；以前同意的那句里没有这一样
        var agreedReasons: [String] = []
        /// 同意过每日检查发给谁（助手第 09 张）：发的比自动归类多，另外问
        var agreedChecks: [String] = []
        /// 同意过把全部收藏和知识库的文字发给谁算向量（待定第 303 张）
        var agreedVectors: [String] = []
        /// 同意过把新收藏的图片发给谁认字（图片文字第 01 张）
        var agreedPictures: [String] = []
        /// 同意过归类时把图里认出来的字也发给谁（图片文字第 01 张，Library+Filing）；以前同意的那句里没有这一样
        var agreedPictureWords: [String] = []
        /// 用户关掉了「AI 填写收藏原因」
        var reasonsOff = false

        /// 给「整理提示词」选了模型
        var gathersPrompts: Bool { uses[AIModelAPI.Feature.promptGather.rawValue] != nil }
    }

    func storedAIModels() throws -> StoredAIModels { try Self.storedAIModels(database) }

    static func storedAIModels(_ database: CoreDatabase) throws -> StoredAIModels {
        guard let text = try database.setting(aiModelsKey) else { return StoredAIModels() }
        return try JSONDecoder().decode(StoredAIModels.self, from: Data(text.utf8))
    }

    /// 这个功能眼下选的是哪一个（没选的头一格是 nil）。排着队问的几件活拿起一件时记下，问回来没成的先对一下：
    /// 中间换过模型的，是原来那个的事，不算在新选的头上
    func chosenModel(for feature: AIModelAPI.Feature) throws -> [String?] { try storedAIModels().asked(for: feature) }

    /// 读出来、改、写回去，中间不让别的改插进来（两个窗口同时加模型，不会一个冲掉另一个）；change 抛错就什么都不写
    func updateAIModels(_ change: @Sendable (inout StoredAIModels) throws -> Void) throws -> StoredAIModels {
        var stored = try storedAIModels()
        let settler = stored.asked(for: .knowledgeSettle), writer = stored.asked(for: .projectIntro), gatherer = stored.asked(for: .promptGather)
        let translator = stored.asked(for: .translate), checker = stored.asked(for: .dailyCheck), seeker = stored.asked(for: .semanticSearch)
        try change(&stored)
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        try database.setSetting(Self.aiModelsKey, String(decoding: try encoder.encode(stored), as: UTF8.self))
        // 换了沉淀用的模型：没归成、没写成的都重新来
        if stored.asked(for: .knowledgeSettle) != settler { try forgetSettleTries() }
        if stored.asked(for: .projectIntro) != writer { try introModelChanged() }
        if stored.asked(for: .promptGather) != gatherer { try promptModelChanged() }
        if stored.asked(for: .translate) != translator { try translateModelChanged() }
        if stored.asked(for: .dailyCheck) != checker { try checkModelChanged() }
        if stored.asked(for: .semanticSearch) != seeker { vectorSourceMoved() }
        splitBell.ring()
        return stored
    }
}

extension Library.StoredAIModels {
    /// 一个功能问的到底是哪一个：改了接口地址、换了模型名、换了本机 AI 工具里的模型、换了思考深度，都算换了。改名字不算
    func asked(for feature: AIModelAPI.Feature) -> [String?] {
        let id = uses[feature.rawValue], model = models.first { $0.id == id }
        return [id, model?.url, model?.model, toolModels[feature.rawValue], efforts[feature.rawValue]]
    }

    /// 这个功能选的思考深度；没选、记着的这一版不认得是 nil（用默认）
    func effort(for feature: AIModelAPI.Feature) -> AIModelAPI.Effort? { efforts[feature.rawValue].flatMap(AIModelAPI.Effort.init(rawValue:)) }

    /// 第 07 张以前记的没有 toolModels、localModels，快速决策以前记的没有 agreed：当成都没选、都没同意过
    init(from decoder: any Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        models = try values.decode([Library.StoredAIModel].self, forKey: .models)
        uses = try values.decode([String: String].self, forKey: .uses)
        toolModels = try values.decodeIfPresent([String: String].self, forKey: .toolModels) ?? [:]
        efforts = try values.decodeIfPresent([String: String].self, forKey: .efforts) ?? [:]
        localModels = try values.decodeIfPresent([String: String].self, forKey: .localModels) ?? [:]
        agreed = try values.decodeIfPresent([String].self, forKey: .agreed) ?? []
        agreedReasons = try values.decodeIfPresent([String].self, forKey: .agreedReasons) ?? []
        agreedChecks = try values.decodeIfPresent([String].self, forKey: .agreedChecks) ?? []
        agreedVectors = try values.decodeIfPresent([String].self, forKey: .agreedVectors) ?? []
        agreedPictures = try values.decodeIfPresent([String].self, forKey: .agreedPictures) ?? []
        agreedPictureWords = try values.decodeIfPresent([String].self, forKey: .agreedPictureWords) ?? []
        reasonsOff = try values.decodeIfPresent(Bool.self, forKey: .reasonsOff) ?? false
    }
}
