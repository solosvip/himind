import Foundation
import Shared
import Synchronization

/// 试跑：拿一条收藏圈圈看，改说明书（PromptAsk）的时候对着真内容看它圈得准不准（提示词第 01 张）。和真整理走同一套读法、问法、核对；
/// 什么都不存：图不去下，认出来的字也不记。标了「不给其他 AI 看」的不收。「整理提示词」还没选模型时，借别的功能选的那个问。
/// 写了 questions 的只看认得准不准（提示词第 05 张）：拿判断分类时给它看的那份，问「自动归类」选的那个，几种问法一回问完。
/// 写了 translate 的只看中文翻得好不好（提示词第 08 张）：和点「中文」同一套切法、问法、接法，问「外文翻译」选的那个。
struct PromptTrial: Sendable {
    /// 正文写什么：id 是哪条收藏，feature 借哪个功能选的模型，effort 换一档思考深度；questions 是几道是非题，空着就问正式的那一道；
    /// translate 是从这条收藏里圈出来的一条，照圈的那一回说的抄
    struct Ask: Decodable, Sendable {
        struct Foreign: Decodable, Sendable {
            let text: String
            var slots: [PromptAPI.Span]?
            var segments: [PromptAPI.Segment]?

            /// 位置都在字里头，一处接一处、不重叠：切的时候照着它们下刀，写错了会让整个后台停掉
            var fits: Bool {
                Self.ordered((slots ?? []).map { ($0.at, $0.length) }, within: text.utf16.count)
                    && Self.ordered((segments ?? []).map { ($0.at, $0.length) }, within: text.utf16.count)
            }

            private static func ordered(_ places: [(at: Int, length: Int)], within size: Int) -> Bool {
                var last = 0
                for one in places {
                    guard one.at >= last, one.at < size, one.length > 0, one.length <= size - one.at else { return false }
                    last = one.at + one.length
                }
                return true
            }
        }

        let id: Int64
        var feature: AIModelAPI.Feature?
        var effort: AIModelAPI.Effort?
        var questions: [String]?
        var translate: Foreign?
    }

    struct Translated: Encodable, Sendable {
        /// 接好的整条；没翻成的没有，原因在 problem
        var chinese: PromptAPI.Chinese?
        /// 可替换处翻成了什么字，看着方便
        var slots: [String] = []
        var problem: String?
        var turns: [Result.Turn] = []
    }

    struct Spotted: Encodable, Sendable {
        /// 问的是哪个模型，给它看了多少字；一个字都没有的没问
        let by: String
        let sent: Int
        let questions: [String]
        /// 每道「是」的概率，没答的是 null
        let chances: [Double?]
        let seconds: Double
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
            /// 翻译的：交过去的那几截
            let pieces: String?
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
    var reader: any PictureReading = MacPictureReader()

    func spot(_ id: Int64, _ questions: [String]) async throws -> Spotted {
        guard let decider = try await models.decider() else {
            throw Rejection(status: 428, message: "未选择模型，请在设置的「AI 功能」中为「自动归类」选择")
        }
        try await refuseWithheld(id)
        let asking = questions.isEmpty ? [PromptSpotting.question] : questions
        guard let material = try await library.filingMaterial(id) else { return .init(by: decider.label, sent: 0, questions: asking, chances: [], seconds: 0) }
        let start = ContinuousClock.now
        switch await decider.decide(asking, about: material) {
        case .success(let chances):
            return .init(by: decider.label, sent: material.count, questions: asking, chances: chances, seconds: AIClient.seconds(since: start))
        case .failure(let failure): throw Rejection(status: 502, message: failure.message)
        }
    }

    private func refuseWithheld(_ id: Int64) async throws {
        guard try await !library.withheld(id) else { throw Rejection(status: 409, message: "这条收藏标了「不给其他 AI 看」，不拿去试") }
    }

    /// 借哪个功能选的模型，换不换一档思考深度
    private func asker(_ ask: Ask, or feature: AIModelAPI.Feature, _ unset: String) async throws -> Counting {
        guard let asker = try await models.asker(for: ask.feature ?? feature) else { throw Rejection(status: 428, message: unset) }
        guard let effort = ask.effort, var online = asker as? OnlineAsker else { return Counting(asker: asker) }
        online.effort = effort
        return Counting(asker: online)
    }

    func translate(_ foreign: Ask.Foreign, _ ask: Ask) async throws -> Translated {
        guard foreign.fits else { throw Rejection.badRequest("slots、segments 的位置要在 text 里，照先后写、不重叠") }
        let counting = try await asker(ask, or: .translate, TranslateAPI.noModel)
        try await refuseWithheld(ask.id)
        var out = Translated()
        do {
            let chinese = try await PromptTranslation(foreign.text, slots: foreign.slots ?? [], segments: foreign.segments ?? []).run(with: counting)
            let units = Array(chinese.text.utf16)
            (out.chinese, out.slots) = (chinese, chinese.slots.map { Self.words(units, $0.at, $0.length) })
        } catch let rejection as Rejection { out.problem = rejection.message } catch let failure as AIClient.Failure { out.problem = failure.message }
        out.turns = counting.log.0
        return out
    }

    func run(_ ask: Ask) async throws -> Result {
        let counting = try await asker(ask, or: .promptGather, "未选择模型，请在设置的「AI 功能」中为「整理提示词」选择")
        try await refuseWithheld(ask.id)
        var source = try await library.promptSource(ask.id), words: [String: String] = [:]
        for picture in await library.picturesToRead(source) {
            if let path = picture.path { words[picture.url] = try? await reader.read(source.folder.appending(path: path)) }
        }
        if !words.isEmpty { source = try await library.promptSource(ask.id, also: words) }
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
        return .init(prompt: one, slots: one.slots.map { words(units, $0.at, $0.length) },
                     segments: one.segments.map { "\($0.start)–\($0.end) 秒：" + words(units, $0.at, $0.length) })
    }

    private static func words(_ units: [UInt16], _ at: Int, _ length: Int) -> String { String(decoding: units[at..<(at + length)], as: UTF16.self) }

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
            keep(messages, answer, messages.count > 2 ? messages.last?.content : nil, since: start)
            return answer
        }

        /// 翻译走这一条：再问的那句接在说明书后面
        func ask(_ messages: [AIClient.Message], heard: @escaping AIClient.Heard) async -> Swift.Result<String, AIClient.Failure> {
            let start = ContinuousClock.now, answer = await asker.ask(messages, heard: heard)
            let more = (messages.first?.content ?? "").replacing(PromptTranslation.instructions, with: "").trimmingCharacters(in: .newlines)
            keep(messages, answer.map { .init(text: $0) }, more.isEmpty ? nil : more, pieces: messages.last?.content, since: start)
            return answer
        }

        private func keep(_ messages: [AIClient.Message], _ answer: Swift.Result<AIClient.Reply, AIClient.Failure>, _ complaint: String?,
                          pieces: String? = nil, since start: ContinuousClock.Instant) {
            let (reply, cost) = switch answer {
            case .success(let one): (one.text, one.cost)
            case .failure(let failure): (failure.message, Int64?.none)
            }
            let turn = Result.Turn(complaint: complaint, pieces: pieces, reply: reply, seconds: AIClient.seconds(since: start),
                                   sent: messages.reduce(0) { $0 + $1.content.count }, received: reply.count)
            turns.withLock { $0.append((turn, cost)) }
        }
    }
}
