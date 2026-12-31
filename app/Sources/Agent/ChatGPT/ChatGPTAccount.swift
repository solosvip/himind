import Foundation
import Shared

// 用 ChatGPT 订阅的那个账号（docs/adr/0017，本机 AI 工具第 05 张）：设置里登录、退出、看状态，问的时候要一张没过期的凭证。
// 登录存在钥匙串（ChatGPTVault）；一回登录是一个 ChatGPTSignIn，同一时间只有一回，再点登录、退出登录都作废正在等的那一回。
// 凭证剩不到 2 分钟先续期再给；续期排队：正在续的时候来要的，等同一个结果（OpenAI 说明：续期凭证每续一次换新、旧的作废，两个同时续会把登录续掉）。
// 续期凭证不能用了（invalid_grant 这一类）、OpenAI 不认这个编号了，算登出：删掉登录，状态里说清楚要重新登录；连不上网不算，登录留着。
// 模型名单照 OpenAI 列的（/v1/models 里 visibility 是 list 的，照它的顺序，第一个当默认），放了 10 分钟以上的、看状态时重读。
actor ChatGPTAccount {
    struct Failure: Error, Equatable {
        let message: String
    }

    nonisolated let session: URLSession
    nonisolated let endpoints: ChatGPTEndpoints
    /// 一时不通的自己再问
    nonisolated let again: AskAgain
    private let vault: ChatGPTVault
    private let tokens: ChatGPTTokens
    private let now: @Sendable () -> Date
    private let patience: Duration
    private var loaded = false
    private var login: ChatGPTLogin?
    private var attempt: ChatGPTSignIn?
    private var problem: String?
    private var models: [AIModelAPI.ModelChoice] = []
    private var modelsAt: Date?
    private var renewing: Task<Result<String, Failure>, Never>?

    /// patience 是一回登录最多等多久（检查调短）
    init(secrets: any AISecrets, endpoints: ChatGPTEndpoints, network: URLSessionConfiguration, now: @escaping @Sendable () -> Date = { Date() },
         patience: Duration = .seconds(600), pace: AskPace = AskPace()) {
        again = AskAgain(pace)
        let configuration = network.copy() as? URLSessionConfiguration ?? network
        // 一个字一个字往回送（stream 开着）：两个字之间等 60 秒算断了；整段回话多长见下面
        configuration.timeoutIntervalForRequest = TimeInterval(AIModelAPI.timeoutSeconds)
        // 问一回最多等多久：长活（拆一条收藏）和接口模型一样长
        configuration.timeoutIntervalForResource = TimeInterval(AIClient.Patience.long.seconds)
        session = URLSession(configuration: configuration)
        self.endpoints = endpoints
        vault = ChatGPTVault(secrets: secrets)
        tokens = ChatGPTTokens(endpoints: endpoints, session: session)
        self.now = now
        self.patience = patience
    }

    static let notSignedIn = "ChatGPT 还没登录：到设置「模型」里登录"
    static let planOff = "登录时没给 himind 用订阅额度的权限：到设置「模型」里重新登录，在 OpenAI 的页面上同意"
    static let expired = "ChatGPT 的登录过期了，请到设置「模型」里重新登录"
    static let revoked = "ChatGPT 的登录失效了（可能在 ChatGPT 的设置里断开了 himind），请到设置「模型」里重新登录"

    // MARK: - 设置里用的

    /// 现在的状态；登录着、模型名单放了 10 分钟以上的，先重读名单（读不到照旧回）
    func state() async throws -> ChatGPTAPI.State {
        try load()
        if let login, login.planOn, modelsAt.map({ now().timeIntervalSince($0) > 600 }) ?? true { await readModels() }
        return current()
    }

    /// 开始一回登录（正在等的那一回作废），回登录页地址；登录页跳回来以后在后台换凭证、存下
    func signIn() async throws -> ChatGPTAPI.Started {
        try load()
        attempt?.cancel()
        let next = try ChatGPTSignIn(endpoints: endpoints, hostID: try vault.hostID(), pendingClient: try vault.pendingClient())
        attempt = next
        problem = nil
        Task { await self.settle(next) }
        return ChatGPTAPI.Started(url: next.url.absoluteString, state: current())
    }

    /// 不等这一回了
    func cancelSignIn() -> ChatGPTAPI.State {
        attempt?.cancel()
        attempt = nil
        return current()
    }

    /// 退出登录：删掉钥匙串里的登录和 OpenAI 发的编号（主机编号留着）
    func signOut() throws -> ChatGPTAPI.State {
        try load()
        attempt?.cancel()
        attempt = nil
        try vault.forget()
        login = nil
        problem = nil
        models = []
        modelsAt = nil
        return current()
    }

    private func settle(_ which: ChatGPTSignIn) async {
        let outcome = await which.result(tokens: tokens, now: now, patience: patience)
        guard attempt === which else { return }
        attempt = nil
        switch outcome {
        case .signedIn(let got):
            do { try vault.save(got) } catch {
                AgentLog.write("ChatGPT 的登录存不进钥匙串：\(error)")
                problem = "登录好了，但存不进钥匙串：\(error)"
                return
            }
            login = got
            models = []
            modelsAt = nil
            if got.planOn { await readModels() }
        case .failed(let why, let issued):
            problem = why
            if let issued { try? vault.setPendingClient(issued) }
        case .cancelled:
            break
        }
    }

    // MARK: - 问的时候用的

    nonisolated func asker(model: String?, effort: AIModelAPI.Effort? = nil) -> ChatGPTAsker { ChatGPTAsker(account: self, model: model, effort: effort) }

    /// 功能分配认它的编号（AIModelBook 的 accounts）
    nonisolated func askers(_ id: String, _ choice: AIChoice) -> (any AIAsker)? {
        id == ChatGPTAPI.id ? asker(model: choice.model, effort: choice.effort) : nil
    }

    /// 一张能用的凭证：剩不到 2 分钟的先续期
    func accessToken() async -> Result<String, Failure> {
        do { try load() } catch { return .failure(Failure(message: "读钥匙串里的 ChatGPT 登录没成：\(error)")) }
        guard let login else { return .failure(Failure(message: problem ?? Self.notSignedIn)) }
        guard login.planOn else { return .failure(Failure(message: Self.planOff)) }
        if login.expiresAt.timeIntervalSince(now()) > 120 { return .success(login.accessToken) }
        if let renewing { return await renewing.value }
        let task = Task { await self.renew(login) }
        renewing = task
        let result = await task.value
        renewing = nil
        return result
    }

    /// 接口说凭证不对（401）：当它到期了，下一回先续期
    func expire() {
        login?.expiresAt = .distantPast
    }

    /// 续了期还是 401：登录失效了，删掉
    func revoke() {
        dropLogin(Self.revoked)
    }

    /// 默认用哪个模型：名单里第一个（名单是空的先读一遍）
    func defaultModel() async -> String? {
        if models.isEmpty { await readModels() }
        return models.first?.id
    }

    private func renew(_ old: ChatGPTLogin) async -> Result<String, Failure> {
        guard let refreshToken = old.refreshToken else {
            dropLogin(Self.expired)
            return .failure(Failure(message: Self.expired))
        }
        switch await tokens.refresh(refreshToken, clientID: old.clientID) {
        case .success(let grant):
            // 续的时候退出了、换了账号：这一套不要了
            guard login?.subject == old.subject else { return .failure(Failure(message: problem ?? Self.notSignedIn)) }
            var fresh = old
            fresh.accessToken = grant.accessToken
            fresh.refreshToken = grant.refreshToken ?? old.refreshToken
            fresh.idToken = grant.idToken ?? old.idToken
            fresh.expiresAt = now().addingTimeInterval(TimeInterval(grant.expiresIn))
            fresh.scopes = grant.scopes ?? old.scopes
            do { try vault.save(fresh) } catch { AgentLog.write("续期后的 ChatGPT 登录存不进钥匙串：\(error)") }
            login = fresh
            return fresh.planOn ? .success(fresh.accessToken) : .failure(Failure(message: Self.planOff))
        case .failure(let failure) where failure.error == "invalid_client":
            dropLogin(Self.revoked)
            return .failure(Failure(message: Self.revoked))
        case .failure(let failure) where Self.unusable.contains(failure.error ?? ""):
            dropLogin(Self.expired)
            return .failure(Failure(message: Self.expired))
        case .failure(let failure):
            return .failure(Failure(message: "续期 ChatGPT 的登录没成：\(failure.said)"))
        }
    }

    /// 续期凭证不能用了的那几种（OpenAI 说明 errors-and-recovery「Refresh errors」）
    private static let unusable: Set<String> = ["invalid_grant", "invalid_refresh_token", "token_expired", "refresh_token_expired",
                                                "refresh_token_invalidated", "refresh_token_reused"]

    private func dropLogin(_ why: String) {
        do { try vault.forget() } catch { AgentLog.write("删钥匙串里的 ChatGPT 登录没成：\(error)") }
        login = nil
        models = []
        modelsAt = nil
        problem = why
    }

    /// 读这个账号能用的模型：/v1/models 里 visibility 是 list 的，照 OpenAI 的顺序；读不到不改原来的
    private func readModels() async {
        guard case .success(let token) = await accessToken(), let url = endpoints.api("/models") else { return }
        var request = URLRequest(url: url)
        request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        guard let (data, response) = try? await session.data(for: request), (response as? HTTPURLResponse)?.statusCode == 200,
              let listed = (try? JSONValue.parse(data))?["models"].array else { return }
        models = listed.filter { $0["visibility"].string == "list" }.compactMap { one in
            one["slug"].string.map { AIModelAPI.ModelChoice(id: $0, name: one["display_name"].string ?? $0) }
        }
        modelsAt = now()
    }

    private func load() throws {
        guard !loaded else { return }
        login = try vault.login()
        loaded = true
    }

    private func current() -> ChatGPTAPI.State {
        ChatGPTAPI.State(signedIn: login != nil, email: login?.email, planOff: login.map { !$0.planOn } ?? false, signingIn: attempt != nil,
                         problem: problem, models: login == nil ? [] : models)
    }
}
