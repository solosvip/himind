import Foundation

/// 归一份、写一页：从资料库取材料，问 AI，交回去（知识库第 05 张）。先做哪一件、没成怎么办归 Settler。
struct SettleWork: Sendable {
    /// 没成：为什么。unsure 是一样都没做成、说不准是不是模型的事，连着几件都这样，整队就停
    struct Missed: Error {
        var why: String
        var unsure = false
    }

    /// 归的这会儿知识树动过（要放进去的那个主题刚删了）、这一份自己又改过：没归的几句照新的样子重来。来几回都这样才算没成
    struct Moved: Error { var why: String }

    /// 写的这会儿那一页动过，或者已经没有要写的了：过一会儿再看
    struct Later: Error {}

    /// 一句话带几段「别处提到的」
    static let elsewhere = 5

    let library: Library
    let ask: SettleAsk
    let web: WebQuotes
    /// 上不上网（Settler.online）
    let online: Bool
    /// 用户别的收藏里像是在说这句话的几段
    let near: @Sendable (String) async -> [SemanticSearch.Near]

    private var today: String { LocalTime.day(library.now(), library.timeZone) }

    // MARK: - 归一份

    func place(_ one: Library.ToPlace) async throws {
        let ground = try await library.withKnowledge { try $0.ground() }
        let placed: Placer.Placed
        do { placed = try await Placer(ask: ask).place(one.entry, on: ground) } catch let failure as Placer.Failure {
            AgentLog.write("沉淀：\(one.entry.entry) \(failure)")
            throw Missed(why: "无法识别 AI 的回复", unsure: true)
        }
        let (fresh, old, review) = try await verified(placed.plan, one.entry, ground)
        try Task.checkCancellation()
        let left: Bool
        do {
            left = try await library.storePlaced(SettleSteps(placed.plan, fresh: fresh, old: old, review: review).steps, from: one, model: placed.model)
        } catch let rejection as Rejection {
            AgentLog.write("沉淀：\(one.entry.entry) 没交进去：\(rejection.message)")
            throw Moved(why: "归类时知识树有改动")
        }
        if left { throw Moved(why: "部分内容未能归入知识树") }
    }

    /// 新放上树的几句标什么、树上的老句子要不要改，和这条收藏的总评
    private func verified(_ plan: SettlePlan, _ entry: Knowledge.Pending, _ ground: SettleGround) async throws
        -> (fresh: [Int: SettlePlan.Verdict], old: [String: SettlePlan.Verdict], review: VerifyAnswer.Review?) {
        var claims = try await library.claimsToVerify(plan, from: entry, on: ground, online: online)
        for index in claims.indices {
            let found = await near(claims[index].text)
            guard !found.isEmpty else { continue }
            claims[index].elsewhere = Array(try await library.elsewhere(found, besides: claims[index]).prefix(Self.elsewhere))
        }
        let verifier = Verifier(ask: ask, web: web, today: today)
        var fresh: [Int: SettlePlan.Verdict] = [:], old: [String: SettlePlan.Verdict] = [:], review: VerifyAnswer.Review?
        let questions = VerifyQuestion.split(claims, online: online, today: today)
        for (index, var question) in questions.enumerated() {
            if index == questions.count - 1 {
                let settled = SettleReview(plan, of: entry.entry, online: online, fresh: fresh, old: old, asking: Set(question.claims.map(\.key)))
                question.review = .init(head: entry.head, settled: settled.lines)
            }
            let result = try await answer(question, verifier, entry.entry)
            for (key, verdict) in result.verdicts {
                switch key {
                case .fresh(let index): fresh[index] = verdict
                case .old(let id): old[id] = verdict
                }
            }
            review = result.review
        }
        return (fresh, old, SettleReview(plan, of: entry.entry, online: online, fresh: fresh, old: old).verdict(review))
    }

    /// 查证一问。这一问不肯答、答不了的，不耽误归类：照没查的放
    private func answer(_ question: VerifyQuestion, _ verifier: Verifier, _ entry: String) async throws -> Verifier.Result {
        do { return try await verifier.verify(question) } catch let failure as AIClient.Failure where failure.spares {
            AgentLog.write("沉淀：\(entry) 有一问查证没问成，照没查的放：\(failure.message)")
            return .init(verdicts: Verifier.unchecked(question))
        }
    }

    // MARK: - 写一页

    func write(_ topic: String) async throws {
        guard let page = try await page(topic) else { throw Later() }
        let question = WriteQuestion(page, online: online, today: today)
        let written = try await Writer(ask: ask, web: web, today: today).write(question)
        if !written.troubles.isEmpty { AgentLog.write("沉淀：\(topic) 没写成的几面：\(written.troubles.joined(separator: "；"))") }
        guard !written.isBlank else { throw Missed(why: "正文未通过核对", unsure: true) }
        try Task.checkCancellation()
        let left: Set<String>?
        do { left = try await library.finishWriting(written.steps, asked: page, model: written.model) } catch let rejection as Rejection {
            AgentLog.write("沉淀：\(topic) 写好的没存进去：\(rejection.message)")
            throw Missed(why: "正文未能保存")
        }
        guard let left else { throw Later() }
        guard left.isEmpty else {
            let failed = written.failed.map { "「\($0)」" }.joined()
            throw Missed(why: failed.isEmpty ? "部分正文未能保存" : failed + "的正文未通过核对")
        }
    }

    /// 这一页要写的；没有要写的、主题没了是 nil
    private func page(_ topic: String) async throws -> WriteQuestion.Page? {
        do { return try await library.pageToWrite(topic) } catch let rejection as Rejection where rejection.status == 404 { return nil }
    }
}

private extension Knowledge.Pending {
    /// 《三杯都酸？先看水温》，小林。利害关系：……
    var head: String {
        let who = ["《\(SettleText.line(item.title, limit: 80))》", item.author].filter { !$0.isEmpty }.joined(separator: "，")
        return who + (stake.map { $0.isEmpty ? "" : "。利害关系：" + $0 } ?? "")
    }
}

private extension AIClient.Failure {
    /// 只是这一问不行，别的照问
    var spares: Bool { temporary == nil && reach != .everything }
}
