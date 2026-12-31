import Foundation
import Shared

// 收藏、分类、作者、收藏原因：改分类名、标星、挪分类这些归「change」「category」那几种单子管，这里是剩下的。
extension Deeds {
    private static let reasons = Deed.Listed(road: .get(ReasonAPI.reasons), list: "reasons")

    static let saveLink = "存链接"

    static let collected = Group(name: "收藏和分类", deeds: [
        Deed(name: saveLink, about: "把一个网址存进收藏：推文、公众号、小红书、GitHub、普通网页都行", road: .post(PhoneAPI.save),
             needs: [.text("url", "哪个网址，照抄他写的；网上查到的写编号 w12")], link: "url"),
        .look("各平台条数", "各平台一共、未读、标星、没分类、归档、废纸篓各几条", MarkAPI.tallies, calls: nil, only: ["source", "total", "unread", "starred", "unsorted", "archived",
                                                                                                    "trashed"]),
        .look("查作者", "一个平台里收过哪些作者、各几条", AuthorAPI.authors, [.source("哪个平台")], only: ["name", "handle", "count", "last_saved", "pinned"]),
        .look("看一个作者", "一个作者的简介、收过他几条、什么时候收的", AuthorAPI.profile, [.source("哪个平台"), .listed("author", "作者的名字", author).named("id")]),
        Deed(name: "置顶作者", about: "把一个作者放到侧栏上，或者取消", road: .post(AuthorAPI.pin),
             needs: [.source("哪个平台"), .listed("author", "作者的名字", author).named("id"), .flag("pinned", "置顶写 true，取消写 false", on: "", off: "取消")],
             also: [.get(AuthorAPI.authors)],
             back: { filled, door in
                 let all = try await door.get(AuthorAPI.authors, ["source": filled.text("source") ?? ""])["authors"].array ?? []
                 let was = all.first { $0["id"] == filled["author"] }?["pinned"] == .bool(true)
                 return was == filled.on("pinned") ? [] : [.init(.post(AuthorAPI.pin),
                     ["source": filled["source"], "id": filled["author"], "pinned": .bool(was)])]
             }),
        Deed(name: "归档项目", about: "GitHub 的项目收进归档：不在墙上、搜不到，内容留着；拿出来写 false", road: .post(TrashAPI.archive),
             needs: [.items("哪几个项目"), .flag("archived", "归档写 true，拿出来写 false", on: "", off: "拿出来")]),
        Deed(name: "不给 AI 看", about: "把收藏设为不给其他 AI 看：设了以后你也看不到，要改回来得他自己在窗口里点", road: .post(MarkAPI.mark),
             needs: [.items("哪几条")], fixed: ["withheld": .bool(true)]),
        Deed(name: "只留作者的评论", about: "把一条收藏里别人的评论都删掉，作者本人写的留着", road: .post(CommentAPI.delete), needs: [.item("哪一条")],
             fixed: ["keep": .string("author")], weight: .ask("删掉的评论找不回来")),
        Deed(name: "彻底删除收藏", about: "把废纸篓里的几条彻底删掉，连下载好的图片、视频", road: .post(TrashAPI.purge), needs: [.binned("废纸篓里的哪几条")],
             weight: .ask("彻底删除后找不回来")),
        Deed(name: "清空废纸篓", about: "废纸篓里的都彻底删掉；不写 source 是每个平台的都清空", road: .post(TrashAPI.purge), needs: [.source("只清空哪个平台的").maybe],
             also: [.get(MarkAPI.tallies)], weight: .ask("彻底删除后找不回来"),
             asks: { filled, door in
                 let full = try await binned(filled, door)
                 return (full.count > 1 ? full.map { "\($0.name) \($0.count) 条" }.joined(separator: "、") : "\(full[0].count) 条") + "，彻底删除后找不回来"
             },
             calls: { filled, door in try await binned(filled, door).map { .init(.post(TrashAPI.purge), ["source": .string($0.source)]) } }),
        Deed(name: "分类排前后", about: "把一个分类挪到同一层的另一个前面、后面；before、after 都不写是挪到最前", road: .post(CategoryAPI.order),
             needs: [.category("category", "哪个分类"),
                     .category("before", "排到哪个分类前面").maybe, .category("after", "排到哪个分类后面").maybe], also: [.get(CategoryAPI.categories)],
             calls: { filled, door in
                 let (old, new) = try await order(filled, door)
                 return old == new ? [] : [.init(.post(CategoryAPI.order), ["ids": .array(new.map(JSONValue.int))])]
             },
             back: { filled, door in [.init(.post(CategoryAPI.order), ["ids": .array(try await order(filled, door).old.map(JSONValue.int))])] }),
        Deed(name: "停用分类", about: "一个分类先不用了，AI 不再往里放；里面的搬到 to，不写是变成没分类", road: .post(CategoryAPI.shelve),
             needs: [.category("category", "哪个分类").named("id"), .category("to", "里面的搬到哪个分类").maybe]),
        .look("停用的分类", "哪几个分类停用着", CategoryAPI.shelf, only: ["name", "note", "children"]),
        Deed(name: "重新启用分类", about: "把停用着的分类放回来，里面是空的", road: .post(CategoryAPI.shelf),
             needs: [.listed("category", "停用着的哪个分类", .init(road: .get(CategoryAPI.shelf), list: "shelved")).named("id")], also: [.get(CategoryAPI.shelf)]),
        Deed(name: "给分类找收藏", about: "叫 AI 把别处的收藏看一遍，挑出该放进这几个分类的，列出来等他点", road: .post(FindAPI.start),
             needs: [.init(word: "categories", kind: .categories, note: "给哪几个分类找"), .flag("again", "从头再找一遍写 true", on: "从头再找", off: "").maybe],
             weight: .ask("要把很多条收藏逐条问一遍「自动归类」选的模型，会花钱")),
        .look("找到哪了", "给分类找收藏找到哪了", FindAPI.finds, only: ["state", "asked", "total", "problem"]),
        Deed(name: "停下找收藏", about: "给分类找收藏先停下，以后能接着", road: .post(FindAPI.stop), needs: [.init(word: "categories", kind: .categories, note: "哪几个分类的")]),
        Deed(name: "收起找到的", about: "找好的那几行不看了，收起来", road: .post(FindAPI.close), needs: [.init(word: "categories", kind: .categories, note: "哪几个分类的")]),
        .look("没归成的", "自动归类停在哪、为什么、还剩几条", FilingAPI.stuck, only: ["source", "source_id", "lead"]),
        Deed(name: "重新自动归类", about: "没归成的收藏都从头再试一次", road: .post(FilingAPI.retry)),
        Deed(name: "不是这一类", about: "告诉 himind 这一条不该放进这个分类，以后 AI 也不放", road: .post(FilingAPI.refuse),
             needs: [.item("哪一条"), .category("category", "哪个分类")]),
        .look("收藏原因", "有哪几个收藏原因、AI 在不在自动填", ReasonAPI.reasons, keeps: ["filling"]),
        Deed(name: "新建收藏原因", about: "原因表里加一个", road: .post(ReasonAPI.reasons), needs: [.text("name", "叫什么")]),
        Deed(name: "收藏原因改名", about: "原因表里的一个换个名字", road: .post(ReasonAPI.rename),
             needs: [.listed("reason", "哪一个", reasons).named("id"), .text("name", "改成什么")], also: [.get(ReasonAPI.reasons)],
             back: { filled, door in
                 let was = try await door.get(ReasonAPI.reasons)["reasons"].array?.first { $0["id"] == filled["reason"] }?["name"] ?? .null
                 return [.init(.post(ReasonAPI.rename), ["id": filled["reason"], "name": was])]
             }),
        Deed(name: "删除收藏原因", about: "原因表里去掉一个，记着它的收藏不删", road: .post(ReasonAPI.remove), needs: [.listed("reason", "哪一个", reasons).named("id")]),
        Deed(name: "收藏原因排前后", about: "把一个原因排到第几个", road: .post(ReasonAPI.order),
             needs: [.listed("reason", "哪一个", reasons), .number("place", 1...100, "排到第几个")], also: [.get(ReasonAPI.reasons)],
             calls: { filled, door in
                 var ids = try await reasonIds(door)
                 guard let id = filled["reason"].int, let place = filled["place"].int else { return [] }
                 ids.removeAll { $0 == id }
                 ids.insert(id, at: min(Int(place) - 1, ids.count))
                 return [.init(.post(ReasonAPI.order), ["ids": .array(ids.map(JSONValue.int))])]
             },
             back: { _, door in [.init(.post(ReasonAPI.order), ["ids": .array(try await reasonIds(door).map(JSONValue.int))])] }),
        Deed(name: "自动填写收藏原因", about: "新收藏要不要 AI 自动填为什么收", road: .post(ReasonAPI.filling), needs: [.flag("on", "开写 true，关写 false")],
             also: [.get(ReasonAPI.reasons)], fixed: ["agree": .bool(true)],
             asks: { filled, door in
                 guard filled.on("on"), try await door.get(ReasonAPI.reasons)["to_agree"] != .null else { return nil }
                 return "收藏的文字和原因表会发给「自动归类」选的那一家"
             },
             back: { _, door in [.init(.post(ReasonAPI.filling), ["on": try await door.get(ReasonAPI.reasons)["filling"], "agree": .bool(true)])] }),
    ])

