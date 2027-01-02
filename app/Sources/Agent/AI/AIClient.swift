import Foundation
import Shared

// 问 AI 模型一句话（第 1 段第 22 张工单）：OpenAI 通用格式，POST <接口地址>/chat/completions，密钥放在 Authorization: Bearer 里。
// OpenRouter、各家官方的 OpenAI 兼容接口、本机的模型（Freetoken 这类）都这么问。用 AI 的地方不直接用它，经问 AI 的入口（AIAsker）拿到网上模型（OnlineAsker）再问。
// 不通时把原因说成人话（连不上、密钥不对、模型名不对、额度用完……），后面接上接口自己说的那句。
// 检查里后台带 --offline 启动，只连得上本机（检查自己开的假 AI 服务）。
struct AIClient: Sendable {
    let sessions: [Patience: URLSession]
    /// 一时不通的自己再问
    private(set) var again: AskAgain

    /// 一回最多等多久
    enum Patience: CaseIterable, Sendable {
        /// 平常问一句
        case short
        /// 画一张图：当场画完才回话的，要等到画完（ImageClient）。单子可能已经收下的不再下，画一张付一次钱
        case drawing
        /// 长活（拆一条收藏）：长文拆成好几份，会想的模型要写好几分钟；和本机 AI 工具起步等的一样（LocalAsk.Limits）
        case long
        /// 边写边回的（AIClient+Stream）：两截字之间等这么久算断了，一直有字来就一直收
        case flowing

        var seconds: Int {
            switch self {
            case .short, .flowing: AIModelAPI.timeoutSeconds
            case .drawing: AIModelAPI.drawingSeconds
            case .long: 20 * 60
            }
        }
        /// 从问到回完一共最多多久
        var whole: Int { self == .flowing ? 20 * 60 : seconds * 2 }
        /// 等满了怎么说
        var plain: String { self == .short || self == .flowing ? "\(seconds) 秒" : "\(seconds / 60) 分钟" }
    }

    init(network: URLSessionConfiguration, pace: AskPace = AskPace()) {
        again = AskAgain(pace)
        func session(_ patience: Patience) -> URLSession {
            let configuration = network.copy() as? URLSessionConfiguration ?? network
            // 不一句一句往回送（stream 关着）：模型想得久，回话前一直没有字节，不能照下载图片那样 30 秒没动静就算断了
            configuration.timeoutIntervalForRequest = TimeInterval(patience.seconds)
            configuration.timeoutIntervalForResource = TimeInterval(patience.whole)
            return URLSession(configuration: configuration)
        }
        sessions = Dictionary(uniqueKeysWithValues: Patience.allCases.map { ($0, session($0)) })
    }

    /// 一样的问法，换个再问的快慢
    func paced(_ pace: AskPace) -> AIClient {
        var client = self
        client.again = AskAgain(pace)
        return client
    }

    struct Failure: Error, Equatable {
        /// 给设置里「测试」看的：原因加上接口自己说的那句
        let message: String
        /// 包装过的一句，不带接口的原话（找一遍那一块写这句，原话进日志；2026-12-15 用户：错误本体不给用户看）；nil 是 message 本来就是人话
        var brief: String?
        /// 暂时不通、过一会儿多半就好：太频繁或额度满了（429）、服务出错（5xx）、网断了或连不上
        var temporary: Temporary?
        /// 接口说过几秒再试（RetryAfter）、订阅说几点恢复；没说是 nil
        var wait: Double?
        /// 换一件事问，还行不行。暂时不通的里只有等满了没回话的写它（说不准，AIClient+Stream）
        var reach = Reach.everything
        /// 暂时不通，可当场再问也没用（AskAgain 开头写了是哪几种）：排着队的过一会儿再来
        var later = false

        enum Reach: Sendable {
            /// 都不行：密钥、余额、没这个模型、没登录
            case everything
            /// 说不准：接口不收这一问、没回内容、程序自己退了
            case unsure
            /// 就这一件不行：不肯答
            case thisOne
            /// 短一点就行：这一段太长，或回话写到一半到了上限（拆的时候对半分开再问）
            case shorter
        }

