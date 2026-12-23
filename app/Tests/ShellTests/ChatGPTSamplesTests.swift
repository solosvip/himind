import Foundation
import Shared
import Testing
@testable import Shell

// 用 ChatGPT 订阅的消息样例（app/Tests/Samples/WindowMessages.json 的 chatgpt、chatgptProblem、chatgptStarted，本机 AI 工具第 05 张）：
// 后台写出来的登录状态和样例一样；网页发的看状态、登录、不等了、退出登录、功能分给 ChatGPT，外框读得懂、转得过去。
// 和 WindowMessageSamplesTests 同一组，单放一个文件（那个文件快 500 行了）。
extension WindowMessageSamplesTests {
    @Test("ChatGPT 订阅（本机 AI 工具第 05 张）：后台写出来的登录状态和样例一样；网页发的几条外框读得懂、转得过去") func chatgpt() throws {
        let models: [AIModelAPI.ModelChoice] = [.init(id: "gpt-5.5", name: "GPT-5.5"), .init(id: "gpt-5.5-mini", name: "GPT-5.5 mini")]
        #expect(try written(ChatGPTAPI.State(signedIn: true, email: "someone@example.com", models: models)) == json(sample("chatgpt")))
        let expired = ChatGPTAPI.State(signedIn: false, problem: "ChatGPT 的登录过期了，请到设置「模型」里重新登录")
        #expect(try written(expired) == json(sample("chatgptProblem")))
        let started = ChatGPTAPI.Started(url: "https://auth.openai.com/api/accounts/authorize?client_id=dynamic_agent_client&state=abc",
                                         state: .init(signedIn: false, signingIn: true))
        #expect(try written(started) == json(sample("chatgptStarted")))
        for name in ["chatgptState", "chatgptSignIn", "chatgptCancel", "chatgptSignOut", "useChatGPT"] {
            let message = try sample("webToShell", name)
            guard case .request(_, _, let path, _)? = BridgeMessage.parse(message) else { Issue.record("外框读不懂 \(name)"); continue }
            // 防：后台加了路，外框没放行（网页一点就是「外框不转这条路」）
            #expect(WindowAPI.forwarded.contains(path), "\(name)")
        }
    }
}
