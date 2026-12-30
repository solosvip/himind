import Foundation

// 助手（助手第 02 张起，docs/adr/0028、0029）：用户说一句，后台接着前面说过的问他给「助手」选的模型（AIModelAPI.Feature.assistant），
// 说的、答的都记在资料库里。答到哪了照 line 问；说完、停下、点了新对话，推送里说一声（WindowAPI.Events.assistant）。
public enum AssistantAPI {
    /// GET 现在这段对话，回 Talk；还没说过话的 lines 是空的
    public static let talk = "/v1/assistant"
    /// GET ?id= 一句的编号，回 Line：正在答的那句写到哪了
    public static let line = "/v1/assistant/line"
    /// POST Saying 说一句，记下就回（Line，state 是 running），接着在后台答。没选模型 428，上一句还没答完 409
    public static let say = "/v1/assistant/say"
    /// POST 停下正在答的那一句（已经写出来的留着），回 Talk；没有在答的也照样回
    public static let stop = "/v1/assistant/stop"
    /// POST 新对话：现在这段收着，从头开始，回 Talk（空的）。正在答的先停下
    public static let fresh = "/v1/assistant/new"
    public static let paths: Set<String> = [talk, line, say, stop, fresh]

    public static let noModelStatus = 428
    public static let noModel = "未选择模型，请在设置的「AI 功能」中为「助手」选择"
    /// 一句话最多几个字
    public static let longest = 20_000

    public struct Saying: Codable, Sendable, Equatable {
        public var text: String
        public init(text: String) { self.text = text }
    }

    public struct Talk: Codable, Sendable, Equatable {
        /// 从早到晚
        public var lines: [Line]
        public init(lines: [Line]) { self.lines = lines }
    }

    /// 用户说的一句和它的答
    public struct Line: Codable, Sendable, Equatable {
        /// running 正在答；stopped 用户停下的，或者答到一半 himind 关了；failed 没答成，problem 写着为什么
        public enum State: String, Codable, Sendable { case running, done, stopped, failed }

        public var id: Int64
        public var said: String
        public var askedAt: Date
        public var state: State
        /// 写到哪了；停下的、没答成的留着已经写出来的
        public var answer: String
        public var problem: String?

        public init(id: Int64, said: String, askedAt: Date, state: State, answer: String, problem: String? = nil) {
            (self.id, self.said, self.askedAt, self.state, self.answer, self.problem) = (id, said, askedAt, state, answer, problem)
        }
    }
}
