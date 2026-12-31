import Foundation
@testable import Agent

// 本机的假决策模型（快速决策和技能第 10 张的检查）：三家写法各一条路，照官方文档（2026-12-14）认请求、回话，不调真接口。
//   POST /typesafe/v1/systemone    state、questions（名字 → noul 题），Bearer 密钥
//   POST /google/v1beta/decisions  input、questions（名字 → noul 题），x-goog-api-key
//   POST /openai/v1/decisions      input、questions（一串 predicate 题，各带 name），Bearer 密钥
// 请求里多了别的字段、少了哪样都回 400，像真接口那样；每道题「是」的概率由 chance 定，回 nil 是拒答（只有 OpenAI 有）。
final class FakeDecisionServer: @unchecked Sendable {
    static let key = "decide-0000-good"

    struct Asked: Sendable {
        var path: String
        var model: String?
        var content: String?
        /// 照名字排好的问题（q0、q1……q10 照数字排）
        var questions: [String]
    }

    private let lock = NSLock()
    private var log: [Asked] = []
    private var server: HTTPServer?
    /// 这道题「是」的概率
    var chance: @Sendable (String) -> Double? = { $0.contains("下雨") ? 0.97 : 0.02 }
    /// 照内容给（内容、题目）：写了就不看 chance（新建分类以后找一遍，一条条内容不一样）
    var judge: (@Sendable (String, String) -> Double?)?
    /// 卡着不答：收到的照记，等放开了才答（检查「找到一半停下」用：手上这条一定还没答完，不看机器快慢）
    var holding: Bool {
        get { lock.withLock { held } }
        set { lock.withLock { held = newValue } }
    }
    private var held = false
    /// 最多收几道，多了回 400（阿里云百炼是 16）
    var most = 1000
    /// 接下来几回像谷歌免费档那样回 429「太频繁」（不记进 asked），正文写着过几秒再试（retryDelay，nil 是不写）
    var busy: Int {
        get { lock.withLock { tooMany } }
        set { lock.withLock { tooMany = newValue } }
    }
    private var tooMany = 0
    var busyWait: String? = "7s"
    /// 不收：回这个状态码和这句原话（钱用完了、内容不让过）。only 写了的，只有材料里带这几个字才不收
    struct Refusal: Sendable {
        var status: Int
        var said: String
        var only: String?
    }
    var refuses: Refusal? {
        get { lock.withLock { refusal } }
        set { lock.withLock { refusal = newValue } }
    }
    private var refusal: Refusal?
    /// 回过几回 429
    var refused: Int { lock.withLock { said429 } }
    private var said429 = 0

    static func start() throws -> FakeDecisionServer {
        let fake = FakeDecisionServer()
        let server = try HTTPServer(port: 0, maxBodyBytes: 1 << 20) { [fake] request in fake.answer(request) }
        server.start()
        fake.server = server
        return fake
    }

    var port: UInt16 { server?.port ?? 0 }
    var typesafe: String { "http://127.0.0.1:\(port)/typesafe/v1" }
    var google: String { "http://127.0.0.1:\(port)/google/v1beta" }
    var openai: String { "http://127.0.0.1:\(port)/openai/v1" }
    var asked: [Asked] { lock.withLock { log } }

    func stop() { server?.stop() }