        enum Temporary: String, Sendable {
            case busy, server, offline

            /// 排着队的活（拆解、沉淀）等它好的时候写的那句
            var waits: String {
                switch self {
                case .busy: "模型繁忙，稍后自动继续"
                case .server: "模型服务出错，稍后自动继续"
                case .offline: "无法连接模型，恢复后自动继续"
                }
            }
        }

        /// 给用户看的那句
        var plain: String { brief ?? message }

        /// 排着队的活等它好的时候写的那句：要等很久的是额度用完了，不是忙
        var waits: String? {
            if temporary == .busy, let wait, wait > 1800 { return "模型的额度已用完，稍后自动继续" }
            return temporary?.waits
        }

        /// 排着队的活第几回（从 1 起）碰上暂时不通，歇多少秒再来：接口说了的照它说的，老是说几秒又不通的一回比一回久；没说的照 delays。
        /// 连不上的最多歇两分钟：没连上就没问出去，网一好就该接上
        func rests(_ turn: Int, _ delays: [TimeInterval]) -> TimeInterval {
            let own = delays[min(max(turn, 1), delays.count) - 1]
            guard let wait else { return temporary == .offline ? min(own, 120) : own }
            return turn > 1 ? max(wait, own) : wait
        }
    }

    struct Message: Sendable {
        var role: String
        var content: String
        /// 跟着这一句的图，照先后（认图里的字用，图片文字第 01 张）
        var pictures: [Picture] = []
    }

    /// 一张图：什么格式（image/jpeg）、原样的内容
    struct Picture: Sendable {
        var type: String
        var data: Data

        /// 接口里直接写在地址那一格的样子
        var inline: String { "data:\(type);base64,\(data.base64EncodedString())" }
    }

    /// 接口地址写到 /v1 为止（各家文档里给的就是这个），也认写到 ending（问话是 /chat/completions，语音转文字的 OnlineSpeech 另给）的；
    /// 不是 http、https 的不认
    static func endpoint(_ url: String, ending: String = "/chat/completions") -> URL? {
        guard var parts = URLComponents(string: url.trimmingCharacters(in: .whitespacesAndNewlines)),
              let scheme = parts.scheme?.lowercased(), scheme == "http" || scheme == "https", parts.host?.isEmpty == false else { return nil }
        var path = parts.path
        while path.hasSuffix("/") { path.removeLast() }
        if !path.hasSuffix(ending) { path += ending }
        parts.path = path
        return parts.url
    }

    /// 回的话，连它报的花费
    struct Reply: Sendable, Equatable {
        var text: String
        /// 花了多少钱，一美元的百万分之几；没报的是 nil（走订阅的、多数接口都不报）
        var cost: Int64?
        /// 上网查过的：搜了哪些词、打开了哪些网址。这一问没有上网的工具是 nil
        var looked: Looked?
        /// 用的是订阅里的额度，它说了用掉多少；别的是 nil
        var plan: Plan?

        /// 没有真收钱，照接口价折合多少（一美元的百万分之几）；这一周的额度用到几成（0～1）、什么时候重新算
        struct Plan: Sendable, Equatable {
            struct Week: Sendable, Equatable {
                var used: Double
                var resets: Date
            }

            var worth: Int64?
            var week: Week?
        }

        struct Looked: Sendable, Equatable {
            var searched: [String] = []
            var opened: [String] = []
        }
    }

    /// 问一句，回模型说的话
    func chat(url: String, model: String, key: String?, messages: [Message], effort: AIModelAPI.Effort? = nil) async -> Result<String, Failure> {
        await ask(url: url, model: model, key: key, messages: messages, long: false, effort: effort).map(\.text)
    }