    private static let author = Deed.Listed(road: .get(AuthorAPI.authors), list: "authors", names: ["name", "handle"],
                                            query: { ["source": $0.text("source") ?? ""] })

    private static func reasonIds(_ door: DeedDoor) async throws -> [Int64] {
        (try await door.get(ReasonAPI.reasons)["reasons"].array ?? []).compactMap { $0["id"].int }
    }

    /// 废纸篓里有东西的平台，各几条
    private static func binned(_ filled: DeedFilled, _ door: DeedDoor) async throws -> [(source: String, name: String, count: Int64)] {
        let all = try await door.get(MarkAPI.tallies)["sources"].array ?? [], asked = filled["source"].string
        let full: [(source: String, name: String, count: Int64)] = all.compactMap { one in
            guard let id = one["source"].string, asked == nil || asked == id, let count = one["trashed"].int, count > 0 else { return nil }
            return (id, Source.all.first { $0.id == id }?.folder ?? id, count)
        }
        guard !full.isEmpty else { throw Rejection(status: 404, message: asked == nil ? "每个平台的废纸篓都是空的" : "这个平台的废纸篓是空的") }
        return full
    }

    /// 全部分类的先后：那一个连着自己的小类一起挪
    private static func order(_ filled: DeedFilled, _ door: DeedDoor) async throws -> (old: [Int64], new: [Int64]) {
        // 各套分类各排各的
        let whole = try await door.get(CategoryAPI.categories)["categories"].array ?? [], mine = whole.first { $0["id"] == filled["category"] }?["source"]
        let all = whole.filter { $0["source"] == mine }
        let old = all.compactMap { $0["id"].int }, parents = Dictionary(uniqueKeysWithValues: all.compactMap { one in one["id"].int
            .map { ($0, one["parent"].int) } })
        guard let id = filled["category"].int else { return (old, old) }
        func isMine(_ one: Int64, _ top: Int64) -> Bool { one == top || parents[one] == .some(top) }
        let moving = old.filter { isMine($0, id) }
        var left = old.filter { !isMine($0, id) }
        if let beside = filled["before"].int ?? filled["after"].int {
            guard parents[beside] == parents[id], beside != id else { throw Rejection.badRequest("两个分类要在同一层") }
            let isBefore = filled["before"].int != nil
            // 他说的是谁在谁前面，已经是了就不动
            if let own = old.firstIndex(of: id), let other = old.firstIndex(of: beside), isBefore == (own < other) { return (old, old) }
            left.insert(contentsOf: moving, at: isBefore ? left.firstIndex(of: beside) ?? 0 : (left.lastIndex { isMine($0, beside) } ?? left.count - 1) + 1)
        } else {
            let parent = parents[id] ?? nil
            left.insert(contentsOf: moving, at: parent.flatMap { top in left.firstIndex(of: top).map { $0 + 1 } } ?? 0)
        }
        return (old, left)
    }
}