    private func answer(_ request: Request) -> Response {
        let headers = request.head.headers
        let body = (try? JSONValue.parse(request.body)) ?? .null
        guard case .object(let fields) = body else { return Self.wrong("不是 JSON", 400) }
        let contentField: String
        switch request.path {
        case "/typesafe/v1/systemone": contentField = "state"
        case "/google/v1beta/decisions", "/openai/v1/decisions": contentField = "input"
        default: return Self.wrong("Not Found", 404)
        }
        let sent = request.path.hasPrefix("/google") ? headers["x-goog-api-key"] : headers["authorization"]?.replacingOccurrences(of: "Bearer ", with: "")
        guard sent == Self.key else { return Self.wrong("Missing or invalid API key", 401) }
        guard Set(fields.keys) == ["model", contentField, "questions"] else { return Self.wrong("字段不对：\(fields.keys.sorted())", 422) }
        let list = request.path.hasPrefix("/openai")
        guard let questions = list ? Self.listed(body["questions"]) : Self.named(body["questions"]) else { return Self.wrong("questions 不对", 422) }
        guard questions.count <= most else { return Self.wrong("最多 \(most) 道", 400) }
        let refuse = lock.withLock { () -> Bool in
            guard tooMany > 0 else { return false }
            tooMany -= 1
            said429 += 1
            return true
        }
        if refuse { return busyReply() }
        lock.withLock {
            log.append(Asked(path: request.path, model: body["model"].string, content: body[contentField].string, questions: questions.map(\.text)))
        }
        while holding { Thread.sleep(forTimeInterval: 0.01) }
        let content = body[contentField].string ?? ""
        if let refuses, refuses.only.map(content.contains) != false { return Self.wrong(refuses.said, refuses.status) }
        let chance: (String) -> Double? = { [judge, chance] question in judge.map { $0(Self.part(content, question), question) } ?? chance(question) }
        if list {
            // 照文档：答案一串，顺序这里故意反过来，看后台是不是照名字对
            return .json(.object(["model": body["model"], "answers": .array(questions.reversed().map { one in
                guard let chance = chance(one.text) else { return .object(["type": .string("refusal"), "name": .string(one.name)]) }
                return .object(["type": .string("predicate"), "name": .string(one.name), "probability": .double(chance)])
            })]))
        }
        var answers: [String: JSONValue] = [:]
        for one in questions { answers[one.name] = .object(["type": .string("noul"), "noul": .double(chance(one.text) ?? 0)]) }
        return .json(.object(["model": body["model"], "answers": .object(answers)]))
    }

    /// 一次问一批时（FindBatch）题目以「第 n 条」开头：只把第 n 条那一段交给 judge，和一条一问时看的一样
    static func part(_ content: String, _ question: String) -> String {
        guard let match = question.firstMatch(of: /^第 (\d+) 条/), let at = Int(match.1),
              let start = content.range(of: "【第 \(at) 条】\n") else { return content }
        let rest = content[start.upperBound...]
        return String(rest[..<(rest.range(of: "\n\n【第 ")?.lowerBound ?? rest.endIndex)])
    }

    /// 照谷歌免费档的 429 写：一句话里说过几秒再试，details 里 RetryInfo 也写一遍
    private func busyReply() -> Response {
        let said = "Rate limit exceeded for model gemini-decision-1 (limit: 50000 input tokens per minute on Free Tier)."
        var error: [String: JSONValue] = ["code": .int(429), "message": .string(said)]
        if let wait = busyWait {
            error["message"] = .string((error["message"]?.string ?? "") + " Please retry in \(wait).")
            error["details"] = .array([.object(["@type": .string("type.googleapis.com/google.rpc.RetryInfo"), "retryDelay": .string(wait)])])
        }
        return .json(.object(["error": .object(error)]), status: 429)
    }

    private struct Question {
        var name: String
        var text: String
    }

    private static func named(_ raw: JSONValue) -> [Question]? {
        guard case .object(let fields) = raw, !fields.isEmpty else { return nil }
        var questions: [Question] = []
        for (name, one) in fields {
            guard case .object(let parts) = one, Set(parts.keys) == ["type", "instructions"], one["type"].string == "noul",
                  let text = one["instructions"].string else { return nil }
            questions.append(Question(name: name, text: text))
        }
        return questions.sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
    }

    private static func listed(_ raw: JSONValue) -> [Question]? {
        guard let list = raw.array, !list.isEmpty else { return nil }
        var questions: [Question] = []
        for one in list {
            guard case .object(let parts) = one, Set(parts.keys) == ["type", "name", "instructions"], one["type"].string == "predicate",
                  let name = one["name"].string, let text = one["instructions"].string else { return nil }
            questions.append(Question(name: name, text: text))
        }
        return questions
    }

    private static func wrong(_ message: String, _ status: Int) -> Response {
        .json(.object(["error": .object(["message": .string(message)])]), status: status)
    }
}
