import Foundation

// 用 ChatGPT 订阅（本机 AI 工具第 05 张，docs/adr/0017）：设置里登录、退出、看登录状态的接口，和后台回的样子。
// 网页经外框转过来（WindowAPI.forwarded），后台 ChatGPTRoutes 接。登录凭证一直留在后台和钥匙串里，这里只回给人看的状态。
// 功能分配还是 AIModelAPI 那几条：分给 ChatGPT 时 model 写 ChatGPTAPI.id，选它的哪个模型写 tool_model。
public enum ChatGPTAPI {
    /// GET：现在的状态（State）；登录着、模型名单放了一阵的先重读一遍名单
    public static let state = "/v1/ai/chatgpt"
    /// POST {}：开始登录，回 Started（网页拿 url 在浏览器里打开）；上一回没登完的作废
    public static let signIn = "/v1/ai/chatgpt/sign-in"
    /// POST {}：不等这一回登录了（用户在浏览器里关掉了页面），回 State
    public static let cancel = "/v1/ai/chatgpt/sign-in/cancel"
    /// POST {}：退出登录，删掉钥匙串里的登录，回 State
    public static let signOut = "/v1/ai/chatgpt/sign-out"
    public static let paths: Set<String> = [state, signIn, cancel, signOut]
    /// 功能分配里它的编号：和接口模型的 m 加十六进制、本机 AI 工具的 claude、agy 都不撞
    public static let id = "chatgpt"

    public struct State: Codable, Sendable, Equatable {
        /// 登录着没有
        public var signedIn: Bool
        /// 登的哪个账号（OpenAI 给的邮箱，可能没有）
        public var email: String?
        /// 登录着，但 OpenAI 没给用订阅额度的权限（登录时没同意那一项，或者这个账号的订阅不能这么用）
        public var planOff: Bool
        /// 正在等浏览器那边登录
        public var signingIn: Bool
        /// 上一回登录没成、登录失效了的原因（给人看的话）；好好的是 nil
        public var problem: String?
        /// 这个账号能用的模型（OpenAI 列的，照它的顺序，第一个是默认）；没登录、还没读到是空的
        public var models: [AIModelAPI.ModelChoice]

        public init(signedIn: Bool, email: String? = nil, planOff: Bool = false, signingIn: Bool = false, problem: String? = nil,
                    models: [AIModelAPI.ModelChoice] = []) {
            self.signedIn = signedIn
            self.email = email
            self.planOff = planOff
            self.signingIn = signingIn
            self.problem = problem
            self.models = models
        }
    }

    /// 开始登录回的：在浏览器里打开的登录页地址，和开始以后的状态（signingIn 是 true）
    public struct Started: Codable, Sendable, Equatable {
        public var url: String
        public var state: State
        public init(url: String, state: State) {
            self.url = url
            self.state = state
        }
    }
}
