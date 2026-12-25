import Foundation
import Shared

/// HiGitHub「设置 › 备份与导出」里下载的完整导出（GitHub这条线第 06 张）：读成一个个项目、分类和用途标签表，别的（待办的导入）不用。
/// 文件只读，不改不挪。里面没有说明书全文，也没有封面图；自己把图合进去的认 covers 里的 image（data: 开头、base64 的一段）。
/// 一个项目读不懂（缺编号、名字）只跳过它；整份不是 HiGitHub 的导出抛 Wrong。
struct HiGitHubExport: Sendable {
    /// 不是这种文件，原话给用户看
    struct Wrong: Error, Equatable {
        let message: String

        static let missing = Wrong(message: "找不到所选文件")
        static let other = Wrong(message: "这不是 HiGitHub 的导出文件。请在 HiGitHub 的「设置 › 备份与导出」中点「下载完整导出」，再选择下载的文件")
        static let broken = Wrong(message: "文件不完整，无法读取。请在 HiGitHub 中重新下载一份")
        static let newer = Wrong(message: "这份导出来自更新版本的 HiGitHub，请先更新 himind")
        static let empty = Wrong(message: "这份导出中没有项目")
    }

    struct Category: Equatable, Sendable {
        let id: String
        let name: String
        let parent: String?
        let note: String
        let enabled: Bool
    }

    struct Project: Sendable {
        let id: String
        let link: GitHubLink
        /// 照 GitHubProject.fields 拼的那几样，没有说明书
        let raw: JSONValue
        /// 墙上照它排：点星的时间，没点过星的是收进 HiGitHub 的时间
        let at: Date
        let starredAt: Date?
        let archived: Bool
        let intro: ProjectIntro?
        let category: String?
        /// 封面图，还是 base64 的字：一份几十兆，用到哪张解哪张
        fileprivate(set) var cover: String?
    }

    /// 认得的格式
    static let version: Int64 = 1

    let exportedAt: Date?
    /// 照墙上从旧到新：先存的编号小，同一秒点的两个先后也对
    let projects: [Project]
    /// 照 HiGitHub 里的顺序
    let categories: [Category]
    /// 用途标签表：名字和写给 AI 的说明；早先的导出里没有，是空的
    let tags: [(name: String, note: String)]
    let unreadable: Int

    init(path: String) throws(Wrong) {
        guard let data = try? Data(contentsOf: URL(filePath: path), options: .mappedIfSafe) else { throw .missing }
        try self.init(data)
    }

    init(_ data: Data) throws(Wrong) {
        guard let file = try? JSONValue.parse(data) else { throw data.first == UInt8(ascii: "{") ? .broken : .other }
        guard let version = file["formatVersion"].int, let collections = file["collections"].array, file["categories"].array != nil else { throw .other }
        guard version <= Self.version else { throw .newer }
        guard !collections.isEmpty else { throw .empty }
        let covers = Dictionary((file["covers"].array ?? []).compactMap { one in
            one["collectionId"].int.flatMap { id in one["image"].string.map { (id, $0) } }
        }) { first, _ in first }
        exportedAt = Self.date(file["exportedAt"])
        var found: [(project: Project, collected: Date, id: Int64)] = []
        for one in collections {
            guard var project = Self.project(one) else { continue }
            let id = one["id"].int ?? 0
            project.cover = covers[id]
            found.append((project, Self.date(one["collectedAt"]) ?? project.at, id))
        }
        // HiGitHub 的先后：点星时间 → 收进来的时间 → 编号
        projects = found.sorted { ($0.project.at, $0.collected, $0.id) < ($1.project.at, $1.collected, $1.id) }.map(\.project)
        unreadable = collections.count - found.count
        tags = (file["usageTags"].array ?? []).compactMap { one in
            guard let name = try? TagRecords.checked(one["name"].string ?? "") else { return nil }
            return (name, (try? TagRecords.checkedNote(one["note"].string ?? "")) ?? "")
        }
        categories = (file["categories"].array ?? []).enumerated().compactMap { index, one -> (Int64, Category)? in
            guard let id = one["id"].string, let name = one["name"].string?.trimmingCharacters(in: .whitespacesAndNewlines), !name.isEmpty else { return nil }
            return (one["position"].int ?? Int64(index), Category(id: id, name: name, parent: one["parentId"].string,
                                                                 note: one["note"].string?.trimmingCharacters(in: .whitespacesAndNewlines) ?? "",
                                                                 enabled: one["enabled"] != .bool(false)))
        }.sorted { $0.0 < $1.0 }.map(\.1)
    }

