import Foundation
import Shared

// 用 ACP 问 Antigravity 一句（本机 AI 工具第 06 张，规格 .scratch/本机AI工具/spec.md「Antigravity」「ACP 的」；
// 2026-12-03 在沙箱里用 agy 1.5.23 实测过每一步，见第 06 张「开工前实测」「做到哪了」）。
// himind 当客户端，起 `agy acp`（LocalAsk 外面套沙箱），一问一答：
//   1. 握手：不说能读写文件、能开终端。它得说接得了 himind 的系统提示（_meta.antigravity.systemPrompt.append）、
//      收得了附带的文本（promptCapabilities.embeddedContext），不然 himind 的要求放不进去、推文挡不住斜杠命令：
//      不发问的话，报错（规格「交出问的话之前确认真的生效了，没生效就不发」）；
//   2. 新会话：工作目录是这一回的空文件夹，不给外接工具，himind 的要求接在它自己的系统提示后面。
//      用它默认的模式：计划模式要先写计划文件、等人确认，不回译文（实测）。
//      用户给它选了模型的（第 07 张），先换过去（session/set_model，编号和 agy models 列的一样）；换不过去就不问了——不能让它悄悄用默认的答：
//      它说不认得这个编号（「Unknown model ID」，实测；只认原话，-32602 是通用的「参数不对」）报「没有所选模型」，
//      它不认这一步（-32601，这一步在 ACP 里还标着「不稳定」，以后的版本可能改）报「不能选模型」，别的照它的原话说；
//   3. 问：问的话只在这一句里（经标准输入）。要处理的内容不放进问的那段字，作为附带的文本（ACP 的 resource，编辑器附文件用的那种）
//      跟在一行固定的话（lead）后面：它会把问的那段字里的 /goal、/plan、/schedule 当成自己的斜杠命令跑，不在开头也认
//      （实测「要处理的内容：」下一行写 /goal，它进了 goal 模式），agy acp 又没有关斜杠命令的开关，推文里写什么不由 himind 定；
//      放进附带的文本以后，同一句 /goal 只被当成要翻的字（实测）。收它回的字，到这一轮的回话（stopReason）为止，收完就停掉它。
// 只认这边正在等的那一步的回话：重复的、对不上的不理；回错不带编号（它读不懂发过去的那一行）也算这一步错了，不干等。
// 它来要权限一律拒绝：选它给的「拒绝」那一项（实测给的是 allow_once、reject_once 两项），没有拒绝项才回「取消」；别的反向请求回「不支持」。
// 它一动用工具（tool_call）就停掉这一回：翻译、整理用不着工具。实测它跑命令前先报 tool_call、再停下来要权限，停在这里命令就没跑；
// 写文件它不来要权限，是沙箱挡住的。要翻的字里有人叫它干别的，也就到此为止。
// 只认出了字才算有进展（和 Claude Code 一样，规格「起步多久没出字、出字以后多久没新字」）：一直在想、不出字的照样到点停。
// 每回问的都是一件具体的活（条款不许把它当成通用的模型接口给别的程序用）。
enum AgyAcp {
    /// 日志写到 /dev/null、不发使用数据、不带它默认的那些定制（第 01 张定的那一组）；绝不加 --dangerously-skip-permissions
    static let arguments = ["acp", "--log-file", "/dev/null", "--disable-telemetry", "--include-default-customizations=false"]

    /// 问的那段字只有这一行，要处理的内容作为附带的文本跟在后面
    static let lead = "照要求处理附带的这段内容。"

    final class Exchange: LocalExchange, @unchecked Sendable {
        let arguments = AgyAcp.arguments
        let environment: [String: String] = [:]
        let feed = ProgramRun.Feed()
        private let lock = NSLock()
        private let name: String
        private let signIn: String
        private let system: String
        private let question: String
        private let model: String?
        private let work: URL
        private let maxText: Int
        /// 它写一截叫一回
        private let heard: AIClient.Heard
        private var waiting = Step.initialize
        private var session = ""
        private var text = ""
        private var characters = 0
        private var outcome: Outcome?

        private enum Outcome {
            case answered
            case failed(AIClient.Failure)

            static func failed(_ message: String, _ reach: AIClient.Failure.Reach = .everything) -> Outcome { .failed(.init(message: message, reach: reach)) }
        }

        /// 这边发出的几句各用一个编号，它回话时照编号认（换模型是后加的，排在最后，发的时候在问之前）
        private enum Step: Int {
            case initialize = 1
            case newSession
            case prompt
            case setModel
        }

