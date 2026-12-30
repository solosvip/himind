import Foundation
import Shared
@testable import Agent

/// 和助手说话的检查用的一张桌子（助手第 02 张）：一个后台，加几个假的模型。说的话全是编的。
struct AssistantDesk {
    typealias API = AssistantAPI

    /// 假的模型：记着每回交过来什么，照 answer 回。talks 是有没有会话这回事（本机工具有，接口没有）
    final class Listener: AIAsker, @unchecked Sendable {
        let name: String, talks: Bool
        private let lock = NSLock()
        private var questions: [[AIClient.Message]] = [], sessions: [Talk] = [], held = false
        private var replying: @Sendable (String) -> Result<String, AIClient.Failure> = { .success("答：" + $0) }

        init(_ name: String, talks: Bool = false) { (self.name, self.talks) = (name, talks) }

        /// 没有会话的那几问，一问一组
        var asked: [[AIClient.Message]] { lock.withLock { questions } }
        /// 开过的几段会话
        var opened: [Talk] { lock.withLock { sessions } }
        /// 照交过来的最后一段话回什么
        var answer: @Sendable (String) -> Result<String, AIClient.Failure> {
            get { lock.withLock { replying } }
            set { lock.withLock { replying = newValue } }
        }
        /// 写了头两个字就停住，等检查放开
        var holding: Bool {
            get { lock.withLock { held } }
            set { lock.withLock { held = newValue } }
        }

        func ask(_ messages: [AIClient.Message]) async -> Result<String, AIClient.Failure> { await ask(messages, heard: { _ in }) }

        func ask(_ messages: [AIClient.Message], heard: @escaping AIClient.Heard) async -> Result<String, AIClient.Failure> {
            lock.withLock { questions.append(messages) }
            return await reply(messages.last?.content ?? "", heard)
        }

        func talk(_ rules: String) async -> Result<any AITalk, AIClient.Failure>? {
            guard talks else { return nil }
            let talk = Talk(rules, self)
            lock.withLock { sessions.append(talk) }
            return .success(talk)
        }

        fileprivate func reply(_ said: String, _ heard: AIClient.Heard) async -> Result<String, AIClient.Failure> {
            let result = answer(said)
            if holding, case .success(let text) = result { heard(String(text.prefix(2))) }
            while holding, !Task.isCancelled { try? await Task.sleep(for: .milliseconds(10)) }
            return Task.isCancelled ? .failure(.init(message: "已取消")) : result
        }
    }

    /// 一段假的会话：说过的几句记着。cut 是它自己断了
    final class Talk: AITalk, @unchecked Sendable {
        let rules: String
        private let listener: Listener, lock = NSLock()
        private var lines: [String] = [], open = true

        init(_ rules: String, _ listener: Listener) { (self.rules, self.listener) = (rules, listener) }

        var said: [String] { lock.withLock { lines } }
        var isOpen: Bool { lock.withLock { open } }
        func cut() { lock.withLock { open = false } }
        func close() async { cut() }

        func say(_ text: String, heard: @escaping AIClient.Heard) async -> Result<String, AIClient.Failure> {
            lock.withLock { lines.append(text) }
            let result = await listener.reply(text, heard)
            if case .failure = result { cut() }
            return result
        }
    }

    let agent: TestAgent
    let clock: TestClock

    /// 第一个是「助手」选的
    static func start(_ listeners: Listener..., limits: Assistant.Limits = .init(), library: URL? = nil) async throws -> AssistantDesk {
        let clock = TestClock()
        let agent = try await TestAgent.start(library: library, clock: clock, localAskers: { id, _ in listeners.first { $0.name == id } },
                                              assistantLimits: limits)
        let desk = AssistantDesk(agent: agent, clock: clock)
        if let first = listeners.first { try await desk.choose(first.name) }
        return desk
    }

    func choose(_ model: String) async throws {
        _ = try await agent.agent.library.updateAIModels { $0.uses[AIModelAPI.Feature.assistant.rawValue] = model }
    }

    func post(_ path: String, _ body: [String: JSONValue] = [:]) async throws -> TestAgent.Reply { try await agent.post(path, .object(body), origin: nil) }

    /// 说一句，不等它答
    func begin(_ text: String) async throws -> API.Line { try Self.read(try await post(API.say, ["text": .string(text)])) }

    /// 说一句，等它答完、该压的也压完
    @discardableResult func say(_ text: String) async throws -> API.Line {
        let line = try await begin(text)
        await agent.agent.assistant.idle()
        return try await self.line(line.id)
    }

    func line(_ id: Int64) async throws -> API.Line { try Self.read(try await agent.get("\(API.line)?id=\(id)")) }
    func lines() async throws -> [API.Line] { try Self.read(try await agent.get(API.talk), API.Talk.self).lines }

    static func read<T: Decodable>(_ reply: TestAgent.Reply, _ type: T.Type = T.self) throws -> T { try WindowAPI.decoder.decode(T.self, from: reply.data) }

    /// 等到正在答的那句写出字来
    func written(_ id: Int64) async throws -> API.Line {
        for _ in Patience() {
            let line = try await line(id)
            if !line.answer.isEmpty { return line }
            try await Task.sleep(for: .milliseconds(10))
        }
        return try await line(id)
    }
}
