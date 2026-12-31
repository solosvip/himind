import Foundation

// 问模型一时不通，自己再问（待定第 300 张；用户 2026-12-31 定：渐进着来，别快到触发「太频繁」，也别拖得太长）。全软件分两层：
// 1. 当场（这一份）：接口模型、决策模型、ChatGPT 账号、网上的语音识别问一句都经它。断了一下、服务出错的隔 1、3、8 秒再问；说太频繁的照它说的秒数等，
//    没说的隔 5、15、30 秒。当场一共最多等一分多钟，还不行就回去。
//    同一家接口、同一把密钥、同一个模型说了太频繁，别的功能要问它的一起等；这以后排着队的活一次少问几件，连着问通几回再慢慢放开。
// 2. 排着队的活：当场没等到的，30 秒、1 分、2 分、5 分、10 分地等着再来（Failure.rests）；密钥、余额这种要用户改的停住写清原因，照样隔一会儿自己试一件（Comeback）。
// 几秒几秒再问没用的，不当场再问：密钥不对、余额不足、一天的额度用完、内容不让过、接口说了别再问的（x-should-retry: false）、
// 等满了没回话的、字已经出来一半的、问了一分多钟才断的（多半已经算过钱）、画图已经下了单的（再下要再付一次）。
// 本机 AI 工具不经它：Claude Code 自己会渐进着再问 10 回（code.claude.com/docs/en/errors 的 Automatic retries），再套一层就是重复敲门。
// 隔多久照各家官方的写法定的（2026-12-31 查）：OpenAI、Anthropic 的开发包 0.5～8 秒再问两回，谷歌的 1～60 秒再问四回；没成的那几回也算进每分钟的次数。
struct AskPace: Sendable {
    /// 断了一下、服务出错的，隔多久再问
    var blip: [TimeInterval] = [1, 3, 8]
    /// 说太频繁、又没说等几秒的
    var busy: [TimeInterval] = [5, 15, 30]
    /// 当场一共最多等多久：每分钟多少次的限制，一分多钟等得过去
    var most: TimeInterval = 75
    /// 问了这么久才断的，不当场再问
    var quick: TimeInterval = 60

    /// 设置里点「测试」：他等着看结果，只再试一下
    static let test = AskPace(blip: [1], busy: [])
    /// 一回都不再问（检查用）
    static let once = AskPace(blip: [], busy: [])

    /// 第几回（从 0 起）没成，过多少秒再问；nil 是不当场再问了。left 是还能等多久，took 是这一问花了多久。
    /// 每回多等一点点，长短随机：几件一起被挡的不会又挤在同一下
    func wait(_ failure: AIClient.Failure, turn: Int, left: TimeInterval, took: TimeInterval) -> TimeInterval? {
        guard let kind = failure.temporary, !failure.later, took < quick else { return nil }
        let steps = kind == .busy && failure.wait == nil ? busy : blip
        guard turn < steps.count else { return nil }
        let own = max(steps[turn], failure.wait ?? 0), wait = own + .random(in: 0...min(own / 4, 3))
        return wait <= left ? wait : nil
    }
}

struct AskAgain: Sendable {
    let pace: AskPace
    private let doors = AskDoors()

    init(_ pace: AskPace = AskPace()) { self.pace = pace }

    /// 排着队、没人在等的活（StepLoop、CategoryFinder 这些开工时写上）：接口嫌快的时候让着点，一次少问几件；用户正等着的不用排
    @TaskLocal static var queued = false

    /// 问一回，一时不通的自己再问。door 认是哪一家接口、哪把密钥、哪个模型
    func callAsFunction<Got: Sendable>(_ door: Int, _ once: () async -> Result<Got, AIClient.Failure>) async -> Result<Got, AIClient.Failure> {
        var turn = 0, left = pace.most
        while true {
            do { try await doors.enter(door) } catch { return .failure(.init(message: "已取消")) }
            let began = ContinuousClock.now
            let result = await once()
            let failure = result.failure, wait = failure.flatMap { pace.wait($0, turn: turn, left: left, took: AIClient.seconds(since: began)) }
            await doors.leave(door, failure, rests: wait)
            guard let failure, let wait, !Task.isCancelled else { return result }
            AgentLog.write("问模型：\(failure.plain)，\(Int(wait.rounded(.up))) 秒后再问（第 \(turn + 1) 回）")
            do { try await Task.sleep(for: .seconds(wait)) } catch { return result }
            (turn, left) = (turn + 1, left - wait)
        }
    }

    static func door(_ parts: String?...) -> Int { parts.hashValue }
}

extension Result where Failure == AIClient.Failure {
    var failure: AIClient.Failure? {
        guard case .failure(let failure) = self else { return nil }
        return failure
    }
}

/// 每一家接口的门：说了太频繁的，要问它的都等到时候；排着队的活一次能问几件，照它受得住几件来
private actor AskDoors {
    private struct Door {
        var asking = 0
        /// 排着队的活一次最多几件；没嫌过快的不限
        var most: Int?
        /// 嫌过快以后，连着问通几回了
        var calm = 0
        var rests: ContinuousClock.Instant?
    }

    private var doors: [Int: Door] = [:]

    func enter(_ id: Int) async throws {
        while true {
            if let rests = doors[id]?.rests, rests > .now {
                try await Task.sleep(until: rests + .milliseconds(.random(in: 0...800)), clock: .continuous)
            } else if AskAgain.queued, let door = doors[id], let most = door.most, door.asking >= most {
                try await Task.sleep(for: .milliseconds(300))
            } else { break }
        }
        try Task.checkCancellation()
        doors[id, default: Door()].asking += 1
    }

    func leave(_ id: Int, _ failure: AIClient.Failure?, rests wait: TimeInterval?) {
        var door = doors[id] ?? Door()
        door.asking = max(0, door.asking - 1)
        if failure?.temporary == .busy {
            (door.most, door.calm) = (max(1, door.asking), 0)
            if let wait { door.rests = max(door.rests ?? .now, .now + .seconds(wait)) }
        } else if failure == nil, let most = door.most {
            door.calm += 1
            if door.calm >= 5 { (door.most, door.calm) = (most < 8 ? most + 1 : nil, 0) }
        }
        doors[id] = door
    }
}