    /// 要导的：不带归档的，或者连归档的一起
    func projects(archived: Bool) -> [Project] { archived ? projects : projects.filter { !$0.archived } }

    private static func project(_ one: JSONValue) -> Project? {
        let repo = one["repository"]
        guard let id = repo["id"].int, let link = GitHubLink(owner: repo["owner"].string ?? "", name: repo["name"].string ?? "") else { return nil }
        let avatar = repo["ownerAvatarUrl"].string ?? ""
        // 作者编号写在头像地址里：…/u/7001?v=4
        let owner = avatar.firstMatch(of: /\/u\/([0-9]+)/).map { String($0.output.1) } ?? ""
        let raw: [String: JSONValue] = [
            "id": .string(String(id)), "owner": .string(link.owner), "owner_id": .string(owner), "name": .string(link.name), "avatar": .string(avatar),
            "description": .string(repo["description"].string ?? ""), "topics": .array(repo["topics"].array ?? []),
            "language": .string(repo["primaryLanguage"].string ?? ""), "license": .string(repo["license"]["spdxId"].string ?? ""),
            "stars": repo["stars"], "archived": .bool(repo["archived"] == .bool(true)),
        ]
        let starred = date(one["starredAt"])
        guard let at = starred ?? date(one["collectedAt"]), (try? GitHubProject(.object(raw))) != nil else { return nil }
        return Project(id: String(id), link: link, raw: .object(raw), at: at, starredAt: starred, archived: one["status"].string == "archived",
                       intro: intro(one["organization"]), category: one["category"]["id"].string ?? one["organization"]["categoryId"].string)
    }

    /// 没有一句话的当没介绍
    private static func intro(_ said: JSONValue) -> ProjectIntro? {
        func text(_ value: JSONValue) -> String { value.string?.trimmingCharacters(in: .whitespacesAndNewlines) ?? "" }
        func list(_ value: JSONValue) -> [String] { (value.array ?? []).map(text).filter { !$0.isEmpty } }
        let line = text(said["oneLine"])
        guard !line.isEmpty else { return nil }
        let usage = said["usage"]
        return ProjectIntro(line: line, about: text(said["detailedSummary"]), abilities: list(said["capabilities"]), scenes: list(said["scenarios"]),
                            usage: usage["forms"].array == nil ? nil
                                : .init(forms: list(usage["forms"]), selfHost: usage["selfHost"] == .bool(true), needsKey: usage["needsKey"] == .bool(true)),
                            aliases: list(said["aliases"]), tags: list(said["usageTags"]), tech: list(said["techTags"]))
    }

    /// 带不带毫秒的都认，也认数据库里那种「2026-06-01 03:04:05」（世界时）
    static func date(_ value: JSONValue) -> Date? {
        guard var text = value.string, !text.isEmpty else { return nil }
        if text.count == 19 { text = text.replacingOccurrences(of: " ", with: "T") + "Z" }
        return (try? Date.ISO8601FormatStyle(includingFractionalSeconds: true).parse(text)) ?? (try? Date.ISO8601FormatStyle().parse(text))
    }
}

extension HiGitHubExport.Project {
    /// 封面图的原样数据；没带、不是图的是 nil
    var picture: Data? {
        guard let cover, cover.hasPrefix("data:image/"), let comma = cover.firstIndex(of: ","), cover[..<comma].hasSuffix(";base64") else { return nil }
        return Data(base64Encoded: String(cover[cover.index(after: comma)...]))
    }
}
