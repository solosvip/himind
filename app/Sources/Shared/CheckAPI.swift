import Foundation

// 每日检查（助手第 09 张）：每天一回，把新存的看一遍，像是不对的列在一张单子上等用户点；没点以前什么都不改。
// 单子就是一批改动（EditAPI，kind 是 check）：点「改」走 EditAPI.redo，撤走 EditAPI.undo，和别的改动一样。新的一张把没点过的带过去，所以一直只有一张。
// 单子变了、开始看了，推送里说一声（WindowAPI.Events.assistant）。
public enum CheckAPI {
    /// GET 现在这张单子，回 Sheet
    public static let sheet = "/v1/assistant/check"
    /// POST 不等到时候，现在就看一遍；回 Sheet。没给「每日检查」选模型的 428（AssistantAPI.noModelStatus）
    public static let run = "/v1/assistant/check/run"
    /// POST Declining 这几处不改，以后也不再提；又放回单子的 on 写 false。回 EditAPI.Done
    public static let decline = "/v1/assistant/check/decline"
    public static let paths: Set<String> = [sheet, run, decline]

    public struct Declining: Codable, Sendable, Equatable {
        public var batch: Int64
        public var rows: [Int64]
        public var on: Bool
        public init(batch: Int64, rows: [Int64], on: Bool) { (self.batch, self.rows, self.on) = (batch, rows, on) }
    }

    public struct Sheet: Codable, Sendable, Equatable {
        /// 选了模型：没选就不看
        public var on: Bool
        /// 正在看
        public var running: Bool
        /// 单子是哪一批；一张都还没有的不写
        public var batch: Int64?
        /// 几处等他点
        public var left: Int
        /// 上回看完是什么时候；那回没有新存的也算
        public var checkedAt: Date?
        /// 用户关掉了「每天自动检查」（待定第 302 张）：只等他点「立即检查」；开着的不写
        public var off: Bool?
        public init(on: Bool, running: Bool = false, batch: Int64? = nil, left: Int = 0, checkedAt: Date? = nil, off: Bool? = nil) {
            (self.on, self.running, self.batch, self.left, self.checkedAt, self.off) = (on, running, batch, left, checkedAt, off)
        }
    }
}
