import Foundation
import Shared

// 重做封面，资料库这边的几步（GitHub这条线第 09 张；画在 CoverPainter）：排上、记着走到哪、画图时说的话。画好的那张和自己选的一样留着、能来回换（Library+Covers）。
extension Library {
    typealias Covers = ProjectCoverAPI
    private static let promptKey = "github_cover_prompt"

    /// 设置里给「重做封面」选的那个图片生成模型
    func coverModel() throws -> StoredAIModel? {
        let stored = try storedAIModels()
        return stored.models.first { $0.id == stored.uses[AIModelAPI.Feature.projectCover.rawValue] }
    }

    private static let noModel = Rejection(status: 428, message: "未选择图片生成模型，请在设置的「AI 功能」中为「重做封面」选择")

    func askCover(_ item: Int64) throws {
        guard let found = try database.detailItem(item), found.source == Source.github.id, !found.needsCompletion else {
            throw Rejection(status: 404, message: "找不到这个项目，可能已被删除")
        }
        guard try coverModel() != nil else { throw Self.noModel }
        try database.redraws.add(item, at: now())
        changes.record([item], content: false)
    }

    /// 几个项目一起重画要花多少；order 是真的排上。别的来源的、废纸篓里的、资料没取全的不算
    func askCovers(_ items: [Int64], order: Bool) throws -> Covers.Quote {
        guard let model = try coverModel() else { throw Self.noModel }
        let entries = Dictionary(uniqueKeysWithValues: try database.redraws.all().map { ($0.item, $0) })
        var quote = Covers.Quote(count: 0, kept: 0, going: 0, price: model.image?.price, parallel: Self.parallel(model))
        var asked: [Int64] = [], seen: Set<Int64> = []
        for item in items where seen.insert(item).inserted {
            guard try database.redraws.drawable(item) else { continue }
            switch entries[item] {
            case let one? where one.problem == nil: quote.going += 1
            case let one? where one.kept: (quote.kept, asked) = (quote.kept + 1, asked + [item])
            default: (quote.count, asked) = (quote.count + 1, asked + [item])
            }
        }
        guard order, !asked.isEmpty else { return quote }
        let time = now()
        try database.together { for item in asked { try database.redraws.add(item, at: time) } }
        changes.record(asked, content: false)
        return quote
    }

    func cancelWaitingCovers() throws { changes.record(try database.redraws.cancel(), content: false) }

    private static func parallel(_ model: StoredAIModel?) -> Int { model?.image?.parallel ?? AIModelAPI.Drawing.defaultParallel }

    /// 点开的这一个画到哪了
    func redraw(of item: Int64) throws -> Covers.Redraw {
        let model = try coverModel(), price = model?.image?.price
        guard let one = try database.redraws.all(item).first else { return .init(phase: model == nil ? .unset : .idle, price: price) }
        if let problem = one.problem { return .init(phase: .failed, problem: problem, price: price, kept: one.kept ? true : nil) }
        return .init(phase: one.sent == nil ? .waiting : .drawing, since: one.sent, price: price)
    }

    func dismissRedraw(_ item: Int64) throws {
        try database.redraws.dismiss(item)
        changes.record([item], content: false)
    }

    /// 侧栏底部那一行要的
    func redraws() throws -> Covers.Redraws {
        let all = try database.redraws.all()
        return .init(drawing: all.filter { $0.problem == nil }.map { .init(id: $0.item, name: $0.name, waiting: $0.sent == nil ? true : nil) },
                     failed: all.filter { $0.problem != nil }.map { .init(id: $0.item, name: $0.name, problem: $0.problem) })
    }

    // MARK: - 画一张

    /// 手上画着 busy 这几个时，下一个画哪个；已经画满设的那几张了是 nil
    func nextRedraw(except busy: Set<Int64>) throws -> CoverRecords.Job? {
        busy.count < Self.parallel(try coverModel()) ? try database.redraws.next(except: busy) : nil
    }

    /// 要发出去了：先记下再发；刚被取消的回 false，不发
    func redrawSent(_ item: Int64, to model: String) throws -> Bool {
        let going = try database.redraws.sent(item, to: model, at: now())
        changes.record([item], content: false)
        return going
    }

    func redrawBack(_ item: Int64) throws {
        try database.redraws.back(item)
        changes.record([item], content: false)
    }

    func redrawGot(_ task: String, for item: Int64) throws { try database.redraws.got(task, for: item) }

    func redrawDone(_ item: Int64) throws {
        try database.redraws.remove(item)
        changes.record([item], content: false)
    }

    func redrawFailed(_ item: Int64, _ problem: String, kept: Bool) throws {
        try database.redraws.fail(item, problem, kept: kept)
        changes.record([item], content: false)
    }

    // MARK: - 画图时说的话

    func coverPrompt() throws -> Covers.Prompt {
        let own = try database.setting(Self.promptKey).flatMap { $0.isEmpty ? nil : $0 }
        return .init(text: own ?? CoverPrompt.standard, standard: own == nil)
    }

    /// 改成 text；nil、和默认的一样是恢复默认
    func setCoverPrompt(_ text: String?) throws -> Covers.Prompt {
        let typed = text?.trimmingCharacters(in: .whitespacesAndNewlines)
        if let typed {
            guard typed.count <= Covers.maxPrompt else { throw Rejection.badRequest("提示词最多 \(Covers.maxPrompt) 个字") }
            if let lost = CoverPrompt.places.first(where: { !typed.contains($0) }) { throw Rejection.badRequest("提示词中需要保留 \(lost)") }
        }
        try database.setSetting(Self.promptKey, typed == CoverPrompt.standard ? "" : typed ?? "")
        return try coverPrompt()
    }

    /// 给这个项目画的话：名字和介绍换成它自己的。发出去的只有项目公开主页上的字
    func coverOrder(_ item: Int64) throws -> String {
        guard let folder = try database.folder(of: item), let raw = try existingRawData(in: root.appending(path: folder, directoryHint: .isDirectory)) else {
            throw Rejection(status: 404, message: "这个项目的文件不完整，无法重做封面")
        }
        let project = try GitHubProject(raw["raw"])
        let readme = try GitHubReadme(project.readme, of: project.link) { $0 }.lines
        let about = [CoverPrompt.about(readme), project.description, try projectIntro(item: item)?.line ?? ""].first { !$0.isEmpty }
        return CoverPrompt.filled(try coverPrompt().text, name: project.link.name, about: about ?? project.topics.joined(separator: "、"))
    }
}
