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

    func askCover(_ item: Int64) throws {
        guard let found = try database.detailItem(item), found.source == Source.github.id, !found.needsCompletion else {
            throw Rejection(status: 404, message: "找不到这个项目，可能已被删除")
        }
        guard try coverModel() != nil else { throw Rejection(status: 428, message: "未选择图片生成模型，请在设置的「AI 功能」中为「重做封面」选择") }
        try database.redraws.add(item, at: now())
        changes.record([item], content: false)
    }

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
        return .init(drawing: all.filter { $0.problem == nil }.map { .init(id: $0.item, name: $0.name) },
                     failed: all.filter { $0.problem != nil }.map { .init(id: $0.item, name: $0.name, problem: $0.problem) })
    }

    // MARK: - 画一张

    func nextRedraw() throws -> CoverRecords.Job? { try database.redraws.next() }

    /// 要发出去了：先记下再发
    func redrawSent(_ item: Int64, to model: String) throws {
        try database.redraws.sent(item, to: model, at: now())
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
