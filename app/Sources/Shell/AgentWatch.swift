import Foundation
import Shared

// 一直问后台有没有新东西（WindowAPI.events），后台在不在也从这里知道，告诉网页：
//   连上了（第一次、后台重启后又连上）→ online(true)，网页全部重取
//   连不上 → online(false)，网页显示「后台没开」，隔一会儿再试，后台起来后自己恢复
//   连不上是因为要用户在系统设置的「登录项」里允许（登记开机启动时系统说要允许，待定 07）→ approval，网页说去哪里允许；允许了下一回就连上
//   后台说记不全了 → changed(nil)，网页全部重取；有新的 → changed([编号])，网页重取那几条；分类名单变了 → categories，网页再要一遍分类
//   知识库动了哪几页 → knowledge([号])，开着知识库那几页的照着重取
//   提示词变了哪几条、在来的走到别处了 → prompts([编号])，提示词那一页重取那几条
//   和助手说的话变了（说完、停下、换了一段）→ assistant，底下的框再要一遍
@MainActor
final class AgentWatch {
    enum Signal: Equatable {
        case online(Bool)
        /// 没连上，因为后台要用户在系统设置里允许
        case approval
        case changed([Int64]?)
        /// 分类名单变了
        case categories
        /// 知识库动到的几页
        case knowledge([String])
        /// 提示词变了的几条
        case prompts([Int64])
        /// 和助手说的话变了
        case assistant
    }

    private let client: AgentClient
    private let retry: Duration
    private let signal: @MainActor (Signal) -> Void
    private let met: @MainActor (Int32) -> Void
    private let prepare: (@MainActor () async throws -> Void)?
    private var task: Task<Void, Never>?

    /// retry：连不上时隔多久再试（检查里调短）；met：后台每回答话带的进程号，后台重开过就是新的那个（AgentPulse 发信号要用）
    init(client: AgentClient, retry: Duration = .seconds(1), prepare: (@MainActor () async throws -> Void)? = nil,
         met: @escaping @MainActor (Int32) -> Void = { _ in }, signal: @escaping @MainActor (Signal) -> Void) {
        self.client = client
        self.retry = retry
        self.signal = signal
        self.met = met
        self.prepare = prepare
    }

    func start() {
        guard task == nil else { return }
        task = Task { [weak self] in await self?.run() }
    }

    func stop() {
        task?.cancel()
        task = nil
    }

    private func run() async {
        var after = 0
        var instance: String?
        var online: Bool?
        /// 没连上时说过的是哪一种（没开、要允许）：换了一种再说一回
        var down: Signal?
        while !Task.isCancelled {
            do {
                if online != true { try await prepare?() }
                let events = try await client.events(after: after, instance: instance)
                if let pid = events.pid { met(pid) }
                if online != true {
                    online = true
                    down = nil
                    signal(.online(true))  // 网页本来就要全部重取，这一回的 changed 不用再说
                } else {
                    if events.changed == nil || events.changed?.isEmpty == false { signal(.changed(events.changed)) }
                    if events.categories == true { signal(.categories) }
                    if let pages = events.knowledge { signal(.knowledge(pages)) }
                    if let prompts = events.prompts { signal(.prompts(prompts)) }
                    if events.assistant == true { signal(.assistant) }
                }
                after = events.seq
                instance = events.instance
            } catch {
                if Task.isCancelled { return }
                let now: Signal = error is BackgroundService.ApprovalRequired ? .approval : .online(false)
                if down != now {
                    online = false
                    down = now
                    FileHandle.standardError.write(Data("himind 后台连接：\(error)\n".utf8))
                    signal(now)
                }
                // 再连上的多半是重启过的后台，从头问
                after = 0
                instance = nil
                try? await Task.sleep(for: retry)
            }
        }
    }
}