    /// 问一句。long 是长活：最多等 20 分钟，回话写到一半就到头了的算没成（少一截的拆出来是残的）。
    /// effort 是思考深度，没选的不带；选了高以上的，平常一句也照长活等（想的时候一个字都不回）
    func ask(url: String, model: String, key: String?, messages: [Message], long: Bool, effort: AIModelAPI.Effort? = nil) async -> Result<Reply, Failure> {
        guard let endpoint = Self.endpoint(url) else {
            return .failure(Self.badAddress)
        }
        let body = Self.body(model: model, messages: messages, effort: effort, host: endpoint.host, stream: false)
        switch await post(endpoint, headers: Self.bearer(key), body: body, patience: long || Self.slow(effort) ? .long : .short) {
        case .failure(let failure): return .failure(Self.refusedEffort(failure, effort))
        case .success(let reply): return Self.reply(reply, long: long)
        }
    }

    static let badAddress = Failure(message: "接口地址应以 http:// 或 https:// 开头，例如 https://openrouter.ai/api/v1")

    /// 问的那一段；stream 是边写边回
    static func body(model: String, messages: [Message], effort: AIModelAPI.Effort?, host: String?, stream: Bool) -> JSONValue {
        var fields: [String: JSONValue] = [
            "model": .string(model),
            "messages": .array(messages.map { .object(["role": .string($0.role), "content": content($0)]) }),
            "stream": .bool(stream),
        ]
        if let effort { fields.merge(thinking(effort, host: host)) { $1 } }
        return .object(fields)
    }

    /// 带图的一句：字一段、图一张张跟在后面
    private static func content(_ message: Message) -> JSONValue {
        guard !message.pictures.isEmpty else { return .string(message.content) }
        return .array([.object(["type": .string("text"), "text": .string(message.content)])]
            + message.pictures.map { .object(["type": .string("image_url"), "image_url": .object(["url": .string($0.inline)])]) })
    }

    /// 想得深的，开口前一个字都不回，要照长活等
    static func slow(_ effort: AIModelAPI.Effort?) -> Bool { effort.map { [.high, .xhigh, .max].contains($0) } ?? false }

    /// 一次回完的那份：回的话、花了多少
    static func reply(_ reply: JSONValue?, long: Bool) -> Result<Reply, Failure> {
        if let failure = wrapped(reply) { return .failure(failure) }
        guard let first = reply?["choices"].array?.first else {
            return .failure(Failure(message: "接口返回的内容不是 OpenAI 兼容格式（缺少 choices），接口地址通常以 /v1 结尾"))
        }
        if long, first["finish_reason"].string == "length" { return .failure(Failure(message: "回复过长，超出了所选模型单次回复的上限", reach: .shorter)) }
        if first["finish_reason"].string == "content_filter", first["message"]["content"].string?.isEmpty != false {
            return .failure(Failure(message: reviewed, reach: .thisOne))
        }
        // OpenRouter 这几家在 usage.cost 里报这一问花了多少美元；不像个价钱的当没报（太大的数换成整数时后台会退出）
        let cost = (reply?["usage"]["cost"].number).flatMap { $0 >= 0 && $0 <= 1000 ? Int64(($0 * 1_000_000).rounded()) : nil }
        return .success(Reply(text: first["message"]["content"].string ?? "", cost: cost))
    }

    /// 思考深度怎么写：OpenAI 通用格式是 reasoning_effort（Gemini 的兼容接口也认它，https://ai.google.dev/gemini-api/docs/openai）；
    /// OpenRouter 的说明里写的是 reasoning.effort（https://openrouter.ai/docs/guides/best-practices/reasoning-tokens，2026-12-25 查）
    static func thinking(_ effort: AIModelAPI.Effort, host: String?) -> [String: JSONValue] {
        let router = host.map { $0 == "openrouter.ai" || $0.hasSuffix(".openrouter.ai") } ?? false
        return router ? ["reasoning": .object(["effort": .string(effort.rawValue)])] : ["reasoning_effort": .string(effort.rawValue)]
    }

