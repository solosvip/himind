import Foundation
import Shared

// 转文字的队伍在核心库里的那张表（视频转文字第 01 张）：transcriptions 一行一个排着、在转、没转成的视频（收藏编号 + 视频的地址；
// 不记 视频/ 里的文件名，那是按先后编的号，重新抓取、删评论会挪，见 Transcripts），
// 照排进来的先后转（rowid）。转好了这一行删掉，文字存在收藏文件夹里（Transcripts）。后台重开时在转的改回排着，接着转。
// 没转成的留着原因，点「重试」重新排到最后。收藏彻底删掉时一起删（外键）。
// 在转的、本机模型因为内存不够排着时 waiting 写着等谁做完（内存统筹，本地模型统一管理第 03 张）；转完一段、没转成、后台重开时清掉。
// 在转的、本机模型先照新的版本单补装库时 updating 是 1（本地模型统一管理第 02 张）；补装完、没转成、后台重开时清掉。
// SQL 里写的 'queued'、'running'、'failed' 就是 ItemDetail.Transcript.State 的值（读出来照它认）。
// 整理（第 05 张）是同一行的下一步（step 从 speech 换成 tidy）：转好了要整理的，这一行不删、改成排着整理，
// 还在原来的先后（rowid 不变），所以转好一个紧接着整理它；整理好了删掉，没整理成留着原因，点「重试」重新排到最后。
// 翻译（待定第 29 张，开着「外文的转完翻成中文」）一样是同一行的下一步（step 换成 translate）：转好（开着整理的整理好）、是外文的，紧接着翻它；
// 翻好了删掉，没翻成留着原因（卡片里「重试翻译」直接翻，翻好了也删掉这一行，finishTranslating）。
struct TranscribeRecords {
    private let database: SQLite

    init(_ database: SQLite) { self.database = database }

    /// 做哪一步：转文字、整理、翻译（SQL 里 step 那一列的值）
    enum Step: String, Sendable {
        case speech, tidy, translate
    }

    struct Job: Hashable, Sendable {
        let item: Int64
        /// 视频的地址（自动下的那档的，Contents.File.url）
        let video: String
        var step: Step = .speech
    }

    /// 排进去：没排过的、没转成的排到最后；已经排着、在转的（转文字、整理都算）不动
    func enqueue(_ job: Job) throws {
        try database.transaction {
            let state = try database.rows("SELECT state FROM transcriptions WHERE item = ? AND video = ?", [.integer(job.item), .text(job.video)]).first?[0].text
            guard state == nil || state == "failed" else { return }
            try database.execute("DELETE FROM transcriptions WHERE item = ? AND video = ?", [.integer(job.item), .text(job.video)])
            try database.execute("INSERT INTO transcriptions (item, video, state, step) VALUES (?, ?, 'queued', ?)",
                                 [.integer(job.item), .text(job.video), .text(job.step.rawValue)])
        }
    }

    /// 排在最前面的一个，改成在做。steps 这几样先不拿（用什么转还没设好、接口歇着），besides 这几个先不拿；
    /// last 是没成过的几个，有别的先拿别的（TranscribeWaits）
    func take(without steps: Set<Step> = [], besides: Set<Job> = [], last: Set<Job> = []) throws -> Job? {
        try database.transaction {
            let waiting = try database.rows("SELECT item, video, step FROM transcriptions WHERE state = 'queued' ORDER BY rowid").compactMap { row -> Job? in
                guard let item = row[0].integer, let video = row[1].text else { return nil }
                return Job(item: item, video: video, step: row[2].text.flatMap(Step.init(rawValue:)) ?? .speech)
            }.filter { !steps.contains($0.step) && !besides.contains($0) }
            guard let job = waiting.first(where: { !last.contains($0) }) ?? waiting.first else { return nil }
            try database.execute("UPDATE transcriptions SET state = 'running', permille = 0, error = NULL WHERE item = ? AND video = ?",
                                 [.integer(job.item), .text(job.video)])
            return job
        }
    }

    /// 不是它的事：放回去排着，原来的先后不变，写着为什么在等
    func putBack(_ job: Job, _ reason: String) throws {
        try database.execute("""
            UPDATE transcriptions SET state = 'queued', permille = 0, error = ?, waiting = NULL, updating = 0 WHERE item = ? AND video = ? AND state = 'running'
            """, [.text(reason), .integer(job.item), .text(job.video)])
    }

