import Foundation
@testable import Agent

/// 编的 HiGitHub 完整导出（GitHub这条线第 06 张）：字段照它「设置 › 备份与导出」下载的那一份，项目、作者、介绍、分类全是编的
enum FakeHiGitHub {
    static let owner = "made-up-author"
    /// 第 n 个项目：点星的时间一个比一个晚一小时，n 越大墙上越靠前
    static func starred(_ n: Int) -> String { stamp(Double(n) * 3600) }
    static func stamp(_ seconds: Double) -> String {
        Date(timeIntervalSince1970: 1_780_000_000 + seconds).formatted(Date.ISO8601FormatStyle(includingFractionalSeconds: true))
    }

    /// manual：没点过星，自己贴链接收的
    static func project(_ n: Int, category: String = "ai-tools", manual: Bool = false, archived: Bool = false,
                        said: [String: JSONValue] = [:]) -> JSONValue {
        var words: [String: JSONValue] = [
            "oneLine": .string("第 \(n) 盏编出来的台灯，命令行里开关"), "detailedSummary": .string("装好以后打一句命令，第 \(n) 盏灯就亮了。"),
            "capabilities": list(["一句命令开灯", "几盏灯编成一组"]), "scenarios": list(["半夜写代码，不想起身", "离开桌子时一起关掉"]),
            "categoryId": .string(category), "usageTags": list(["智能家居", "命令行工具"]), "techTags": list(["Swift"]),
            "usage": .object(["forms": list(["命令行"]), "selfHost": .bool(false), "needsKey": .bool(true)]), "aliases": list(["台灯遥控器"]),
        ]
        words.merge(said) { $1 }
        return .object([
            "id": .int(Int64(100 + n)), "status": .string(archived ? "archived" : "active"), "source": .string(manual ? "manual" : "stars"),
            "collectedAt": .string(stamp(1_000_000 + Double(n))), "starredAt": manual ? .null : .string(starred(n)),
            "category": .object(["id": .string(category), "name": .string("不看这里的名字")]), "organization": .object(words),
            "repository": .object([
                "id": .int(Int64(5000 + n)), "owner": .string(owner), "name": .string("lamp-\(n)"), "fullName": .string("\(owner)/lamp-\(n)"),
                "canonicalUrl": .string("https://github.com/\(owner)/lamp-\(n)"), "ownerAvatarUrl": .string("https://avatars.githubusercontent.com/u/7001?v=4"),
                "description": .string("A made-up lamp"), "topics": list(["lamp"]), "primaryLanguage": .string("Swift"),
                "license": .object(["name": .string("MIT License"), "spdxId": .string("MIT")]), "stars": .int(Int64(1000 + n)), "archived": .bool(false),
                "updatedAt": .string("2026-06-01T00:00:00Z"),
            ]),
        ])
    }

    static func category(_ id: String, _ name: String, parent: String? = nil, note: String = "", enabled: Bool = true) -> JSONValue {
        .object(["id": .string(id), "name": .string(name), "parentId": parent.map(JSONValue.string) ?? .null, "enabled": .bool(enabled),
                 "note": .string(note), "color": .string("violet"), "icon": .string("sparkles")])
    }

    /// 一份导出；covers 是哪几个带着封面图（第 n 个 → 图）
    static func export(_ projects: [JSONValue], categories: [JSONValue] = [category("ai-tools", "AI 与智能工具"), category("other", "其他")],
                       covers: [Int: Data] = [:], tags: [(name: String, note: String)] = [], version: Int64 = 1) -> JSONValue {
        let pictures = covers.map { n, data in
            JSONValue.object(["collectionId": .int(Int64(100 + n)), "source": .string("ai"),
                              "image": .string("data:image/png;base64," + data.base64EncodedString())])
        }
        let table = tags.map { JSONValue.object(["name": .string($0.name), "note": .string($0.note)]) }
        return .object([
            "formatVersion": .int(version), "exportedAt": .string("2026-11-09T08:00:00.000Z"), "categories": .array(categories),
            "collections": .array(projects), "covers": .array(pictures), "usageTags": .array(table), "pendingTags": .array([]), "importTasks": .array([]),
        ])
    }

    /// 写成一个临时文件，回完整路径
    static func file(_ export: JSONValue) throws -> URL { try file(try export.encoded()) }
    static func file(_ data: Data) throws -> URL {
        let url = TestTemp.root.appending(path: "higithub-export-\(UUID().uuidString).json")
        try data.write(to: url)
        return url
    }

    private static func list(_ words: [String]) -> JSONValue { .array(words.map(JSONValue.string)) }
}
