import Foundation
import Shared

// 设置「统计」（StatsAPI，统计页第 01 张）：只读。各时间段的条数走 item_slots 那张小表（ItemSlots），百万条也不用一条条数；
// 未读、标星、尚未归类、废纸篓照侧栏的数（tallies），作者照作者目录的数法（ItemAuthors），媒体照下载记录（MediaTallies，第 02 张），
// AI 处理见 Library+StatsAI.swift（第 03 张），知识库见 KnowledgeStore+Stats.swift；后台开了多久照 startedAt，最近 30 天自动重启几次照 RestartLog（第 05 张）。
// 今天、本周（周一起）、本月、今年、最近 30 天的分界照资料库的时区（Library.timeZone，检查里固定成上海）。
extension Library {
    func stats() throws -> StatsAPI.Stats {
        let edges = StatsEdges(now: now(), timeZone: timeZone)
        let tallies = try database.marks.tallies()
        func saved(_ source: String?) throws -> StatsAPI.Periods {
            let counts = try database.pages.counts(ItemPages.Scope(source: source), edges: edges.periods)
            return edges.periods(counts.counts, all: counts.total)
        }
        let sources = try tallies.sources.filter { $0.total > 0 }.map { StatsAPI.SourceCounts(source: $0.source, saved: try saved($0.source)) }
        let sum = { (part: KeyPath<MarkAPI.Tally, Int>) in tallies.sources.reduce(0) { $0 + $1[keyPath: part] } }
        let tidy = StatsAPI.Tidy(unread: sum(\.unread), starred: sum(\.starred), unsorted: sum(\.unsorted), trashed: sum(\.trashed),
                                 categories: try database.categories.all().count, authors: try database.authors.count())
        let days = try database.pages.counts(ItemPages.Scope(source: nil), edges: edges.days).counts
        let top = try database.authors.top(StatsAPI.topAuthors).map { StatsAPI.TopAuthor(source: $0.source, author: $0.author) }
        let media = try database.media.counts(monthStart: edges.monthStart)
        let all = try saved(nil)
        let service = StatsAPI.Service(startedAt: startedAt, restarts: RestartLog(root: root).count(since: edges.firstDay))
        return StatsAPI.Stats(saved: all, days: days, sources: sources, tidy: tidy, topAuthors: top, media: media, ai: try aiStats(kept: all.all),
                              knowledge: try knowledge.stats(since: LocalTime.day(edges.firstDay, timeZone)), service: service)
    }
}

/// 统计里各段的分界（毫秒，从早到晚）：今年、本月、本周、今天的起点和明天零点；最近 30 天每天的零点和明天零点。
/// 夏令时那天不是 24 小时，所以一天一天照日历往回数，不拿 24 小时乘。
struct StatsEdges {
    /// 今年、本月、本周、今天的起点排好序去掉一样的，最后是明天零点（本周可能从上个月起，起点不一定按这个顺序）
    let periods: [Int64]
    /// 最近 30 天：30 个零点和明天零点
    let days: [Int64]
    private let starts: (year: Int64, month: Int64, week: Int64, today: Int64)
    /// 本月 1 号零点（本月下载的视频从这一刻数起）
    var monthStart: Date { Date(timeIntervalSince1970: Double(starts.month) / 1000) }
    /// 最近 30 天的头一天零点（自动重启从这一刻数起）
    var firstDay: Date { Date(timeIntervalSince1970: Double(days[0]) / 1000) }

    init(now: Date, timeZone: TimeZone) {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = timeZone
        calendar.firstWeekday = 2
        let today = calendar.startOfDay(for: now)
        let tomorrow = calendar.date(byAdding: .day, value: 1, to: today)!
        let ms = { (date: Date) in Int64((date.timeIntervalSince1970 * 1000).rounded()) }
        let start = { (unit: Calendar.Component) in ms(calendar.dateInterval(of: unit, for: now)!.start) }
        starts = (start(.year), start(.month), start(.weekOfYear), ms(today))
        periods = Set([starts.year, starts.month, starts.week, starts.today]).sorted() + [ms(tomorrow)]
        days = (0..<StatsAPI.days).reversed().map { ms(calendar.date(byAdding: .day, value: -$0, to: today)!) } + [ms(tomorrow)]
    }

    /// counts 是 periods 夹出来的每一段几条：每样从它的起点加到明天零点
    func periods(_ counts: [Int], all: Int) -> StatsAPI.Periods {
        func from(_ start: Int64) -> Int {
            zip(periods, counts).filter { $0.0 >= start }.reduce(0) { $0 + $1.1 }
        }
        return StatsAPI.Periods(today: from(starts.today), week: from(starts.week), month: from(starts.month), year: from(starts.year), all: all)
    }
}
