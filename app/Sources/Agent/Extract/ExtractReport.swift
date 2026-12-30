import Foundation

/// 一件「拆」做到哪、做成了什么、花了多少：随队伍那一行存着（kb_jobs.report），后台半路重开照它接着做
struct ExtractReport: Codable, Equatable, Sendable {
    struct Made: Codable, Equatable, Sendable {
        var direction: String
        var entries: Int
        /// 拆出来的都长在树上的那个方向收下了几句：几份说明不了拆出了多少。0.4.850 以前拆的没记
        var says: Int?
    }

    struct Nothing: Codable, Equatable, Sendable {
        var direction: String
        var why: String
    }

    struct Missed: Codable, Equatable, Sendable {
        var direction: String
        var why: String
        /// AI 回了话、himind 读不懂：原话留着给用户看
        var heard: String?
    }

    struct Dropped: Codable, Equatable, Sendable {
        var direction: String
        var text: String
        var why: String
    }

    /// 这一件一共要拆哪几个方向，照先后
    var directions: [String] = []
    var made: [Made] = []
    var nothing: [Nothing] = []
    var missed: [Missed] = []
    var dropped: [Dropped] = []
    /// 几张图不在这台电脑上、几段视频没有文字
    var unseen = 0
    var unheard = 0
    /// 问了几回、送出去和收回来各多少字、接口报了多少钱（一美元的百万分之几；没报是 nil）
    var asks = 0
    var sent = 0
    var got = 0
    var cost: Int64?
    /// 排进来的那一刻知识树最后一回是第几回：以后归进去的才算这一件长进去的。727 以前排的没记，全算
    var since: Int64?

    mutating func add(_ spent: ExtractSpent) {
        asks += spent.asks
        sent += spent.sent
        got += spent.got
        if let money = spent.cost { cost = (cost ?? 0) + money }
    }

    /// 重来没拆成的方向以前：把它们上回记的那几样拿掉
    mutating func forget(_ directions: Set<String>) {
        made.removeAll { directions.contains($0.direction) }
        nothing.removeAll { directions.contains($0.direction) }
        missed.removeAll { directions.contains($0.direction) }
        dropped.removeAll { directions.contains($0.direction) }
    }
}

/// 问 AI 花了多少
struct ExtractSpent: Equatable, Sendable {
    var asks = 0
    var sent = 0
    var got = 0
    var cost: Int64?
    /// 用订阅里的额度问的：照接口价折合多少，这一周的额度用到哪了
    var worth: Int64?
    var week: AIClient.Reply.Plan.Week?

    mutating func count(sent message: String, _ reply: AIClient.Reply?) {
        asks += 1
        sent += message.count
        got += reply?.text.count ?? 0
        if let money = reply?.cost { cost = (cost ?? 0) + money }
        if let money = reply?.plan?.worth { worth = (worth ?? 0) + money }
        week = reply?.plan?.week ?? week
    }
}
