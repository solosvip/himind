import Foundation

// 问快速决策的入口（快速决策和技能第 12 张）：给一段材料、一串是非题，按问题的先后回每道「是」的概率（0～1），nil 是那一道没答。
// 分到的是决策模型就照它的写法问（OnlineDecision），是会写字的模型——接口模型、本机 AI 工具、ChatGPT 订阅——就让它从三个词里挑（WrittenDecision）。
// 两种回的都是这一样，后面判断的不分两套写。有一道没问通，整个算没问通：只判了一半的分类不能动手。
protocol DecisionAsker: Sendable {
    /// 用的是哪个：判断记录里写它
    var label: String { get }
    /// 一次最多问几道：多了它自己拆成几次问、每次把整段材料再发一遍（找一遍一次装几条照它算，快速决策和技能第 18 张）
    var mostQuestions: Int { get }
    func decide(_ questions: [String], about content: String) async -> Result<[Double?], AIClient.Failure>
}

/// 决策模型：问谁已经定好的那一个
struct OnlineDecision: DecisionAsker {
    let label: String
    let client: DecisionClient
    let target: DecisionClient.Target

    var mostQuestions: Int { DecisionClient.mostQuestions(target) }

    func decide(_ questions: [String], about content: String) async -> Result<[Double?], AIClient.Failure> {
        await client.ask(target, about: content, questions)
    }
}