    /// 带着思考深度问、接口说这一项不对的：说清楚是思考深度的事、去哪里改。不悄悄去掉它再问（那样选了等于没选）
    static func refusedEffort(_ failure: Failure, _ effort: AIModelAPI.Effort?) -> Failure {
        guard let effort, failure.reach == .unsure, failure.temporary == nil else { return failure }
        let said = failure.message.lowercased()
        guard ["reasoning", "effort", "thinking"].contains(where: said.contains) else { return failure }
        let plain = "所选模型不支持「\(effort.name)」的思考深度，请到设置「AI 功能」中换一档"
        let tail = failure.message.range(of: "接口返回：").map { "。" + failure.message[$0.lowerBound...] } ?? ""
        return Failure(message: plain + tail, brief: plain)
    }

    /// 从 start 到现在几秒（测试写「连接正常 · 0.8 秒」）
    static func seconds(since start: ContinuousClock.Instant) -> Double {
        let took = ContinuousClock.now - start
        return Double(took.components.seconds) + Double(took.components.attoseconds) / 1e18
    }

    /// 密钥放在 Authorization 里的写法；没填密钥的不带
    static func bearer(_ key: String?) -> [String: String] {
        guard let key, !key.isEmpty else { return [:] }
        return ["Authorization": "Bearer \(key)"]
    }

    /// 把正文发过去、收回话（决策模型的 DecisionClient、画图的 ImageClient 也经它）：不是 200 的、连不上的原因说成人话；回的不是 JSON 是 nil
    func post(_ endpoint: URL, headers: [String: String], body: JSONValue, patience: Patience = .short) async -> Result<JSONValue?, Failure> {
        var request = URLRequest(url: endpoint)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = try? body.encoded()
        let door = AskAgain.door(endpoint.host, headers.values.sorted().joined(), body["model"].string)
        return await again(door) {
            await load(request, headers: headers, patience: patience).flatMap { data in
                let reply = try? JSONValue.parse(data)
                guard var failure = Self.wrapped(reply) else { return .success(reply) }
                if patience == .drawing, failure.temporary == .server { failure.later = true }
                return .failure(failure)
            }
        }
    }

    /// 问一个网址要东西（画图的问画到哪了），原样回来；没成的由叫它的隔一会儿再看
    func get(_ endpoint: URL, headers: [String: String] = [:]) async -> Result<Data, Failure> {
        await load(URLRequest(url: endpoint), headers: headers, patience: .short)
    }

    /// 取一样只此一份的东西（画好的图，钱已经花了）：断了自己再取
    func fetch(_ endpoint: URL) async -> Result<Data, Failure> { await again(AskAgain.door(endpoint.host)) { await get(endpoint) } }

    private func load(_ plain: URLRequest, headers: [String: String], patience: Patience) async -> Result<Data, Failure> {
        var request = plain
        for (name, value) in headers { request.setValue(value, forHTTPHeaderField: name) }
        let host = request.url?.host ?? request.url?.absoluteString ?? ""
        let began = Date()
        let data: Data
        let response: URLResponse
        do {
            (data, response) = try await sessions[patience]!.data(for: request)
        } catch let error as URLError {
            // 长活、画图等满了：不是断网，是这一件做不完，等一等再问还是这样，白花钱
            let full = patience != .short && error.code == .timedOut && Date().timeIntervalSince(began) > Double(patience.seconds) * 0.9
            let offline = Self.offline.contains(error.code) && !full
            return .failure(Failure(message: Self.reason(error, host: host, waited: patience.plain), temporary: offline ? .offline : nil,
                                    reach: full ? .unsure : .everything,
                                    later: error.code == .timedOut || patience == .drawing && !Self.unsent.contains(error.code)))
        } catch {
            return .failure(Failure(message: error.localizedDescription))
        }
        let http = response as? HTTPURLResponse
        guard http?.statusCode != 200 else { return .success(data) }
        var failure = Self.refused(http, data)
        if patience == .drawing, failure.temporary == .server { failure.later = true }
        return .failure(failure)
    }

    // MARK: - 不通的原因（是哪一种在 AIClient+Refused 里认）

