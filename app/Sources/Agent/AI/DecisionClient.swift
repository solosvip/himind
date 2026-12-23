import Foundation
import Shared

// 问决策模型几道是非题（快速决策和技能第 10 张，docs 见 .scratch/快速决策和技能/调研/决策模型.md）：给一段材料、一串问题，
// 按问题的先后回每道「是」的概率（0～1）。决策模型不写字，只回概率，所以不走 AIAsker 那个问一句回一段话的入口。
// 三家写法（2026-12-14 照各家官方文档）：
//   TypeSafe  POST <地址>/systemone，密钥在 Authorization；阿里云百炼、火山方舟、OpenRouter、本机的 Chinese Decision 都是这一套
//   谷歌      POST <地址>/decisions，密钥在 x-goog-api-key，材料叫 input
//   OpenAI    POST <地址>/decisions，密钥在 Authorization，问题是一串、每道带名字，可能拒答
// 一次问不下的分几次问，再照原来的顺序接起来；有一次没问通，整个算没问通（免得只判了一半的分类就动手）。
struct DecisionClient: Sendable {
    let client: AIClient

    /// 问谁：照哪家的写法、接口地址、模型名、密钥
    struct Target: Sendable, Equatable {
        var format: AIModelAPI.DecisionFormat
        var url: String
        var model: String
        var key: String?
    }

    /// 每道题「是」的概率，和 questions 一样多、一样的先后；nil 是那一道没答（拒答）
    func ask(_ target: Target, about content: String, _ questions: [String]) async -> Result<[Double?], AIClient.Failure> {
        guard let endpoint = AIClient.endpoint(target.url, ending: Self.ending(target.format)) else {
            return .failure(.init(message: AIModelBook.badURL))
        }
        var answers: [Double?] = []
        let most = Self.mostQuestions(target.format, host: endpoint.host ?? "")
        for start in stride(from: 0, to: questions.count, by: most) {
            let some = Array(questions[start..<min(start + most, questions.count)])
            switch await client.post(endpoint, headers: Self.headers(target, host: endpoint.host ?? ""), body: Self.body(target, content, some)) {
            case .failure(let failure): return .failure(failure)
            case .success(let reply):
                guard let read = Self.answers(target.format, reply, count: some.count) else {
                    return .failure(.init(message: "接口返回的内容不是 \(Self.name(target.format)) 的格式，请检查接口地址和照哪家的写法"))
                }
                answers += read
            }
        }
        return .success(answers)
    }

    /// 设置里点「测试」：问一道答案是「是」的、一道答案是「不是」的。连得上但答错了也算不通——这个模型判不了
    func tryOut(_ target: Target) async -> AIModelAPI.Tested {
        let start = ContinuousClock.now
        let result = await ask(target, about: Self.testContent, Self.testQuestions)
        let seconds = AIClient.seconds(since: start)
        switch result {
        case .failure(let failure): return .init(ok: false, seconds: seconds, message: failure.message)
        case .success(let answers):
            guard let rain = answers[0], let money = answers[1], rain > 0.5, money < 0.5 else {
                return .init(ok: false, seconds: seconds, message: "测试题没有答对，这个模型可能不适合做判断")
            }
            return .init(ok: true, seconds: seconds, message: "")
        }
    }

    static let testContent = "今天下了一整天的雨，出门记得带伞。"
    static let testQuestions = ["这段话提到下雨了吗？", "这段话提到股票了吗？"]

    // MARK: - 三家的写法

    static func ending(_ format: AIModelAPI.DecisionFormat) -> String {
        switch format {
        case .typesafe: "/systemone"
        case .google, .openai: "/decisions"
        }
    }

    static func name(_ format: AIModelAPI.DecisionFormat) -> String {
        switch format {
        case .typesafe: "TypeSafe"
        case .google: "谷歌"
        case .openai: "OpenAI"
        }
    }

    /// 问这一个一次最多几道（地址不对的照 1 算，反正问不通）
    static func mostQuestions(_ target: Target) -> Int {
        guard let endpoint = AIClient.endpoint(target.url, ending: ending(target.format)) else { return 1 }
        return mostQuestions(target.format, host: endpoint.host ?? "")
    }

    /// 一次最多问几道：阿里云百炼 16、谷歌 1000、OpenAI 400；TypeSafe 自己不限题数，照 Chinese Decision 的 64
    static func mostQuestions(_ format: AIModelAPI.DecisionFormat, host: String) -> Int {
        switch format {
        case .typesafe: host.hasSuffix(".aliyuncs.com") ? 16 : 64
        case .google: 1000
        case .openai: 400
        }
    }

    private static func headers(_ target: Target, host: String) -> [String: String] {
        guard target.format != .google else {
            guard let key = target.key, !key.isEmpty else { return [:] }
            return ["x-goog-api-key": key]
        }
        var headers = AIClient.bearer(target.key)
        // 火山方舟的决策接口还在测试，要多带这一个才开
        if host.hasSuffix(".volces.com") { headers["ark-beta-systemone-api"] = "true" }
        return headers
    }

    /// 问题的名字用 q0、q1……：分类的名字是用户起的，什么字都有
    private static func label(_ at: Int) -> String { "q\(at)" }

    private static func body(_ target: Target, _ content: String, _ questions: [String]) -> JSONValue {
        let model = JSONValue.string(target.model), content = JSONValue.string(content)
        if target.format == .openai {
            let list = questions.enumerated().map { at, text in
                JSONValue.object(["type": .string("predicate"), "name": .string(label(at)), "instructions": .string(text)])
            }
            return .object(["model": model, "input": content, "questions": .array(list)])
        }
        var named: [String: JSONValue] = [:]
        for (at, text) in questions.enumerated() { named[label(at)] = .object(["type": .string("noul"), "instructions": .string(text)]) }
        return .object(["model": model, target.format == .google ? "input" : "state": content, "questions": .object(named)])
    }

    /// 读回每道的概率；不是这一家的格式、少了哪一道、概率不在 0～1 里都算读不懂（回 nil）
    static func answers(_ format: AIModelAPI.DecisionFormat, _ reply: JSONValue?, count: Int) -> [Double?]? {
        guard let reply else { return nil }
        var found: [String: JSONValue] = [:]
        if format == .openai {
            guard let list = reply["answers"].array else { return nil }
            for one in list { if let name = one["name"].string { found[name] = one } }
        } else {
            for at in 0..<count { found[label(at)] = reply["answers"][label(at)] }
        }
        var answers: [Double?] = []
        for at in 0..<count {
            guard let one = found[label(at)], one != .null else { return nil }
            if one["type"].string == "refusal" {
                answers.append(nil)
                continue
            }
            guard let chance = one[format == .openai ? "probability" : "noul"].number, (0...1).contains(chance) else { return nil }
            answers.append(chance)
        }
        return answers
    }
}
