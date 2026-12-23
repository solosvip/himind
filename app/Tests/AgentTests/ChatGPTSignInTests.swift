import Foundation
import Shared
import Testing
@testable import Agent

// 用 ChatGPT 订阅：登录（本机 AI 工具第 05 张，docs/adr/0017）。接本机的假 OpenAI（FakeOpenAI），检查自己当浏览器点同意。
// 防：登录页地址少了 OpenAI 要的参数、跳回来不核对 state、身份凭证不核签名和 nonce 就收、换凭证回 invalid_grant 以后又新登记一个、
// 没给订阅额度的权限也当能用、退出登录把主机编号也删了、登录凭证写进钥匙串以外的地方。
@Suite struct ChatGPTSignInTests {
    /// 一套：假 OpenAI、内存里的钥匙串、假时钟、账号
    struct Rig {
        let fake: FakeOpenAI
        let secrets: MemorySecrets
        let clock: TestClock
        let account: ChatGPTAccount

        init(patience: Duration = .seconds(30)) throws {
            let fake = try FakeOpenAI.start(), secrets = MemorySecrets(), clock = TestClock()
            fake.now = { clock.date }
            self.fake = fake
            self.secrets = secrets
            self.clock = clock
            account = ChatGPTAccount(secrets: secrets, endpoints: fake.endpoints, network: Downloads.offlineNetwork, now: { clock.date },
                                     patience: patience)
        }

        /// 等这一回登录有了结果（不再是正在等）
        func settled() async throws -> ChatGPTAPI.State {
            for _ in Patience() {
                let state = try await account.state()
                if !state.signingIn { return state }
                try await Task.sleep(for: .milliseconds(25))
            }
            Issue.record("登录一直没有结果")
            return try await account.state()
        }

        /// 点登录、在「浏览器」里同意、等结果
        @discardableResult
        func signIn(change: (inout [String: String]) -> Void = { _ in }) async throws -> ChatGPTAPI.State {
            let started = try await account.signIn()
            #expect(started.state.signingIn)
            try await fake.approve(started.url, query: change)
            return try await settled()
        }

        func stop() { fake.stop() }
    }

