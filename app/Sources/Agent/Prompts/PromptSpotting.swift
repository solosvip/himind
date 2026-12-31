import Foundation
import Shared

/// 存进来自己认出来（提示词第 05 张）：判断分类的那次提问里多答一道是非题，够有把握的排进整理提示词那一队，往后和用户点「整理提示词」走同一条路。
/// - 只问从那天起新存的：有了提示词那一页的 himind 头一回打开资料库时记下一个时间，以前存的一条不问（用户 2026-12-28 定），想要哪条在那条上点「整理提示词」。
/// - 「整理提示词」选了模型才问：没选的，认出来也没人整理。「自动归类」没选模型的，整条线都不问（Library+Filing）。
/// - GitHub 的项目不问（一个合集几百条）；排着的、整理过的不问，一条收藏只自己整理一回。内容没变的不再问，变了的再问（FilingRecords.judged）。
/// - 给它看的就是判断分类的那份（标题、正文、文字稿的开头和结尾），不为这一道多发一样。只写在图里的、埋在长文正中间的认不出来，要用户点。
enum PromptSpotting {
    /// 换说法以前先比：本机的试跑接口（PromptTrial 的 spot）一回能带几种问法。这一句是 2026-12-28 拿真收藏从四种里比出来的，漏得最少
    static let question = "假如请人把这条收藏里能直接复制给 AI 用的提示词摘出来，他能摘出至少一段完整的吗？光讲技巧、只给链接、留言才能领的，摘不出来。"

    fileprivate static let sinceKey = "prompts_since"

    /// 每回打开资料库都叫，头一回记下从哪一刻起存的才问
    static func begin(_ database: CoreDatabase, at time: Date) throws {
        guard try database.setting(sinceKey) == nil else { return }
        try database.setSetting(sinceKey, CoreDatabase.timestamp(time))
    }
}

extension Library {
    /// 从哪一刻起存的要问；不问是 nil
    func promptsSince() throws -> Date? {
        guard try gathersPrompts(), try automatic(.prompts) else { return nil }
        return try database.setting(PromptSpotting.sinceKey).flatMap(CoreDatabase.date(from:))
    }
}

extension FilingRecords {
    /// 有没有提示词那一道的回答；没答的 chance 是 nil
    struct Spotted: Sendable, Equatable {
        var chance: Double?
    }

    /// 还要问有没有提示词的
    static func unspottedSQL(since: Date) -> String {
        """
        (saved_at >= '\(CoreDatabase.timestamp(since))' AND source <> '\(Source.github.id)' AND id NOT IN (SELECT item_id FROM prompt_jobs) \
        AND id NOT IN (SELECT item_id FROM prompts WHERE item_id IS NOT NULL))
        """
    }

    func unspotted(_ item: Int64) throws -> Bool {
        guard let prompts else { return false }
        return try !database.rows("SELECT 1 FROM items WHERE id = ? AND trashed_at IS NULL AND \(Self.unspottedSQL(since: prompts))", [.integer(item)]).isEmpty
    }
}
