import Foundation

// 和 Antigravity 开着说（助手第 02 张）：握手、开会话、换模型和问一句的一样（AgyAcp 开头写着每一步为什么），开好以后在同一个会话里一句句问。
// 头一句在会话开好以前就交过来的先放着。它一动用工具就整段停掉，下一句另开。
extension AgyAcp {
    /// 说的话、找到的材料都放在附带的文本里：里面写着斜杠命令，它不会当真
    static let saying = "附带的是 himind 交给你的话，照规矩回答。"

    final class Wire: LocalTalkWire, @unchecked Sendable {
        let arguments = AgyAcp.arguments
        let environment: [String: String] = [:]
        let feed = ProgramRun.Feed()

        private enum Step { case greeting, opening, choosing, ready, answering }

        private let name: String, signIn: String, rules: String, model: String?, work: URL, maxText: Int
        private let lock = NSLock()
        private var step = Step.greeting
        /// 最近发出的那一句的编号，它回话时照编号认
        private var number = 0
        private var session = ""
        private var question: (text: String, heard: AIClient.Heard)?
        private var text = ""

        init(_ spec: LocalToolSpec, rules: String, model: String?, work: URL, maxText: Int) {
            (name, signIn, self.rules, self.model, self.work, self.maxText) = (spec.name, spec.signIn, rules, model, work, maxText)
            send("initialize", AgyAcp.hello)
        }

        func ask(_ text: String, heard: @escaping AIClient.Heard) {
            lock.withLock {
                question = (text, heard)
                if step == .ready { put() }
            }
        }

        func hear(_ line: String) -> LocalTalkHeard {
            guard let message = try? JSONSerialization.jsonObject(with: Data(line.utf8)) as? [String: Any] else { return .nothing }
            return lock.withLock {
                let params = message["params"] as? [String: Any]
                guard let method = message["method"] as? String else { return response(message) }
                if let id = message["id"] {
                    AgyAcp.line(AgyAcp.refusal(id, method, params)).map(feed.send)
                    return .nothing
                }
                return method == "session/update" ? update(params?["update"] as? [String: Any]) : .nothing
            }
        }

        func gone(_ output: ProgramRun.Output) -> AIClient.Failure {
            AgyAcp.recognized(output.err, code: nil, name, signIn) ?? LocalExchangeWords.exited(name, output)
        }

        private func update(_ update: [String: Any]?) -> LocalTalkHeard {
            switch update?["sessionUpdate"] as? String {
            case "agent_message_chunk" where step == .answering:
                let content = update?["content"] as? [String: Any]
                guard content?["type"] as? String == "text", let piece = content?["text"] as? String else { return .nothing }
                text += piece
                question?.heard(piece)
                return text.count > maxText ? failed(LocalExchangeWords.tooLong(name)) : .progress
            case "tool_call": return failed(AgyAcp.reached(name))
            default: return .nothing
            }
        }

        private func response(_ message: [String: Any]) -> LocalTalkHeard {
            let id = (message["id"] as? NSNumber)?.intValue
            if let error = message["error"] as? [String: Any] {
                guard id == nil || id == number else { return .nothing }
                return failed(AgyAcp.failure(error, choosing: step == .choosing, name, signIn))
            }
            guard id == number else { return .nothing }
            let result = message["result"] as? [String: Any] ?? [:]
            switch step {
            case .greeting:
                guard AgyAcp.fits(result) else { return failed(AgyAcp.unfit(name)) }
                step = .opening
                send("session/new", AgyAcp.opening(rules, work))
            case .opening:
                guard let opened = result["sessionId"] as? String else { return failed(AgyAcp.noSession(name)) }
                session = opened
                guard let model else { return begin() }
                step = .choosing
                send("session/set_model", ["sessionId": session, "modelId": model])
            case .choosing: return begin()
            case .ready: break
            case .answering:
                if let failure = AgyAcp.stopped(result["stopReason"] as? String, name) { return failed(failure) }
                (step, question) = (.ready, nil)
                return .answered(LocalExchangeWords.reply(text, name), open: true)
            }
            return .nothing
        }

        /// 会话开好了：有等着的就问
        private func begin() -> LocalTalkHeard {
            step = .ready
            if question != nil { put() }
            return .nothing
        }

        private func put() {
            guard let question else { return }
            (step, text) = (.answering, "")
            send("session/prompt", ["sessionId": session, "prompt": AgyAcp.prompt(AgyAcp.saying, question.text, work)])
        }

        private func failed(_ failure: AIClient.Failure) -> LocalTalkHeard { .answered(.failure(failure), open: false) }

        private func send(_ method: String, _ params: [String: Any]) {
            number += 1
            AgyAcp.line(["jsonrpc": "2.0", "id": number, "method": method, "params": params]).map(feed.send)
        }
    }
}