    @Test("登录：登录页地址带齐 OpenAI 要的参数；同意以后换到凭证、核对身份凭证、存进钥匙串，读到能用的模型（藏起来的不列）")
    func signIn() async throws {
        let rig = try Rig()
        defer { rig.stop() }
        #expect(try await rig.account.state() == ChatGPTAPI.State(signedIn: false))
        let started = try await rig.account.signIn()
        #expect(started.url.hasPrefix(rig.fake.endpoints.issuer + "/api/accounts/authorize?"))
        try await rig.fake.approve(started.url)
        let state = try await rig.settled()
        #expect(state == ChatGPTAPI.State(signedIn: true, email: FakeOpenAI.email,
                                          models: [.init(id: "gpt-fake", name: "GPT Fake"), .init(id: "gpt-fake-mini", name: "GPT Fake mini")]))
        let asked = try #require(rig.fake.authorized.first)
        #expect(asked["client_id"] == "dynamic_agent_client" && asked["agent_name_hint"] == "himind", "防：第一次登记没带名字")
        #expect(asked["response_type"] == "code" && asked["code_challenge_method"] == "S256" && asked["resource"] == rig.fake.endpoints.api)
        #expect(asked["scope"] == "openid profile email offline_access resource.invoke chatgpt.tokens.use.direct", "防：没要用订阅额度的权限")
        #expect(asked["redirect_uri"]?.hasPrefix("http://127.0.0.1:") == true && asked["redirect_uri"]?.hasSuffix("/auth/callback") == true,
                "防：跳回的地址写成 localhost（OpenAI 说明不许）")
        #expect(asked["ext_agent_host_id"]?.hasPrefix("urn:uuid:") == true && asked["state"]?.count == 43 && asked["nonce"]?.count == 43)
        let saved = rig.secrets.all
        #expect(Set(saved.keys) == ["host", "login"], "防：留着用不上的编号，或者凭证写到别处")
        #expect(saved["host"] == asked["ext_agent_host_id"])
        let login = try #require(try ChatGPTVault(secrets: rig.secrets).login())
        #expect(login.clientID == FakeOpenAI.issued && login.subject == FakeOpenAI.subject && login.refreshToken == "rt-1")
        #expect(login.expiresAt == rig.clock.date.addingTimeInterval(3600))
    }

    @Test("跳回来的 state 对不上不收，同一回只收第一次；拒绝了说清楚；点不等了、等太久都作废")
    func callback() async throws {
        let rig = try Rig(), quick = try Rig(patience: .milliseconds(300))
        defer { rig.stop(); quick.stop() }
        let started = try await rig.account.signIn()
        #expect(try await rig.fake.approve(started.url) { $0["state"] = "别人的" } == 400, "防：别的网页伪造跳回")
        #expect(try await rig.account.state().signingIn, "防：state 不对也当成登录了一回")
        #expect(try await rig.fake.approve(started.url) { $0 = ["error": "access_denied", "state": $0["state"] ?? ""] } == 200)
        let denied = try await rig.settled()
        #expect(!denied.signedIn && denied.problem == "你在 OpenAI 的页面上没有同意，himind 用不了你的 ChatGPT 订阅")

        _ = try await rig.account.signIn()
        #expect(try await rig.account.cancelSignIn() == ChatGPTAPI.State(signedIn: false), "防：点了不等了还显示正在登录")

        _ = try await quick.account.signIn()
        let waited = try await quick.settled()
        #expect(waited.problem?.contains("没等到 OpenAI 的登录页跳回来") == true, "防：浏览器那边没动静就一直等")
    }

    @Test("换凭证回 invalid_grant：留下 OpenAI 发的编号，下回登录带它、不再带名字（不另登记一个）；登上以后编号收进登录里")
    func invalidGrant() async throws {
        let rig = try Rig()
        defer { rig.stop() }
        rig.fake.exchangeError = "invalid_grant"
        let failed = try await rig.signIn()
        #expect(!failed.signedIn && failed.problem == "OpenAI 没收下这一回的登录（invalid_grant），请再点一次登录")
        #expect(rig.secrets.all["client"] == FakeOpenAI.issued)
        rig.fake.exchangeError = nil
        #expect(try await rig.signIn().signedIn)
        let again = try #require(rig.fake.authorized.last)
        #expect(again["client_id"] == FakeOpenAI.issued && again["agent_name_hint"] == nil, "防：又新登记一个 himind")
        #expect(again["ext_agent_host_id"] == rig.fake.authorized.first?["ext_agent_host_id"], "防：同一台 Mac 换了主机编号")
        #expect(rig.secrets.all["client"] == nil)
    }

    @Test("身份凭证签名不对、nonce 不对、少了 OpenAI 发的编号：都不登录，说清楚")
    func badIdentity() async throws {
        let rig = try Rig()
        defer { rig.stop() }
        rig.fake.signer = FakeOpenAI.makeKey()
        let forged = try await rig.signIn()
        #expect(!forged.signedIn && forged.problem == "核对 OpenAI 发的身份凭证没通过：身份凭证的签名对不上")
        rig.fake.signer = nil
        rig.fake.nonceOverride = "别的 nonce"
        let replayed = try await rig.signIn()
        #expect(!replayed.signedIn && replayed.problem == "核对 OpenAI 发的身份凭证没通过：身份凭证的 nonce 对不上，不是这一回登录的")
        rig.fake.nonceOverride = nil
        try rig.secrets.removeKey(for: "client")
        let unnamed = try await rig.signIn { $0["client_id"] = nil }
        #expect(!unnamed.signedIn && unnamed.problem == "OpenAI 没有发给 himind 软件编号，登记没完成，请再登录一次")
        #expect(try ChatGPTVault(secrets: rig.secrets).login() == nil)
    }

    @Test("登录了但没给用订阅额度的权限：状态里标出来，问的时候说清楚，不拿去问")
    func planOff() async throws {
        let rig = try Rig()
        defer { rig.stop() }
        rig.fake.scope = "email offline_access openid profile resource.invoke"
        let state = try await rig.signIn()
        #expect(state.signedIn && state.planOff && state.models.isEmpty)
        let asked = await rig.account.asker(model: nil).ask([.init(role: "user", content: "hi")])
        #expect(asked == .failure(.init(message: ChatGPTAccount.planOff)) && rig.fake.asked.isEmpty)
    }

    @Test("退出登录：删掉登录和编号，主机编号留着，下回登录照用")
    func signOut() async throws {
        let rig = try Rig()
        defer { rig.stop() }
        try await rig.signIn()
        let host = rig.secrets.all["host"]
        #expect(try await rig.account.signOut() == ChatGPTAPI.State(signedIn: false))
        #expect(rig.secrets.all == ["host": host ?? ""])
        let asked = await rig.account.asker(model: nil).ask([.init(role: "user", content: "hi")])
        #expect(asked == .failure(.init(message: ChatGPTAccount.notSignedIn)))
        try await rig.signIn()
        #expect(rig.fake.authorized.last?["ext_agent_host_id"] == host && rig.fake.authorized.last?["client_id"] == "dynamic_agent_client")
    }
}
