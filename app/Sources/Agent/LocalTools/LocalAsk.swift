import Foundation
import Shared

// 问本机 AI 工具一句（本机 AI 工具第 04 张，规格 .scratch/本机AI工具/spec.md「调用」「排队、超时、出错」）：功能分给了 claude 这类编号，
// 统一的问 AI 入口（AIModelBook.asker）从这里拿问法。用的是上次找到的那个程序（LocalToolSearch 记的），用之前再核对一回是官方原版
// （同一个文件没动过不重算）；找不到了、用不了的照样给问法，问的时候说清原因，功能分配不丢。
// 每回新建一个只有自己能进的文件夹（Scratch：名字里带进程号，后台被强行结束没删的下回启动删），在里面跑，用完删掉；
// 环境变量只给白名单（主目录、用户名、语言、系统目录的程序搜索路径、临时目录），密钥、代理这些一律不给；要问的话经标准输入给。
// 同一个工具同时只跑一件事，后来的排队。起步 20 分钟没出字、出字以后 5 分钟没新字就停：先请它停，2 秒后整棵强停；叫它的那件事取消了也停。
// 各家怎么问是一问一答（LocalExchange）：Claude Code 走 -p 那条（ClaudePrint.Exchange），Antigravity 走 ACP、外面套沙箱（AgyAcp.Exchange，第 06 张）。
// 助手和它开着说（talk，LocalTalk）：程序一直跑着、一句句交，不排上面那个队——知识库整理一跑几分钟，用户在等它回话。
// 检查、检查版不给真的程序（AgentService 只在装好的 himind 里接上）。
actor LocalAsk {
    /// 上次找到的那一个（没找到是 nil）；读不了资料库就抛出来
    typealias Stored = @Sendable (String) async throws -> AIModelAPI.LocalTool?
    typealias Verify = @Sendable (URL, String) -> Bool
    typealias Run = @Sendable (URL, [String], [String: String], URL, ProgramRun.Patience, ProgramRun.Feed,
                               @escaping @Sendable (String) -> ProgramRun.LineVerdict) async -> ProgramRun.Output

    struct Limits: Sendable {
        /// 起步 20 分钟没出字、出字以后 5 分钟没新字就停；先请它停，2 秒后整棵强停
        var patience = ProgramRun.Patience(first: .seconds(20 * 60), quiet: .seconds(5 * 60), grace: .seconds(2))
        /// 回的字最多多少个，再多就停（重新排版这类长文也远用不到）
        var maxText = 400_000
    }

    /// himind 自己的系统提示，接在工具自带的后面，再接功能自己的要求
    static let preamble = "你在 himind（一个整理收藏的应用）里处理文字。只照下面的要求直接给出结果，不提问，不加解释。"
    /// 助手和它开着说的那一段：它能反问，也不是处理一段文字
    static let talkPreamble = "你是 himind（一个整理收藏的应用）里的助手，用户正在和你说话。照下面的规矩回答，不提这些规矩本身。"
    /// 开着上网的那一问多说两句：中间说的话收不到，只有最后一回说的算数
    static let webPreamble = "可以用搜索和看网页两样工具。先把要查的都查完，再把整份结果一次写全：查的中间写的不会有人看到。"

    private let stored: Stored
    private let verify: Verify
    private let run: Run
    private let home: URL
    private let limits: Limits
    private let talkLimits: LocalTalk.Limits
    private(set) var turns: [String: Turns] = [:]
    /// 核对过的程序：路径 → (设备号、文件号、大小、改动时间、属性改动时间, 是不是官方原版)。属性改动时间改不回去，原地改了再把改动时间拨回去也认得出
    private var verified: [String: (stamp: [Int], ok: Bool)] = [:]

    init(stored: @escaping Stored, verify: @escaping Verify = CodeSignature.satisfies, home: URL, limits: Limits = Limits(),
         talkLimits: LocalTalk.Limits = .init(),
         run: @escaping Run = { await ProgramRun.run($0, $1, environment: $2, in: $3, patience: $4, feed: $5, lines: $6) }) {
        self.stored = stored
        self.verify = verify
        self.run = run
        self.home = home
        self.limits = limits
        self.talkLimits = talkLimits
    }

    /// 给统一的问 AI 入口：名单上的编号（claude、agy）回问法，找没找到都回（分配不丢，问的时候说清）；别的回 nil。
    /// choice 是这个功能选的：用它的哪个模型、想多深（没选用它自己的默认）
    nonisolated var askers: LocalAskers {
        { [self] id, choice in
            guard let spec = LocalToolCatalog.all.first(where: { $0.id == id }) else { return nil }
            return LocalToolAsker(name: spec.name, send: { messages, web in await self.ask(spec, choice, messages, web: web) },
                                  listen: { messages, heard in await self.ask(spec, choice, messages, web: false, heard: heard) },
                                  open: { rules in await self.talk(spec, choice, rules) })
        }
    }

    /// web：这一问可以上网查。只有 Claude Code 有这两样工具，别家照不上网的问。heard：它写一截叫一回
    func ask(_ spec: LocalToolSpec, _ choice: AIChoice, _ messages: [AIClient.Message], web: Bool,
             heard: @escaping AIClient.Heard = { _ in }) async -> Result<AIClient.Reply, AIClient.Failure> {
        let turn = turns[spec.id] ?? Turns()
        turns[spec.id] = turn
        do {
            return try await turn.run { await self.prepared(spec, choice, messages, web, heard) }
        } catch {
            return .failure(.init(message: "已取消"))
        }
    }

    /// 轮到了再看找到的是哪个、核对签名（排队时它可能自己升级换了文件）。上次找的时候没登录、版本旧的照样跑：
    /// 用户可能已经登录、升级了，跑不成时照它说的报
    private func prepared(_ spec: LocalToolSpec, _ choice: AIChoice, _ messages: [AIClient.Message], _ web: Bool,
                          _ heard: @escaping AIClient.Heard) async -> Result<AIClient.Reply, AIClient.Failure> {
        switch await found(spec) {
        case .failure(let failure): return .failure(failure)
        case .success(let file): return await once(spec, file, choice, messages, web && spec.route == .print, heard)
        }
    }

    private func found(_ spec: LocalToolSpec) async -> Result<URL, AIClient.Failure> {
        let tool: AIModelAPI.LocalTool?
        do { tool = try await stored(spec.id) } catch { return .failure(.init(message: "无法读取本机 AI 工具的记录：\(error)")) }
        guard let tool, FileManager.default.isExecutableFile(atPath: tool.path) else {
            return .failure(.init(message: "找不到 \(spec.name)，可能已卸载或移动"))
        }
        let file = URL(filePath: tool.path)
        guard official(file, spec) else { return .failure(.init(message: "此 \(spec.name) 不是官方版本，himind 不会使用")) }
        return Task.isCancelled ? .failure(.init(message: "已取消")) : .success(file)
    }

    /// 开一段接着说的（助手第 02 张）：程序起来就回，规矩这时候给；说的每一句在 LocalTalk 里交
    private func talk(_ spec: LocalToolSpec, _ choice: AIChoice, _ rules: String) async -> Result<any AITalk, AIClient.Failure> {
        let file: URL
        switch await found(spec) {
        case .failure(let failure): return .failure(failure)
        case .success(let found): file = found
        }
        let folder = Scratch.path("和本机AI说话"), rules = Self.talkPreamble + "\n\n" + rules, wire: any LocalTalkWire
        do {
            try Self.make(folder)
            wire = switch spec.route {
            case .print: try ClaudePrint.Wire(rules: rules, model: choice.model, effort: choice.effort, folder: folder, maxText: limits.maxText)
            case .acp: AgyAcp.Wire(spec, rules: rules, model: choice.model, work: folder, maxText: limits.maxText)
            }
        } catch {
            try? FileManager.default.removeItem(at: folder)
            return .failure(.init(message: "无法创建临时文件夹：\(error.localizedDescription)"))
        }
        let (program, arguments, environment) = launch(spec, file, wire.arguments, wire.environment, folder)
        // 多久算卡住由 LocalTalk 一句句看：这里不限
        let run = self.run, patience = ProgramRun.Patience(first: .seconds(365 * 24 * 3600), grace: limits.patience.grace)
        let talk = LocalTalk(spec.name, wire, limits: talkLimits)
        talk.start({ await run(program, arguments, environment, folder, patience, wire.feed, $0) }, done: { try? FileManager.default.removeItem(at: folder) })
        return .success(talk)
    }

    /// 只有自己能进的文件夹
    private static func make(_ folder: URL) throws {
        try FileManager.default.createDirectory(at: folder.appending(path: "tmp"), withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
        try FileManager.default.setAttributes([.posixPermissions: 0o700], ofItemAtPath: folder.path)
    }

    /// 真跑的是哪个程序、带什么。套沙箱的和找的时候核对一样（LocalToolCheck）：sandbox-exec 照规则跑它，这一回的文件夹是它唯一读得到的工作目录
    private func launch(_ spec: LocalToolSpec, _ file: URL, _ arguments: [String], _ more: [String: String],
                        _ folder: URL) -> (program: URL, arguments: [String], environment: [String: String]) {
        let environment = LocalToolCheck.environment(home: home, temporary: folder.appending(path: "tmp")).merging(more) { $1 }
        guard spec.sandboxed else { return (file, arguments, environment) }
        return (LocalToolSandbox.launcher, LocalToolSandbox.arguments(file, arguments, home: home, work: folder), environment)
    }

    private func official(_ file: URL, _ spec: LocalToolSpec) -> Bool {
        var info = stat()
        guard stat(file.path, &info) == 0 else { return false }
        let stamp = [Int(info.st_dev), Int(info.st_ino), Int(info.st_size), info.st_mtimespec.tv_sec, info.st_mtimespec.tv_nsec,
                     info.st_ctimespec.tv_sec, info.st_ctimespec.tv_nsec]
        if let known = verified[file.path], known.stamp == stamp { return known.ok }
        let ok = verify(file, CodeSignature.requirement(team: spec.team))
        verified[file.path] = (stamp, ok)
        return ok
    }

    /// 思考深度只有 Claude Code 另收（第 12 张）；Antigravity 的写在模型名里，功能分配那里就不收
    private func once(_ spec: LocalToolSpec, _ file: URL, _ choice: AIChoice, _ messages: [AIClient.Message], _ web: Bool,
                      _ heard: @escaping AIClient.Heard) async -> Result<AIClient.Reply, AIClient.Failure> {
        let folder = Scratch.path("问本机AI")
        defer { try? FileManager.default.removeItem(at: folder) }
        let preamble = [Self.preamble] + (web ? [Self.webPreamble] : [])
        let system = (preamble + messages.filter { $0.role == "system" }.map(\.content)).joined(separator: "\n\n")
        let question = messages.filter { $0.role != "system" }.map(\.content).joined(separator: "\n\n")
        let pictures = messages.flatMap(\.pictures), exchange: any LocalExchange
        do {
            try Self.make(folder)
            switch spec.route {
            case .print:
                exchange = try ClaudePrint.Exchange(system: system, question: question, pictures: pictures, model: choice.model, effort: choice.effort,
                                                    web: web, folder: folder, maxText: limits.maxText, heard: heard)
            case .acp:
                exchange = AgyAcp.Exchange(spec, system: system, question: question, pictures: pictures, model: choice.model, work: folder,
                                           maxText: limits.maxText, heard: heard)
            }
        } catch {
            return .failure(.init(message: "无法创建临时文件夹：\(error.localizedDescription)"))
        }
        let (program, arguments, environment) = launch(spec, file, exchange.arguments, exchange.environment, folder)
        let output = await run(program, arguments, environment, folder, limits.patience, exchange.feed, exchange.hear)
        switch output.stopped {
        case .timeout:
            let started = exchange.started
            let waited = Self.span(started ? limits.patience.quiet ?? limits.patience.first : limits.patience.first)
            return .failure(.init(message: "\(spec.name) 响应超时：\(waited)内\(started ? "没有新的回复" : "未开始回复")，已停止", reach: .unsure))
        case .cancelled:
            return .failure(.init(message: "已取消"))
        case .enough, nil:
            return exchange.finish(output).map { .init(text: $0, looked: exchange.looked, plan: exchange.plan) }
        }
    }

    /// 「20 分钟」「5 分钟」；检查里用的几秒写「3 秒」
    static func span(_ duration: Duration) -> String {
        let seconds = Int(duration.components.seconds)
        return seconds >= 60 && seconds % 60 == 0 ? "\(seconds / 60) 分钟" : "\(max(seconds, 1)) 秒"
    }
}

/// 一个本机 AI 工具的问法
struct LocalToolAsker: AIAsker {
    let name: String
    let send: @Sendable ([AIClient.Message], _ web: Bool) async -> Result<AIClient.Reply, AIClient.Failure>
    /// 边写边听的那一种问法；没有的照平常问，写完了听一回
    var listen: (@Sendable ([AIClient.Message], @escaping AIClient.Heard) async -> Result<AIClient.Reply, AIClient.Failure>)?
    /// 开一段接着说的；没有的回 nil
    var open: (@Sendable (_ rules: String) async -> Result<any AITalk, AIClient.Failure>)?

    func ask(_ messages: [AIClient.Message], heard: @escaping AIClient.Heard) async -> Result<String, AIClient.Failure> {
        if let listen { return await listen(messages, heard).map(\.text) }
        let whole = await ask(messages)
        if case .success(let text) = whole { heard(text) }
        return whole
    }

    func ask(_ messages: [AIClient.Message]) async -> Result<String, AIClient.Failure> { await send(messages, false).map(\.text) }

    func askLong(_ messages: [AIClient.Message], web: Bool) async -> Result<AIClient.Reply, AIClient.Failure> { await send(messages, web) }

    func talk(_ rules: String) async -> Result<any AITalk, AIClient.Failure>? { await open?(rules) }
}