    /// 记成没成的自己再来一回；用户点过重试、删掉了的不动。回排没排上
    func again(_ job: Job) throws -> Bool {
        try database.execute("UPDATE transcriptions SET state = 'queued', error = NULL WHERE item = ? AND video = ? AND step = ? AND state = 'failed'",
                             [.integer(job.item), .text(job.video), .text(job.step.rawValue)])
        return try database.rows("SELECT changes()")[0][0].integer == 1
    }

    /// 转好了要整理、整理好了（或转好了）要翻：这一行改成排着做下一步（先后不变，紧接着做它）
    func next(_ job: Job, _ step: Step) throws {
        try database.execute("UPDATE transcriptions SET step = ?, state = 'queued', permille = 0, error = NULL WHERE item = ? AND video = ?",
                             [.text(step.rawValue), .integer(job.item), .text(job.video)])
    }

    /// 在卡片里点「翻译」「重试翻译」翻好了：排着翻、没翻成的这一行不用了（在转、在整理的不动）
    func finishTranslating(item: Int64, video: String) throws {
        try database.execute("DELETE FROM transcriptions WHERE item = ? AND video = ? AND step = 'translate' AND state != 'running'", [.integer(item), .text(video)])
    }

    /// 重新保存带来了平台字幕：还排着转、没转成的这一行不用了，不然详情里一直写着「转写失败」、转好了又把字幕盖掉（正在转的不动）
    func dropWaitingSpeech(item: Int64, video: String) throws {
        try database.execute("DELETE FROM transcriptions WHERE item = ? AND video = ? AND step = 'speech' AND state != 'running'",
                             [.integer(item), .text(video)])
    }

    /// 转到几成（0～1）：转完一段了，不再排着等内存
    func progress(_ job: Job, _ value: Double) throws {
        try database.execute("UPDATE transcriptions SET permille = ?, waiting = NULL WHERE item = ? AND video = ? AND state = 'running'",
                             [.integer(Int64((min(max(value, 0), 1) * 1000).rounded())), .integer(job.item), .text(job.video)])
    }

    func fail(_ job: Job, _ reason: String) throws {
        try database.execute("UPDATE transcriptions SET state = 'failed', error = ?, waiting = NULL, updating = 0 WHERE item = ? AND video = ?",
                             [.text(reason), .integer(job.item), .text(job.video)])
    }

    /// 在转的这个在等本机模型补装库（now 是 true）、补装完了（false）
    func updating(_ job: Job, _ now: Bool) throws {
        try database.execute("UPDATE transcriptions SET updating = ? WHERE item = ? AND video = ? AND state = 'running'",
                             [.integer(now ? 1 : 0), .integer(job.item), .text(job.video)])
    }

    /// 在转的这个因为内存不够排着等谁做完；轮到了是 nil
    func waiting(_ job: Job, _ who: String?) throws {
        try database.execute("UPDATE transcriptions SET waiting = ? WHERE item = ? AND video = ? AND state = 'running'",
                             [who.map { .text($0) } ?? .null, .integer(job.item), .text(job.video)])
    }

    /// 转好了（或者视频已经不在这条里了）：不再排着
    func finish(_ job: Job) throws {
        try database.execute("DELETE FROM transcriptions WHERE item = ? AND video = ?", [.integer(job.item), .text(job.video)])
    }

    /// 后台重开：上回在转的接着转
    func resume() throws {
        try database.execute("UPDATE transcriptions SET state = 'queued', permille = 0, waiting = NULL, updating = 0 WHERE state = 'running'")
    }

    /// 这一条里各个视频排着、在转、没转成的样子（视频的地址 → 样子）；整理、翻译那一步的是转好了（state done），整理到哪了写在 tidying、翻到哪了写在 translating
    func states(of item: Int64) throws -> [String: ItemDetail.Transcript] {
        var states: [String: ItemDetail.Transcript] = [:]
        for row in try database.rows("SELECT video, state, permille, error, step, waiting, updating FROM transcriptions WHERE item = ?", [.integer(item)]) {
            guard let video = row[0].text, let state = row[1].text.flatMap(ItemDetail.Transcript.State.init(rawValue:)) else { continue }
            if row[4].text == Step.tidy.rawValue {
                states[video] = ItemDetail.Transcript(state: .done, progress: 1, tidying: .init(state: state, error: row[3].text))
            } else if row[4].text == Step.translate.rawValue {
                states[video] = ItemDetail.Transcript(state: .done, progress: 1, translating: .init(state: state, error: row[3].text))
            } else {
                states[video] = ItemDetail.Transcript(state: state, progress: Double(row[2].integer ?? 0) / 1000, error: row[3].text, waitingFor: row[5].text,
                                                      updating: row[6].integer == 1 ? true : nil)
            }
        }
        return states
    }
}
