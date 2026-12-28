import Foundation
import Shared
import Synchronization

/// 试跑：拿一条收藏圈圈看，改说明书（PromptAsk）的时候对着真内容看它圈得准不准（提示词第 01 张）。和真整理走同一套读法、问法、核对；
/// 什么都不存：图不去下，认出来的字也不记。标了「不给其他 AI 看」的不收。「整理提示词」还没选模型时，借别的功能选的那个问。
struct PromptTrial: Sendable {
    /// 正文写什么：id 是哪条收藏，feature 借哪个功能选的模型，effort 换一档思考深度
    struct Ask: Decodable, Sendable {
        let id: Int64
        var feature: AIModelAPI.Feature?
        var effort: AIModelAPI.Effort?
    }

    struct Result: Encodable, Sendable {
        struct Found: Encodable, Sendable {
            let prompt: PromptFinding
            /// 可替换处、时间段都写成字，看着方便
            let slots: [String]
            let segments: [String]
        }

        struct Turn: Encodable, Sendable {
            /// 再问那一回：说它哪里不对
            let complaint: String?
            /// 它的原话；没问通的写原因
            let reply: String
            let seconds: Double
            /// 发过去、回过来各多少字
            let sent: Int
            let received: Int
        }

        var found: [Found] = []
        var missed = 0
        var none: String?
        var problem: String?
        var turns: [Turn] = []
        /// 接口报了的才有，一美元的百万分之几
        var cost: Int64?
    }

    let library: Library
    let models: AIModelBook
    var reader: any PictureReading = PictureReader()

    func run(_ ask: Ask) async throws -> Result {
        guard var asker = try await models.asker(for: ask.feature ?? .promptGather) else {
            throw Rejection(status: 428, message: "未选择模型，请在设置的「AI 功能」中为「整理提示词」选择")
        }
        if let effort = ask.effort, var online = asker as? OnlineAsker {
            online.effort = effort
            asker = online
        }
        guard try await !library.withheld(ask.id) else { throw Rejection(status: 409, message: "这条收藏标了「不给其他 AI 看」，不拿去试") }
        var source = try await library.promptSource(ask.id), words: [String: String] = [:]
        for picture in await library.picturesToRead(source) {
            if let path = picture.path { words[picture.url] = try? await reader.read(source.folder.appending(path: path)) }
        }
        if !words.isEmpty { source = try await library.promptSource(ask.id, also: words) }
        let counting = Counting(asker: asker)
        let run = PromptRun(text: source.text, head: source.head, categories: try await library.promptChoices())
        var result = Result()
        switch try await run.go(counting, from: nil, keep: { _ in }) {
        case .done(let done): (result.found, result.missed, result.none) = (done.found.map(Self.shown), done.missed, done.none)
        case .unfit(let why): result.problem = why
        case .failed(let failure): result.problem = failure.message
        case .stopped: result.problem = "已停止"
        }
        (result.turns, result.cost) = counting.log
        return result
    }

    private static func shown(_ one: PromptFinding) -> Result.Found {
        let units = Array(one.text.utf16)
        func words(_ at: Int, _ length: Int) -> String { String(decoding: units[at..<(at + length)], as: UTF16.self) }
        return .init(prompt: one, slots: one.slots.map { words($0.at, $0.length) },
                     segments: one.segments.map { "\($0.start)–\($0.end) 秒：" + words($0.at, $0.length) })
    }

    /// 替它问，一回回记下来
    private final class Counting: AIAsker {
        private let asker: any AIAsker
        private let turns = Mutex<[(Result.Turn, Int64?)]>([])
        var name: String { asker.name }

        init(asker: any AIAsker) { self.asker = asker }

        var log: ([Result.Turn], Int64?) {
            let all = turns.withLock { $0 }, costs = all.compactMap(\.1)
            return (all.map(\.0), costs.isEmpty ? nil : costs.reduce(0, +))
        }

        func ask(_ messages: [AIClient.Message]) async -> Swift.Result<String, AIClient.Failure> { await askLong(messages, web: false).map(\.text) }

        func askLong(_ messages: [AIClient.Message], web: Bool) async -> Swift.Result<AIClient.Reply, AIClient.Failure> {
            let start = ContinuousClock.now, answer = await asker.askLong(messages, web: web)
            let (reply, cost) = switch answer {
            case .success(let one): (one.text, one.cost)
            case .failure(let failure): (failure.message, Int64?.none)
            }
            let turn = Result.Turn(complaint: messages.count > 2 ? messages.last?.content : nil, reply: reply, seconds: AIClient.seconds(since: start),
                                   sent: messages.reduce(0) { $0 + $1.content.count }, received: reply.count)
            turns.withLock { $0.append((turn, cost)) }
            return answer
        }
    }
}
