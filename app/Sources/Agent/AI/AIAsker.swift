import Foundation
import Shared

// 统一的问 AI 入口（本机 AI 工具第 02 张，规格 .scratch/本机AI工具/spec.md「统一的问 AI 入口」）：用 AI 的地方（设置里的测试、翻译、
// 整理视频文字，以后的重新排版……）都向「模型」（AIModelBook.asker）要这个功能分到的那一个，拿到一个 AIAsker 问它一句，
// 不再各自拿地址、模型名、密钥。网上模型是一种问法（OnlineAsker，经 AIClient 走 OpenAI 通用格式）；本机 AI 工具以后各是一种
// （第 04～06 张），藏在同一个入口后面，调用的地方不用改。
protocol AIAsker: Sendable {
    /// 叫什么：文字稿上记「由谁整理、翻译」
    var name: String { get }
    /// 问一句，回它说的话；不通时 Failure 里是说成人话的原因
    func ask(_ messages: [AIClient.Message]) async -> Result<String, AIClient.Failure>
    /// 问一句，它写一截就叫一回 heard（翻译一段段显示），最后照样回整段话。不能边写边回的，写完了叫一回
    func ask(_ messages: [AIClient.Message], heard: @escaping AIClient.Heard) async -> Result<String, AIClient.Failure>
    /// 问一件长活（拆一条收藏要好几分钟）：等得久些，报了花多少钱的一起回。
    /// web：这一问可以上网查（知识树沉淀里查证用）；只有能上网的那一种问法真去查，别的照不能上网答
    func askLong(_ messages: [AIClient.Message], web: Bool) async -> Result<AIClient.Reply, AIClient.Failure>
    /// 一件长活边写边听（写一份报告）：开头想得再久也等
    func askLong(_ messages: [AIClient.Message], heard: @escaping AIClient.Heard) async -> Result<String, AIClient.Failure>
    /// 开一段接着说的会话（AITalk，助手用）：rules 是从头到尾都算数的规矩。没有会话这回事的回 nil，每句把要带的话一起发
    func talk(_ rules: String) async -> Result<any AITalk, AIClient.Failure>?
}

extension AIAsker {
    /// 问一句不相干的，看接口通没通：通了是 nil
    func hello() async -> AIClient.Failure? { await ask([.init(role: "user", content: "只回一个字：好")]).failure }

    func ask(_ messages: [AIClient.Message], heard: @escaping AIClient.Heard) async -> Result<String, AIClient.Failure> {
        let whole = await ask(messages)
        if case .success(let text) = whole { heard(text) }
        return whole
    }

    /// 本机 AI 工具、订阅账号平常问也等得久
    func askLong(_ messages: [AIClient.Message], heard: @escaping AIClient.Heard) async -> Result<String, AIClient.Failure> {
        await ask(messages, heard: heard)
    }

    /// 不上网的长活
    func askLong(_ messages: [AIClient.Message]) async -> Result<AIClient.Reply, AIClient.Failure> { await askLong(messages, web: false) }

    /// 本机 AI 工具、订阅账号本来就等得久，也不报花了多少
    func askLong(_ messages: [AIClient.Message], web: Bool) async -> Result<AIClient.Reply, AIClient.Failure> {
        await ask(messages).map { .init(text: $0) }
    }
}

/// 网上模型：照设置里填的接口地址、模型名、密钥问
struct OnlineAsker: AIAsker {
    let client: AIClient
    let name: String
    let url: String
    let model: String
    let key: String?
    /// 功能分配里选的思考深度；nil 不带，照模型自己的默认
    var effort: AIModelAPI.Effort?

    func ask(_ messages: [AIClient.Message]) async -> Result<String, AIClient.Failure> {
        await client.chat(url: url, model: model, key: key, messages: messages, effort: effort)
    }

    func ask(_ messages: [AIClient.Message], heard: @escaping AIClient.Heard) async -> Result<String, AIClient.Failure> {
        await client.stream(url: url, model: model, key: key, messages: messages, effort: effort, heard: heard)
    }

    func askLong(_ messages: [AIClient.Message], heard: @escaping AIClient.Heard) async -> Result<String, AIClient.Failure> {
        await client.stream(url: url, model: model, key: key, messages: messages, effort: effort, long: true, heard: heard)
    }

    func askLong(_ messages: [AIClient.Message], web: Bool) async -> Result<AIClient.Reply, AIClient.Failure> {
        await client.ask(url: url, model: model, key: key, messages: messages, long: true, effort: effort)
    }
}

/// 本机 AI 工具的问法，按编号认：编号是 claude、codex 这类固定的名字，和网上模型的编号（m 加十六进制）不会撞；万一撞了先认网上模型
/// （第 04～06 张接上；检查里接一个假的，证明调用的地方不用改）。第二个是功能分配里跟着功能选的那几样。
/// 不认得的编号回 nil
typealias LocalAskers = @Sendable (String, AIChoice) -> (any AIAsker)?

/// 一个功能用本机 AI 工具、订阅账号时另选的：用它的哪个模型（第 07 张）、想多深（第 12 张）；没选的用它自己的默认
struct AIChoice: Sendable, Equatable {
    var model: String?
    var effort: AIModelAPI.Effort?
}