        init(_ spec: LocalToolSpec, system: String, question: String, model: String?, work: URL, maxText: Int,
             heard: @escaping AIClient.Heard = { _ in }) {
            (name, signIn, self.system, self.question, self.work, self.maxText) = (spec.name, spec.signIn, system, question, work, maxText)
            self.model = model
            self.heard = heard
            let noFiles = ["readTextFile": false, "writeTextFile": false]
            send(.initialize, "initialize", ["protocolVersion": 1, "clientCapabilities": ["fs": noFiles, "terminal": false]])
        }

        var started: Bool { lock.withLock { characters > 0 } }

        func hear(_ line: String) -> ProgramRun.LineVerdict {
            guard let message = try? JSONSerialization.jsonObject(with: Data(line.utf8)) as? [String: Any] else { return .nothing }
            return lock.withLock {
                guard outcome == nil else { return .enough }
                guard let method = message["method"] as? String else { return response(message) }
                if let id = message["id"] {
                    answer(id, method, message["params"] as? [String: Any])
                    return .nothing
                }
                return method == "session/update" ? update((message["params"] as? [String: Any])?["update"] as? [String: Any]) : .nothing
            }
        }

        func finish(_ output: ProgramRun.Output) -> Result<String, AIClient.Failure> {
            lock.withLock {
                switch outcome {
                case .answered:
                    return LocalExchangeWords.reply(text, name)
                case .failed(let failure):
                    return .failure(failure)
                case nil:
                    // 一行长得不换行，ProgramRun 停掉的
                    if output.stopped == .enough { return .failure(LocalExchangeWords.tooLong(name)) }
                    return .failure(recognized(output.err, code: nil) ?? LocalExchangeWords.exited(name, output))
                }
            }
        }

        /// 它来的请求：要权限一律拒绝，别的（读写文件、开终端……握手时说了不能）回「不支持」
        private func answer(_ id: Any, _ method: String, _ params: [String: Any]?) {
            guard method == "session/request_permission" else {
                return write(["jsonrpc": "2.0", "id": id, "error": ["code": -32601, "message": "Method not found"]])
            }
            let outcome: [String: Any] = Self.rejection(params).map { ["outcome": "selected", "optionId": $0] } ?? ["outcome": "cancelled"]
            write(["jsonrpc": "2.0", "id": id, "result": ["outcome": outcome]])
        }

        /// 它给的「拒绝」那一项：只这一回拒绝的优先，没有的话一律拒绝的
        private static func rejection(_ params: [String: Any]?) -> String? {
            let options = params?["options"] as? [[String: Any]] ?? []
            for kind in ["reject_once", "reject_always"] {
                if let id = options.first(where: { $0["kind"] as? String == kind })?["optionId"] as? String { return id }
            }
            return nil
        }

        /// 它推过来的进展：回的字收下，动用工具就停；想的过程不算出字
        private func update(_ update: [String: Any]?) -> ProgramRun.LineVerdict {
            switch update?["sessionUpdate"] as? String {
            case "agent_message_chunk":
                let content = update?["content"] as? [String: Any]
                guard content?["type"] as? String == "text", let piece = content?["text"] as? String else { return .nothing }
                text += piece
                characters += piece.count
                heard(piece)
                return characters > maxText ? end(.failed(LocalExchangeWords.tooLong(name))) : .progress
            case "tool_call":
                return end(.failed("\(name) 想动用工具，himind 不允许，已停止", .unsure))
            default:
                return .nothing
            }
        }

        /// 它对这边正在等的那一句的回话：握手回了开会话，开好了问，问完了收
        private func response(_ message: [String: Any]) -> ProgramRun.LineVerdict {
            let id = (message["id"] as? NSNumber)?.intValue
            if let error = message["error"] as? [String: Any] {
                guard id == nil || id == waiting.rawValue else { return .nothing }
                let said = error["message"] as? String ?? ""
                let code = (error["code"] as? NSNumber)?.intValue
                if waiting == .setModel, said.localizedCaseInsensitiveContains("unknown model") { return end(.failed(LocalExchangeWords.noModel(name))) }
                if waiting == .setModel, code == -32601 { return end(.failed("这个版本的 \(name) 不能选模型，请在设置的功能分配里改用默认模型")) }
                let words = "\(name) 报错：\(LocalExchangeWords.firstSentence(said) ?? "没有说原因")"
                return end(.failed(recognized(said, code: code) ?? .init(message: words, reach: .unsure)))
            }
            guard id == waiting.rawValue else { return .nothing }
            let result = message["result"] as? [String: Any] ?? [:]
            switch waiting {
            case .initialize:
                guard Self.fits(result) else { return end(.failed("这个版本的 \(name) 接不上 himind 的要求，没有发送")) }
                let meta = ["antigravity": ["systemPrompt": ["append": system]]]
                send(.newSession, "session/new", ["cwd": work.path, "mcpServers": [Any](), "_meta": meta])
                return .nothing
            case .newSession:
                guard let opened = result["sessionId"] as? String else { return end(.failed("\(name) 没有开出会话")) }
                session = opened
                if let model {
                    send(.setModel, "session/set_model", ["sessionId": session, "modelId": model])
                } else {
                    ask()
                }
                return .nothing
            case .setModel:
                ask()
                return .nothing
            case .prompt:
                return end(Self.stopped(result["stopReason"] as? String, name))
            }
        }

