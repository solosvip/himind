import Foundation
import Shared

/// 窗口里去得了的几页，他怎么说、窗口那边怎么写（助手第 14 张）。窗口那边认不认得，app/Tests/Samples/AssistantPages.json 两边都对着查。
enum DeedPages {
    /// 设置有哪几页，和窗口的 settings/lib/tabs.ts 一样
    static let settings = ["收集", "AI 功能", "知识库", "GitHub", "模型", "资料库", "备份", "统计", "给其他 AI 用", "外观", "快捷键", "关于"]
    static let filters: [(name: String, filter: WindowAPI.Filter)] = [("星标", .starred), ("未读", .unread)]
    /// 一个平台里固定的几部分 → 窗口那边怎么写
    static let parts = [("没分类", "尚未归类"), ("作者", "作者"), ("归档", "归档"), ("废纸篓", "废纸篓")]
    static let prompts = [("图片", "image"), ("视频", "video"), ("前端", "web"), ("文字", "text"), ("废纸篓", "bin")]
    static let others: [(name: String, page: [String])] = [
        ("知识库", ["知识库"]), ("知识库/待归类", ["知识库", "waiting"]), ("知识库/最近更新", ["知识库", "recent"]), ("提示词", ["提示词"]), ("收件箱", ["收件箱"]),
        ("报告", ["助手"]), ("报告/废纸篓", ["助手", "报告废纸篓"]), ("改动", ["助手", "改动"]), ("每日检查", ["助手", "每日检查"]),
    ]

    static let guide = """
        他要看哪一页、打开哪一样：{"do":[{"go":"设置/备份"}]}，himind 替他把窗口换过去。
        - go 写编号，打开那一样；或者写哪一页：平台的名字，后面能加「/星标」「/未读」「/没分类」「/废纸篓」「/分类/影像」「/作者/名字」，像「小红书/星标」；\
        \(others.map(\.name).joined(separator: "、"))；提示词后面能加「/图片」「/视频」「/前端」「/文字」「/废纸篓」；设置后面加哪一页：\(settings.joined(separator: "、"))。
        - 收藏加 "in":"浏览器" 是打开原来的网页，"in":"访达" 是在访达里显示它。
        - 要他自己填密钥、密码、登录的，用它带他到那一页。
        """

    static func plain(_ name: String) -> String { name.lowercased().filter { !$0.isWhitespace && !"「」《》›>".contains($0) } }
}

extension Library {
    /// 编号认成那一样，别的认成哪一页。认不出来的说清有哪几页
    func going(to place: String, _ how: AssistantAPI.Going.How) async throws -> (title: String, going: AssistantAPI.Going) {
        if let ref = try assistantRefs([place]).first {
            guard how == .here || ref.kind == .item else { throw Rejection.badRequest("只有收藏能在浏览器里打开、在访达里显示") }
            let name = "《\(ref.title)》"
            return (how == .here ? name : how == .browser ? "在浏览器中打开\(name)" : "在访达中显示\(name)", .init(ref: ref, how: how))
        }
        guard how == .here else { throw Rejection.badRequest("没有「\(place)」这一条。\(Self.findFirst)") }
        let parts = place.split(separator: "/").map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }, asked = parts.map(DeedPages.plain)
        guard let first = asked.first else { throw Rejection.badRequest("go 要写编号，或者哪一页") }
        if let one = DeedPages.others.first(where: { DeedPages.plain($0.name) == asked.joined(separator: "/") }) {
            return (one.name.replacing("/", with: " › "), .init(page: one.page))
        }
        if first == "提示词", let kind = DeedPages.prompts.first(where: { $0.0 == asked.last }) { return ("提示词 › \(kind.0)", .init(page: ["提示词"], kind: kind.1)) }
        if first == "设置" {
            guard asked.count > 1 else { return ("设置", .init(page: ["设置"])) }
            guard let tab = DeedPages.settings.first(where: { DeedPages.plain($0) == asked[1] }) else {
                throw Rejection.badRequest("设置里没有「\(parts[1])」。有这几页：\(DeedPages.settings.joined(separator: "、"))")
            }
            return ("设置 › \(tab)", .init(page: ["设置", tab]))
        }
        guard let source = sources.first(where: { DeedPages.plain($0.folder) == first || $0.id == first }) else {
            throw Rejection.badRequest("没有「\(place)」这一页。go 写编号，或者写：\((sources.map(\.folder) + DeedPages.others.map(\.name)).joined(separator: "、"))、设置")
        }
        guard asked.count > 1 else { return (source.folder, .init(page: [source.id])) }
        if let one = DeedPages.filters.first(where: { asked[1].contains($0.name) }) { return ("\(source.folder) › \(one.name)",
            .init(page: [source.id], filter: one.filter)) }
        if asked.count > 2 || !DeedPages.parts.contains(where: { $0.0 == asked[1] || $0.1 == asked[1] }) { return try await inside(source, parts, asked) }
        let part = DeedPages.parts.first { $0.0 == asked[1] || $0.1 == asked[1] }!
        guard part.0 != "归档" || source.id == Source.github.id else { throw Rejection.badRequest("只有 GitHub 有归档") }
        return ("\(source.folder) › \(part.0)", .init(page: [source.id, part.1]))
    }

    /// 一个平台里的哪个分类、哪个作者
    private func inside(_ source: Source, _ parts: [String], _ asked: [String]) async throws -> (title: String, going: AssistantAPI.Going) {
        if asked[1] == "作者" {
            let name = String(asked[2].trimmingPrefix("@"))
            let hits = try authors(source: source.id).authors.filter { [DeedPages.plain($0.name), DeedPages.plain($0.handle)].contains(name) }
            guard let one = hits.first else { throw Rejection.badRequest("\(source.folder) 里没有收过「\(parts[2])」") }
            return ("\(source.folder) › \(one.name)", .init(page: [source.id, "作者", one.id]))
        }
        let name = parts.dropFirst(asked[1] == "分类" ? 2 : 1).joined(separator: " › "), own = CategoryAPI.own.contains(source.id) ? source.id : nil
        let names = CategoryNames(try database.categories.all())
        guard let id = names.find(name, in: own) else { throw unknown(name, names) }
        return ("\(source.folder) › \(names.path(id))", .init(page: [source.id, "分类", "\(id)"]))
    }
}