    /// 接口不收的：说太长了就是这一件的事；别的 400、422 说不准（也可能这个模型根本不认我们的写法），剩下的（密钥、余额、地址）换一件也一样
    static func reach(status: Int, said: String) -> Failure.Reach {
        guard [400, 413, 422].contains(status) else { return .everything }
        let lower = said.lowercased()
        let words = ["context length", "context window", "context_length", "too long", "too many tokens", "maximum number of tokens"]
        return status == 413 || words.contains(where: lower.contains) ? .shorter : .unsure
    }

    static func reason(_ error: URLError, host: String, waited: String = Patience.short.plain) -> String {
        switch error.code {
        case .timedOut: "接口在 \(waited)内没有响应，可能繁忙或地址有误"
        case .cannotFindHost, .dnsLookupFailed: "找不到 \(host)，请检查接口地址"
        case .cannotConnectToHost: "无法连接 \(host)，该服务可能未启动（本机模型需先打开）"
        case .notConnectedToInternet, .networkConnectionLost, .dataNotAllowed: "网络已断开，无法连接 \(host)"
        case .secureConnectionFailed: "无法与 \(host) 建立加密连接，请稍后重试，或检查地址是否应以 http:// 开头"
        case .serverCertificateUntrusted, .serverCertificateHasBadDate, .serverCertificateNotYetValid,
             .serverCertificateHasUnknownRoot, .clientCertificateRejected:
            "无法与 \(host) 建立加密连接，请检查地址是否应以 http:// 开头"
        default: "无法连接 \(host)：\(error.localizedDescription)"
        }
    }

    /// 网断了、连不上、握不上手、超时：过一会儿多半就好（找不到地址的多半是地址写错了，不算）
    static let offline: Set<URLError.Code> = [.timedOut, .notConnectedToInternet, .networkConnectionLost, .cannotConnectToHost,
                                              .secureConnectionFailed, .dataNotAllowed]
    /// 里面一定还没发出去的
    static let unsent: Set<URLError.Code> = [.notConnectedToInternet, .cannotConnectToHost, .secureConnectionFailed, .dataNotAllowed]

    /// 包装过的一句，不带接口的原话、不带状态码
    static func brief(status: Int) -> String {
        switch status {
        case 401: "所选模型的密钥不对，请到设置的「模型」里检查"
        case 403: "所选模型的接口拒绝了请求，可能是密钥、余额或权限的问题，请到设置的「模型」里测试"
        case 404: "所选模型的接口地址或模型名不对，请到设置的「模型」里检查"
        case 400, 422: "所选模型不接受这次的请求，请到设置的「模型」里检查模型名"
        case 402: "所选模型的账户余额不足"
        case 429: "所选模型的额度用完了"
        case 500...599: "所选模型的服务暂时出错"
        default: "所选模型返回了错误"
        }
    }

    static func reason(status: Int, said: String) -> String {
        let tail = said.isEmpty ? "" : "。接口返回：\(said)"
        return switch status {
        case 401: "密钥无效（401）\(tail)"
        case 403: "接口拒绝了请求（403），可能是密钥、余额或权限的问题\(tail)"
        case 404: "接口地址或模型名有误（404）\(tail)"
        case 400, 422: "接口无法处理此请求（\(status)），请检查模型名\(tail)"
        case 402: "账户余额不足（402）\(tail)"
        case 429: "请求过于频繁或额度已用完（429）\(tail)"
        case 500...599: "接口服务出错（\(status)），请稍后重试\(tail)"
        default: "接口返回错误（\(status)）\(tail)"
        }
    }

    /// 接口自己说的那句：OpenAI 格式是 {"error": {"message": …}}，也有直接写 {"error": "…"}、{"message": …} 的；都不是就取正文前一段
    static func said(_ reply: JSONValue?, _ data: Data) -> String {
        let text = reply?["error"]["message"].string ?? reply?["error"].string ?? reply?["message"].string
            ?? String(decoding: data.prefix(400), as: UTF8.self)
        let line = text.split(whereSeparator: \.isNewline).joined(separator: " ").trimmingCharacters(in: .whitespaces)
        return line.count > 200 ? String(line.prefix(200)) + "…" : line
    }
}