        /// 问：一行固定的话，要处理的内容是附带的文本
        private func ask() {
            let uri = work.appending(path: "himind-content.txt").absoluteString
            let content: [String: Any] = ["uri": uri, "mimeType": "text/plain", "text": question]
            let prompt: [[String: Any]] = [["type": "text", "text": AgyAcp.lead], ["type": "resource", "resource": content]]
            send(.prompt, "session/prompt", ["sessionId": session, "prompt": prompt])
        }

        /// 握手时说了接得了系统提示、收得了附带的文本
        private static func fits(_ result: [String: Any]) -> Bool {
            let capabilities = result["agentCapabilities"] as? [String: Any]
            let embedded = (capabilities?["promptCapabilities"] as? [String: Any])?["embeddedContext"] as? Bool == true
            let meta = capabilities?["_meta"] as? [String: Any]
            let prompt = (meta?["antigravity"] as? [String: Any])?["systemPrompt"] as? [String: Any]
            return embedded && prompt?["append"] as? Bool == true
        }

        /// 这一轮为什么停：end_turn 是答完了，别的照 ACP 的几种说
        private static func stopped(_ reason: String?, _ name: String) -> Outcome {
            switch reason {
            case "end_turn": .answered
            case "max_tokens": .failed(LocalExchangeWords.tooLong(name))
            case "refusal": .failed("\(name) 拒绝回答这一段", .thisOne)
            case "cancelled": .failed("已取消")
            case "max_turn_requests": .failed("\(name) 这一回走的步数到了上限，已停止", .unsure)
            default: .failed("\(name) 没答完就停了（\(reason ?? "没说原因")）", .unsure)
            }
        }

        /// 认得出的几种错，说法照 Claude Code 的（ClaudePrint.failure）。
        /// 没登录照 ACP 规定的 -32000（要先登录）和它的原话「Authentication required」；
        /// 用量到上限、内容太长、连不上网的原话没录到，照 Google 接口常见的写法认。认不出的回 nil
        private func recognized(_ said: String, code: Int?) -> AIClient.Failure? {
            let lower = said.lowercased()
            if code == -32000 || ["authentication required", "please sign in", "not logged in"].contains(where: lower.contains) {
                return .init(message: "\(name) 未登录或登录已过期，请在终端中运行 \(signIn) 登录")
            }
            if ["resource_exhausted", "quota", "rate limit"].contains(where: lower.contains) { return LocalExchangeWords.usedUp("\(name) 的用量已达上限") }
            if ["exceeds the maximum number of tokens", "input is too long", "prompt is too long"].contains(where: lower.contains) {
                return .init(message: "内容过长，超出了 \(name) 单次能处理的长度", reach: .shorter)
            }
            if ["dial tcp", "no such host", "network is unreachable", "connection refused"].contains(where: lower.contains) {
                return LocalExchangeWords.offline(name)
            }
            return nil
        }

        /// 收完了（答完或者出错）：不再给它写，停掉它
        private func end(_ result: Outcome) -> ProgramRun.LineVerdict {
            outcome = result
            feed.close()
            return .enough
        }

        private func send(_ step: Step, _ method: String, _ params: [String: Any]) {
            waiting = step
            write(["jsonrpc": "2.0", "id": step.rawValue, "method": method, "params": params])
        }

        /// 一行一个 JSON
        private func write(_ message: [String: Any]) {
            guard let data = try? JSONSerialization.data(withJSONObject: message, options: [.withoutEscapingSlashes]) else { return }
            feed.send(data + Data("\n".utf8))
        }
    }
}
