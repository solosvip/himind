import Foundation
import Shared

// 为什么收（ReasonAPI，快速决策和技能第 14 张）：原因表的增删改排，给一条记上、去掉，让不让 AI 填。
// - 删掉原因、给一条记上和去掉以后，变了的那几条推给窗口；改名、排顺序不碰收藏，窗口自己换上回话。
// - 能撤销：加原因、删原因、给一条记上和去掉；改名、排顺序不记（和分类一样）。
// - AI 填原因要把原因表上的名字发出去，选「快速决策」时的老说法是「仅用于归类」，没写这一样：所以另记同意过谁（agreedReasons），
//   没同意以前照旧只分类，原因那几道题一道都不问。开关默认开着，同意过就生效。
extension Library {
    func reasons() throws -> ReasonAPI.Reasons {
        let stored = try storedAIModels()
        return ReasonAPI.Reasons(reasons: try database.reasons.all(), filling: stored.fillsReasons, toAgree: stored.reasonsToAgree)
    }

    func createReason(_ name: String) throws -> Undoable<ReasonAPI.Reason> {
        let made = try database.reasons.create(name)
        return Undoable(made, undo: undoLog.record(.reason(.created(made.id))))
    }

    func renameReason(_ id: Int64, to name: String) throws -> ReasonAPI.Reason {
        try database.reasons.rename(id, to: name)
    }

    func removeReason(_ id: Int64) throws -> Undoable<MarkAPI.Marked> {
        let (had, step) = try database.reasons.remove(id)
        changes.record(had, content: false)
        return Undoable(MarkAPI.Marked(changed: had), undo: undoLog.record(.reason(step)))
    }

    func orderReasons(_ ids: [Int64]) throws -> ReasonAPI.Reasons {
        try database.reasons.order(ids)
        return try reasons()
    }

    func markReason(_ marking: ReasonAPI.Marking) throws -> Undoable<MarkAPI.Marked> {
        guard let step = try database.reasons.mark(marking, at: now()) else { return Undoable(MarkAPI.Marked(changed: []), undo: nil) }
        changes.record([marking.id], content: false)
        return Undoable(MarkAPI.Marked(changed: [marking.id]), undo: undoLog.record(.reason(step)))
    }

    /// 让不让 AI 填。打开时还没同意过发给这一家、这回也没带同意的回 409
    func fillReasons(_ filling: ReasonAPI.Filling) throws -> ReasonAPI.Reasons {
        _ = try updateAIModels { stored in
            guard filling.on else {
                stored.reasonsOff = true
                return
            }
            guard let using = stored.uses[AIModelAPI.Feature.quickDecide.rawValue] else {
                throw Rejection(status: 409, message: "请先在「AI 功能」中为「自动归类」选择模型")
            }
            if filling.agree { stored.agreeReasons(to: using) }
            guard stored.needsAgreement(for: using, in: stored.agreedReasons) == false else {
                throw Rejection(status: 409, message: "填写收藏原因会把原因的名称一起发给它，需要你先同意")
            }
            stored.reasonsOff = false
        }
        return try reasons()
    }
}

extension Library.StoredAIModels {
    /// 选给快速决策以后，新收藏的文字会发给谁：接口地址的域名，或者本机 AI 工具、订阅账号的编号；服务就开在这台电脑上的回 nil，内容不出去
    func recipient(_ id: String) -> String? {
        guard let model = models.first(where: { $0.id == id }) else { return id }
        let host = URLComponents(string: model.url)?.host?.lowercased() ?? model.url
        return ["127.0.0.1", "localhost", "::1", "[::1]"].contains(host) ? nil : host
    }

    func needsAgreement(for id: String, in agreed: [String]) -> Bool {
        recipient(id).map { !agreed.contains($0) } ?? false
    }

    mutating func agreeReasons(to id: String) {
        if let recipient = recipient(id), !agreedReasons.contains(recipient) { agreedReasons.append(recipient) }
    }

    mutating func agreePictureWords(to id: String) {
        if let recipient = recipient(id), !agreedPictureWords.contains(recipient) { agreedPictureWords.append(recipient) }
    }

    /// 快速决策选的那个，归类时看图里的字之前还要再同意一回；没选、内容不出这台电脑、同意过的是 nil
    var wordsToAgree: String? { decider.flatMap { needsAgreement(for: $0, in: agreedPictureWords) ? $0 : nil } }

    private var decider: String? { uses[AIModelAPI.Feature.quickDecide.rawValue] }

    /// AI 现在填不填原因：选了快速决策、没关、内容不出这台电脑或者同意过
    var fillsReasons: Bool { decider.map { !reasonsOff && !needsAgreement(for: $0, in: agreedReasons) } ?? false }

    /// 打开之前还要同意发给它
    var reasonsToAgree: String? { decider.flatMap { needsAgreement(for: $0, in: agreedReasons) ? $0 : nil } }
}
