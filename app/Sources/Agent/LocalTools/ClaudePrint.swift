import Foundation
import Shared

// 用 Claude Code 的无界面模式问一句（本机 AI 工具第 04 张，规格 .scratch/本机AI工具/spec.md「Claude Code」）：开关和环境变量是第 01 张实测
// 能关干净的那一组（用户的 CLAUDE.md、技能、插件、钩子、外接工具、claude.ai 账号里接的连接器都不带进来，不存会话），只多一处：
// himind 的系统提示写进这一回的文件夹、用 --append-system-prompt-file 给（视频文字的要求里有推文原文，不能放进别的程序看得到的参数）。
// 输出是一行一个 JSON（stream-json）：出字算有进展；最后一行 result 是回的话；出错时那一行带 error（机器认的种类，比英文原话可靠）。
// 2026-12-03 用 2.1.336 故意填错模型名（不花额度）录过真的几行，检查里照它编。
// 知识库查证那一问要上网（知识库第 05 张）：只多开它自带的搜索、看网页两样，别的工具照旧全关；它搜了什么、开了哪些网址从它用工具的那几行里记下来。
// 2026-12-23 用 2.1.357 同样故意填错模型名试过：和上面那组开关一起用，它报的工具正好是这两样。
enum ClaudePrint {
    /// 上网要的两样
    static let webTools = "WebSearch,WebFetch"

    /// model 是用户选的模型（第 07 张），没选不带 --model，用它自己的默认；web 是这一问可以上网；
    /// effort 是选的思考深度（第 12 张），没选用低：翻译、归类这些不用多想，又快又省额度。模型不支持的档 Claude Code 自己降到够得着的
    static func arguments(systemFile: URL?, model: String? = nil, effort: AIModelAPI.Effort? = nil, web: Bool = false) -> [String] {
        let tools = web ? webTools : ""
        return ["--setting-sources", "", "--print", "--output-format", "stream-json", "--verbose", "--include-partial-messages", "--include-hook-events",
                "--no-session-persistence", "--effort", (effort ?? .low).rawValue]
            + (systemFile.map { ["--append-system-prompt-file", $0.path] } ?? [])
            + ["--safe-mode", "--exclude-dynamic-system-prompt-sections", "--disable-slash-commands", "--allowedTools", tools, "--tools", tools,
               "--strict-mcp-config", "--mcp-config", "{\"mcpServers\":{}}"]
            + (model.map { ["--model", $0] } ?? [])
    }

    /// 白名单之外再关掉 CLAUDE.md、自动记忆、输入历史（第 01 张）
    static let environment = ["CLAUDE_CODE_DISABLE_CLAUDE_MDS": "1", "CLAUDE_CODE_DISABLE_AUTO_MEMORY": "1", "CLAUDE_CODE_SKIP_PROMPT_HISTORY": "1"]

    /// 问 Claude Code 一问一答（LocalAsk 照它跑）：系统提示写进这一回的文件夹（只有自己读得到），问的话一开始就从标准输入给齐
    final class Exchange: LocalExchange {
        let arguments: [String]
        let environment = ClaudePrint.environment
        let feed: ProgramRun.Feed
        private let stream: Stream
        private let web: Bool

        /// 有图的一问照开着说的那样一行 JSON 给（ClaudeTalk）：平常那样只收得下字
        init(system: String, question: String, pictures: [AIClient.Picture] = [], model: String?, effort: AIModelAPI.Effort? = nil, web: Bool = false,
             folder: URL, maxText: Int,
             heard: @escaping AIClient.Heard = { _ in }) throws {
            let systemFile = folder.appending(path: "himind-system.txt")
            try Data(system.utf8).write(to: systemFile)
            try FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: systemFile.path)
            arguments = ClaudePrint.arguments(systemFile: systemFile, model: model, effort: effort, web: web) + (pictures.isEmpty ? [] : ClaudePrint.talking)
            self.web = web
            feed = ProgramRun.Feed(pictures.isEmpty ? Data(question.utf8) : try ClaudePrint.line(question, pictures))
            stream = Stream(maxText: maxText, said: heard)
        }

        func hear(_ line: String) -> ProgramRun.LineVerdict { stream.hear(line) }

        var started: Bool { stream.result.characters > 0 || stream.result.looked != .init() }

