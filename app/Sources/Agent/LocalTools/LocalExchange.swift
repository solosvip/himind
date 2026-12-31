import Foundation
import Shared

// 问本机 AI 工具的一问一答（本机 AI 工具第 04、06 张）：LocalAsk 管排队、核对签名、这一回的文件夹、沙箱、超时和取消，
// 各家怎么问是一个 LocalExchange——交给它什么、边跑边听、跑完怎么说（ClaudePrint.Exchange 走 -p 那条，AgyAcp.Exchange 走 ACP）。
// 几家共用的出错说法在 LocalExchangeWords，照 Claude Code 先定下来的说。
protocol LocalExchange: Sendable {
    /// 参数（不含程序本身；要套沙箱的由 LocalAsk 套）
    var arguments: [String] { get }
    /// 白名单之外多给的环境变量
    var environment: [String: String] { get }
    var feed: ProgramRun.Feed { get }
    func hear(_ line: String) -> ProgramRun.LineVerdict
    /// 出过字没有：超时时说「未开始回复」还是「没有新的回复」
    var started: Bool { get }
    /// 跑完了（没超时、没取消；是它自己退的，或者 hear 说够了）怎么说
    func finish(_ output: ProgramRun.Output) -> Result<String, AIClient.Failure>
    /// 开着上网的那一问，它搜过、打开过什么；没开的是 nil
    var looked: AIClient.Reply.Looked? { get }
    /// 这一问用掉多少订阅里的额度；它不说的是 nil
    var plan: AIClient.Reply.Plan? { get }
}

extension LocalExchange {
    var looked: AIClient.Reply.Looked? { nil }
    var plan: AIClient.Reply.Plan? { nil }
}

enum LocalExchangeWords {
    static func tooLong(_ name: String) -> AIClient.Failure { .init(message: "回复过长，超出了 \(name) 单次回复的上限", reach: .shorter) }

    /// 用量到上限了：过一会儿就好，叫它的那件事等着接着问（v0.4.678；原来当成出错，用户得自己回来点）；back 是说了几点恢复的，一到就问
    static func usedUp(_ message: String, back: Date? = nil) -> AIClient.Failure {
        // 说的时候已经过了的不作数，照没说的等（不然一秒问一回）
        .init(message: message, temporary: .busy, wait: back.map(\.timeIntervalSinceNow).flatMap { $0 > 0 ? $0 : nil })
    }

    static func offline(_ name: String) -> AIClient.Failure { .init(message: "无法连接 \(name)，请检查网络", temporary: .offline) }

    /// 它那边太忙、出错：它自己已经再问过好几回了，过一会儿再来
    static func trouble(_ name: String) -> AIClient.Failure { .init(message: "\(name) 的服务暂时繁忙或出错，请稍后重试", temporary: .server) }

    /// 选的模型它没有（换了名、下架了）或者这个账号用不了（第 07 张）
    static func noModel(_ name: String) -> String { "\(name) 中没有所选模型，或无权使用此模型" }

    /// 回的话；空的说没回内容
    static func reply(_ text: String, _ name: String) -> Result<String, AIClient.Failure> {
        text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? .failure(.init(message: "\(name) 未返回内容", reach: .unsure)) : .success(text)
    }

    /// 没答完就退了、没起来：照退出码和它说的第一句
    static func exited(_ name: String, _ output: ProgramRun.Output) -> AIClient.Failure {
        guard let status = output.status else { return .init(message: "无法启动 \(name)") }
        let detail = firstSentence(output.err).map { "：\($0)" } ?? ""
        return .init(message: status == 0 ? "\(name) 未返回内容" : "\(name) 异常退出（退出码 \(status)）\(detail)", reach: .unsure)
    }

    /// 原话的第一句，最多 120 个字
    static func firstSentence(_ text: String) -> String? {
        let line = text.split(whereSeparator: \.isNewline).first.map { $0.trimmingCharacters(in: .whitespaces) } ?? ""
        guard !line.isEmpty else { return nil }
        return line.count > 120 ? String(line.prefix(120)) + "…" : line
    }
}
