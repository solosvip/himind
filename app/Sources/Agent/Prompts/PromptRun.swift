import Foundation

/// 把一条收藏从头问到尾（提示词第 01 张）：长的分几回；一回里有对不上的，告诉它哪里不对再问一次。
/// 一条提示词比一块还长（整份规则文件），从它的头上起给大一倍的再问；一块里条数太多、它的回话写不下，给小一半的。
/// 每问完一块就交出去记着（Progress）：问到一半后台停了，回来接着问，问过的不再花钱。
struct PromptRun: Sendable {
    struct Progress: Codable, Sendable, Equatable {
        /// 原文的指纹：变了就从头问
        var version: String
        /// 接着从第几行（PromptText.rows）问；问完了是 nil
        var next: Int?
        /// 一块给多大：0 是平常那么大，1 大一倍，-1 小一半
        var scale = 0
        var found: [PromptFinding] = []
        /// 有几条没能对上原文
        var missed = 0
        var none: String?
    }

    enum Outcome: Sendable {
        case done(Progress)
        case unfit(String)
        case failed(AIClient.Failure)
        /// 后台停了
        case stopped
    }

    let text: PromptText
    let head: String
    let categories: [PromptAsk.Category]

    func go(_ asker: any AIAsker, from saved: Progress?, keep: @Sendable (Progress) async throws -> Void) async throws -> Outcome {
        let version = text.version
        var progress = saved.flatMap { $0.version == version ? $0 : nil } ?? Progress(version: version, next: text.isEmpty ? nil : 0)
        var stuck = 0
        while let start = progress.next {
            let range = text.block(from: start, limit: progress.limit)
            switch await ask(asker, range, made: progress.found) {
            case .answer(let answer): progress.take(answer, range, of: text)
            case .unfit(let why): return .unfit(why)
            case .failed(let failure) where failure.reach == .shorter && range.count > 1 && progress.scale > Progress.scales.lowerBound:
                progress.scale = min(progress.scale, 0) - 1
            case .failed(let failure): return .failed(failure)
            }
            // 同一处变大变小地来回问，没个完
            stuck = progress.next == start ? stuck + 1 : 0
            guard stuck < 6 else { return .unfit("从同一处问了几次都没有问完") }
            try await keep(progress)
            guard !Task.isCancelled else { return .stopped }
        }
        if progress.found.isEmpty, progress.missed > 0 { return .unfit("找到 \(progress.missed) 条，但没能和原文对上") }
        // 长文里有的几块一条都没有：别的块里有，就不说「没有」
        if !progress.found.isEmpty { progress.none = nil }
        return .done(progress)
    }

    private enum Block {
        case answer(PromptAnswer)
        case unfit(String)
        case failed(AIClient.Failure)
    }

    private func ask(_ asker: any AIAsker, _ range: Range<Int>, made: [PromptFinding]) async -> Block {
        var best: PromptAnswer?, complaints: [String]?
        for _ in 1...2 {
            switch await asker.askLong(PromptAsk.messages(text, range, head: head, categories: categories, made: made, complaints: complaints)) {
            case .failure(let failure):
                // 头一回已经都圈准了、只差别的几样：不等它再通
                if let best, best.missed == 0 { return .answer(best) }
                return .failed(failure)
            case .success(let reply):
                do {
                    let answer = try PromptAnswer.read(reply.text, of: text, in: range, categories: categories, made: made)
                    let whole = best.map(answer.filled) ?? answer
                    if answer.troubles.isEmpty { return .answer(whole) }
                    (best, complaints) = (whole, answer.troubles)
                } catch { complaints = [error.why] }
            }
            guard !Task.isCancelled else { break }
        }
        return best.map(Block.answer) ?? .unfit(complaints?.first ?? "")
    }
}

extension PromptRun.Progress {
    static let scales = -3...3

    /// 这一回给多少字
    var limit: Int { scale < 0 ? PromptAsk.Limits.block >> -scale : PromptAsk.Limits.block << scale }

    /// 收下一块的，定下一块从哪起
    mutating func take(_ answer: PromptAnswer, _ range: Range<Int>, of text: PromptText) {
        var fresh = answer.found
        if range.upperBound < text.rows.count {
            let last = range.last { text.line($0) != nil } ?? range.upperBound - 1
            // 碰到这一块末尾的那条多半没写完：不收，下一块从它那儿接着问
            if let cut = fresh.lastIndex(where: { $0.lastRow >= last }) {
                let head = text.stepped(back: fresh[cut].firstRow, no: range.lowerBound)
                if head > range.lowerBound {
                    next = head
                    fresh.remove(at: cut)
                } else if scale < Self.scales.upperBound {
                    // 它从这一块的头上就开始了，比一块还长：同一处给大一倍的重问
                    scale += 1
                    return
                } else {
                    next = range.upperBound
                }
            } else {
                let done = (fresh.map(\.lastRow).max() ?? range.lowerBound) + 1, back = text.back(from: range.upperBound, characters: PromptAsk.Limits.overlap)
                next = min(range.upperBound, max(done, back))
            }
        } else {
            next = nil
        }
        scale = min(scale, 0)
        for one in fresh {
            // 两块重着的那一截里又报了一遍的，留圈得长的
            if let at = found.firstIndex(where: { $0.overlaps(one) }) {
                if one.text.count > found[at].text.count { found[at] = one }
            } else if !found.contains(where: { $0.same(as: one) }) {
                found.append(one)
            }
        }
        missed += answer.missed
        none = none ?? answer.none.flatMap { $0.isEmpty ? nil : $0 }
    }
}

private extension PromptFinding {
    var firstRow: Int { parts.first?.start.row ?? 0 }
    var lastRow: Int { parts.last?.end.row ?? 0 }
}

private extension PromptText {
    /// 前面紧挨着的几行〔图 1〕、空行也带上：配图常常摆在那条的上面
    func stepped(back row: Int, no lowest: Int) -> Int {
        var row = row
        while row > lowest, line(row - 1) == nil { row -= 1 }
        return row
    }
}
