import Foundation

// 让其他 AI 看收藏和知识库（知识库第 07 张）在设置里的那一块：允许看没有、允许往里存没有，和一份复制给 AI 的接入说明。
// 设置「给其他 AI 用」经外框转过来（本地接口 17861，不带 Origin）；其他 AI 走的是另一个端口上的 /mcp，不经这里。
// 哪个 AI 拿去用不管、不列：只有一把密钥，写在说明里（用户 2026-12-25 定）。
public enum ReadingAPI {
    /// GET 现在什么样，回 State
    public static let state = "/v1/reading"
    /// POST 打开关掉（看、存各一个开关）：正文 Change，回 State
    public static let change = "/v1/reading/change"
    /// POST 要接入说明：正文空着，回 Guide。带着密钥，网页复制完就扔，不存
    public static let guide = "/v1/reading/guide"
    public static let paths: Set<String> = [state, change, guide]

    public struct State: Codable, Sendable, Equatable {
        public var on: Bool
        /// 还允许往里存；on 关着时不管用
        public var saving: Bool
        /// 那个服务没开起来（端口被别的程序占着）时说为什么；开着是 nil
        public var error: String?

        public init(on: Bool, saving: Bool = false, error: String? = nil) {
            self.on = on
            self.saving = saving
            self.error = error
        }
    }

    public struct Change: Codable, Sendable, Equatable {
        /// 一回改一样
        public var on: Bool?
        public var saving: Bool?
        public init(on: Bool? = nil, saving: Bool? = nil) {
            self.on = on
            self.saving = saving
        }
    }

    public struct Guide: Codable, Sendable, Equatable {
        public var text: String
        public init(text: String) { self.text = text }
    }
}
