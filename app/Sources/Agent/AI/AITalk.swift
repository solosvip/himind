import Foundation

// 一段开着的会话（助手第 02 张，docs/adr/0029）：前面说过的它都记得，每句只交新说的，不用从头带一遍。
// 只为快：真正记着聊天的是资料库（Assistant/AssistantRecords）。这一段随时可以没有——闲久了、换了模型、himind 关了，下一句照记着的另开一段。
// 接口模型、ChatGPT 账号没有这种会话（AIAsker.talk 回 nil），每句把要带的话一起发。
protocol AITalk: Sendable {
    /// 接着说一句，它写一截叫一回 heard，回整段话。没成的、半路取消的，这一段就关了
    func say(_ text: String, heard: @escaping AIClient.Heard) async -> Result<String, AIClient.Failure>
    /// 还接不接得下去
    var isOpen: Bool { get }
    func close() async
}

extension AIAsker {
    func talk(_ rules: String) async -> Result<any AITalk, AIClient.Failure>? { nil }
}