        var looked: AIClient.Reply.Looked? { web ? stream.result.looked : nil }
        var plan: AIClient.Reply.Plan? { stream.result.plan }

        func finish(_ output: ProgramRun.Output) -> Result<String, AIClient.Failure> {
            let reply = stream.result
            // 出的字超过上限照自己听到的判，不只看停没停着它：它一口气交完就退出时，这边说够了已经停不着它（ProgramRun 只停还在跑的），
            // 后面结果那一行照样读到，只看停没停会把超过上限的回答当正常回答收下（待定第 110 张：机器挤时读得比它退得慢才碰上）
            if output.stopped == .enough || reply.tooLong { return .failure(LocalExchangeWords.tooLong("Claude Code")) }
            if output.status == 0, !reply.failed, let text = reply.text { return LocalExchangeWords.reply(text, "Claude Code") }
            return .failure(ClaudePrint.failure(reply, output) ?? LocalExchangeWords.exited("Claude Code", output))
        }
    }

    /// 它回的：回的话、出错的种类和原话、额度什么时候恢复、出了多少字
    struct Reply: Sendable, Equatable {
        var text: String?
        var failed = false
        /// assistant 那一行的 error：authentication_failed、rate_limit、overloaded、server_error、billing_error、max_output_tokens、model_not_found、invalid_request……
        var error: String?
        /// 出错时它说的原话
        var said: String?
        var resetsAt: Date?
        var characters = 0
        var tooLong = false
        /// 用它自带的工具搜过、打开过的
        var looked = AIClient.Reply.Looked()
        /// 用掉多少订阅里的额度：它随口报的，没报就没有
        var plan: AIClient.Reply.Plan?
        /// 这一句答完了（result 那一行来了）
        var ended = false
    }

    /// 边出边听；出的字超过 maxText 个就说够了
    final class Stream: @unchecked Sendable {
        private let lock = NSLock()
        private let maxText: Int
        /// 它写一截叫一回
        private let said: AIClient.Heard
        private var heard = Reply()

        init(maxText: Int, said: @escaping AIClient.Heard = { _ in }) {
            self.maxText = maxText
            self.said = said
        }

        var result: Reply { lock.withLock { heard } }

        func hear(_ line: String) -> ProgramRun.LineVerdict {
            guard let object = try? JSONSerialization.jsonObject(with: Data(line.utf8)) as? [String: Any] else { return .nothing }
            return lock.withLock { take(object) }
        }

        private func take(_ object: [String: Any]) -> ProgramRun.LineVerdict {
            switch object["type"] as? String {
            case "stream_event":
                let event = object["event"] as? [String: Any], delta = event?["delta"] as? [String: Any]
                guard event?["type"] as? String == "content_block_delta", delta?["type"] as? String == "text_delta",
                      let text = delta?["text"] as? String else { return .nothing }
                heard.characters += text.count
                guard heard.characters <= maxText else {
                    heard.tooLong = true
                    return .enough
                }
                said(text)
                return .progress
            case "assistant":
                guard let error = object["error"] as? String else { return look(object["message"]) ? .progress : .nothing }
                heard.error = error
                heard.said = Self.text(of: object["message"]) ?? heard.said
                return .nothing
            case "rate_limit_event":
                let info = object["rate_limit_info"] as? [String: Any]
                if info?["status"] as? String == "rejected", let seconds = info?["resetsAt"] as? Double {
                    heard.resetsAt = Date(timeIntervalSince1970: seconds)
                }
                let week = (info?["unifiedWindows"] as? [String: Any])?["seven_day"] as? [String: Any]
                if let used = week?["utilization"] as? Double, (0...1).contains(used), let seconds = week?["resetsAt"] as? Double {
                    heard.plan = .init(worth: heard.plan?.worth, week: .init(used: used, resets: Date(timeIntervalSince1970: seconds)))
                }
                return .nothing
            case "result":
                let text = object["result"] as? String
                heard.ended = true
                // 不像个价钱的当没报（太大的数换成整数时后台会退出）
                if let dollars = object["total_cost_usd"] as? Double, (0...1000).contains(dollars) {
                    heard.plan = .init(worth: Int64((dollars * 1_000_000).rounded()), week: heard.plan?.week)
                }
                if object["is_error"] as? Bool == true {
                    heard.failed = true
                    heard.said = heard.said ?? text
                } else {
                    heard.text = text
                }
                return .nothing
            case "user":
                // 搜到的、网页打开了交回给它的：它在往前走，「多久没新字」重新算
                return .progress
            default:
                return .nothing
            }
        }

        /// 它要用工具：搜的什么、打开的哪一页记下来
        private func look(_ message: Any?) -> Bool {
            let used = ((message as? [String: Any])?["content"] as? [[String: Any]] ?? []).filter { $0["type"] as? String == "tool_use" }
            for one in used {
                let input = one["input"] as? [String: Any]
                switch one["name"] as? String {
                case "WebSearch": (input?["query"] as? String).map { heard.looked.searched.append($0) }
                case "WebFetch": (input?["url"] as? String).map { heard.looked.opened.append($0) }
                default: break
                }
            }
            return !used.isEmpty
        }

        private static func text(of message: Any?) -> String? {
            let content = (message as? [String: Any])?["content"] as? [[String: Any]]
            let texts = (content ?? []).compactMap { $0["type"] as? String == "text" ? $0["text"] as? String : nil }
            return texts.isEmpty ? nil : texts.joined(separator: "\n")
        }
    }

    /// 出错说成人话；nil 是没认出来（由 LocalAsk 说通用的）
    static func failure(_ heard: Reply, _ output: ProgramRun.Output) -> AIClient.Failure? {
        let said = heard.said ?? ""
        let lower = said.lowercased()
        if heard.tooLong || heard.error == "max_output_tokens" || lower.contains("exceeded the") && lower.contains("output token") {
            return LocalExchangeWords.tooLong("Claude Code")
        }
        if heard.error == "authentication_failed" || ["not logged in", "/login", "invalid api key", "oauth token has expired"].contains(where: lower.contains) {
            return .init(message: "Claude Code 未登录或登录已过期，请在终端中运行 claude auth login")
        }
        // 用订阅的到了用量上限；用密钥（按用量付费）的是账户里的额度用完了
        if heard.error == "billing_error" || lower.contains("credit balance") { return .init(message: "Claude 账户的额度已用完") }
        if heard.error == "rate_limit" || heard.resetsAt != nil || ["usage limit", "hit your limit", "limit reached"].contains(where: lower.contains) {
            let back = resets(heard, said)
            return LocalExchangeWords.usedUp("Claude 订阅的用量已达上限" + (back.map { "，将于\(clock($0))恢复" } ?? ""), back: back)
        }
        if heard.error == "model_not_found" { return .init(message: LocalExchangeWords.noModel("Claude Code")) }
        if lower.contains("prompt is too long") || lower.contains("input is too long") {
            return .init(message: "内容过长，超出了 Claude 单次能处理的长度", reach: .shorter)
        }
        if ["connection error", "network", "enotfound", "econnrefused", "econnreset", "fetch failed", "socket hang up"].contains(where: lower.contains) {
            return LocalExchangeWords.offline("Claude")
        }
        // 太忙、服务出错：Claude Code 自己渐进着再问过 10 回了
        let busy = ["overloaded", "internal server error", "no response from api"].contains(where: lower.contains)
        if busy || heard.error == "overloaded" || heard.error == "server_error" {
            return LocalExchangeWords.trouble("Claude Code")
        }
        let error = output.err.lowercased()
        if error.contains("unknown option") || error.contains("unknown argument") { return .init(message: "Claude Code 版本过旧，请在终端中运行 claude update") }
        guard let sentence = LocalExchangeWords.firstSentence(said) else { return nil }
        return .init(message: "Claude Code 报错：\(sentence)", reach: .unsure)
    }

    /// 额度什么时候恢复：rate_limit_event 里给的；没有的话老版本原话末尾的「|秒数」
    private static func resets(_ heard: Reply, _ said: String) -> Date? {
        heard.resetsAt ?? said.split(separator: "|").last.flatMap { Double($0.trimmingCharacters(in: .whitespaces)) }
            .flatMap { $0 > 1_000_000_000 ? Date(timeIntervalSince1970: $0) : nil }
    }

    private static func clock(_ date: Date) -> String {
        let format = DateFormatter()
        format.locale = Locale(identifier: "zh_CN")
        format.dateFormat = " M 月 d 日 HH:mm "
        return format.string(from: date)
    }
}
