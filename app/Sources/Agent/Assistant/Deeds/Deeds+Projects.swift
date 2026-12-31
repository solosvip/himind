import Foundation
import Shared

// GitHub 的项目：星标、中文介绍、封面、标签。
extension Deeds {
    private static let project = Deed.Need.item("哪个项目")
    /// 介绍里能自己改的几样，那条路要整份交
    private static let parts = ["line", "about", "abilities", "scenes", "tags", "tech"]

    static let projects = Group(name: "GitHub 项目", deeds: [
        .look("星标情况", "跟着哪个账号的星标、收了几个、还剩几个、停在哪", GitHubStarsAPI.stars, keeps: ["user"]),
        Deed(name: "跟着星标收", about: "在 GitHub 上点了星就自动收进来：开还是关", road: .put(GitHubStarsAPI.stars), needs: [.flag("on", "开写 true，关写 false")],
             also: [.get(GitHubStarsAPI.stars)],
             back: { _, door in [.init(.put(GitHubStarsAPI.stars), ["on": try await door.get(GitHubStarsAPI.stars)["on"]])] }),
        Deed(name: "填 GitHub 用户名", about: "跟着谁的星标收", road: .post(GitHubStarsAPI.user), needs: [.text("user", "用户名，或者主页的地址")]),
        Deed(name: "收星标", about: "数完以后，以前点的收不收", road: .post(GitHubStarsAPI.start),
            needs: [.flag("all", "以前的也收写 true，只收以后的写 false", on: "以前的也收", off: "只收以后的")]),
        Deed(name: "看一次星标", about: "现在就去看有没有新点的星", road: .post(GitHubStarsAPI.look)),
        Deed(name: "不跟星标了", about: "忘掉用户名和钥匙，收进来的都留着", road: .post(GitHubStarsAPI.remove), weight: .ask("填过的钥匙会一起删掉，再用要重新填")),
        .look("星标记录", "最近跟着星标收了、归档了哪几个，没收成的为什么", GitHubStarsAPI.log),
        .look("介绍情况", "几个项目还没有中文介绍、几个在排、停在哪", ProjectIntroAPI.intros),
        Deed(name: "补写介绍", about: "给还没有中文介绍的项目都写一份", road: .post(ProjectIntroAPI.intros), fixed: ["action": .string("fill")], weight: .ask(paid)),
        Deed(name: "停下补写", about: "补写介绍停下，新收的照旧写", road: .post(ProjectIntroAPI.intros), fixed: ["action": .string("stop")]),
        Deed(name: "重试写介绍", about: "没写成的、停住的再来", road: .post(ProjectIntroAPI.intros), fixed: ["action": .string("retry")]),
        Deed(name: "写介绍", about: "叫 AI 给一个项目写中文介绍；有了的先写成一份草稿等他看过再换", road: .post(ProjectIntroAPI.write), needs: [project]),
        Deed(name: "改介绍", about: "照他说的改一个项目的中文介绍，只写要改的那几样", road: .post(ProjectIntroAPI.edit),
             needs: [project, .text("line", "一句话").maybe, .text("about", "是什么，一小段").maybe, .text("abilities", "能做什么，一行一条").maybe,
                     .text("scenes", "什么时候用得上，一行一条").maybe, .text("tags", "用途标签，一行一个").maybe, .text("tech", "技术标签，一行一个").maybe],
             also: [.get(ProjectHomeAPI.projects)],
             calls: { filled, door in [try await intro(filled, door, filled.values)] }, back: { filled, door in [try await intro(filled, door, [:])] }),
        Deed(name: "换上新介绍", about: "重写好的那份草稿换不换上", road: .post(ProjectIntroAPI.draft),
             needs: [project, .one("action", "换还是不要", [.init("换上", "accept"), .init("不要", "discard")])]),
        Deed(name: "重做封面", about: "叫 AI 照项目重新画封面；一个或者几个", road: .post(ProjectCoverAPI.batch), needs: [.items("哪几个项目")], fixed: ["order": .bool(true)],
             weight: .ask("画图按张收费"),
             asks: { filled, door in
                 let quote = try await door.ask(.init(.post(ProjectCoverAPI.batch), ["ids": filled["ids"], "order": .bool(false)])),
                     count = quote["count"].int ?? 0
                 return "要画 \(count) 张，" + (quote["price"].number.map { "大约 \(String(format: "%.2f", $0 * Double(count))) 元" } ?? "按张收费")
             }),
        Deed(name: "用自己的图当封面", about: "一个项目的封面换成电脑上的一张图片", road: .post(ProjectCoverAPI.add), needs: [project, .text("path", "图片文件完整的位置")],
             also: [.get(SavedArticle.path)], back: { filled, door in try await cover(filled, door) { $0["current"] == .bool(true) } }),
        Deed(name: "换回原来的封面", about: "一个项目的封面换回它自己带的那张；换过的都还留着", road: .post(ProjectCoverAPI.use), needs: [project], also: [.get(SavedArticle.path)],
             calls: { filled, door in try await cover(filled, door) { $0["kind"].string == "original" } },
             back: { filled, door in try await cover(filled, door) { $0["current"] == .bool(true) } }),
        .look("封面画到哪了", "哪几个封面在画、哪几个没画成", ProjectCoverAPI.redraws),
        Deed(name: "停画封面", about: "排着还没画的都不画了", road: .post(ProjectCoverAPI.cancel)),
        Deed(name: "收起没画成的", about: "没画成的那句提示收起来", road: .post(ProjectCoverAPI.dismiss), needs: [project]),
        .look("画封面时说的话", "画封面时交给 AI 的那段话", ProjectCoverAPI.prompt),
        Deed(name: "改画封面时说的话", about: "换掉那段话；不写 text 是恢复自带的", road: .post(ProjectCoverAPI.prompt), needs: [Deed.Need.text("text", "整段话").maybe],
             also: [.get(ProjectCoverAPI.prompt)],
             back: { _, door in
                 let was = try await door.get(ProjectCoverAPI.prompt)
                 return [.init(.post(ProjectCoverAPI.prompt), was["standard"] == .bool(true) ? [:] : ["text": was["text"]])]
             }),
        .look("重新整理情况", "全部项目重新整理到哪了", ProjectReworkAPI.rework),
        Deed(name: "重新整理项目", about: "全部项目的介绍、标签重新来一遍，先出几个样本给他看", road: .post(ProjectReworkAPI.rework),
             needs: [.one("mode", "重来哪些", [.init("介绍和标签", "all"), .init("只重挑标签", "tags")])], fixed: ["action": .string("start")], weight: .ask(paid)),
        Deed(name: "接着重新整理", about: "样本看过了，剩下的接着整理；停住的也是", road: .post(ProjectReworkAPI.rework), fixed: ["action": .string("proceed")], weight: .ask(paid)),
        Deed(name: "暂停重新整理", about: "重新整理先停下", road: .post(ProjectReworkAPI.rework), fixed: ["action": .string("pause")]),
        Deed(name: "收起重新整理", about: "这一趟到这里为止，还没换上的样本不要了", road: .post(ProjectReworkAPI.rework), fixed: ["action": .string("finish")],
             weight: .ask("还没换上的样本会丢掉")),
        .look("项目标签", "用途标签、技术标签各有哪些、待确认的建议", ProjectTagsAPI.list, keeps: ["id"], only: ["id", "name", "count", "note", "kind"]),
        Deed(name: "改项目标签", about: "用途标签：加一个、改名或者改说明、几个合成一个、删一个，待确认的建议同意或者忽略", road: .post(ProjectTagsAPI.change),
             needs: [.one("action", "做哪样", [.init("加", "add"), .init("改", "edit"), .init("合并", "merge"), .init("删", "delete"), .init("同意建议", "accept"),
                                             .init("忽略建议", "ignore")]),
                     .text("name", "哪个标签；加的写新名字").maybe, .text("names", "合并哪几个，一行一个").maybe, .text("to", "改成、合成什么名字").maybe,
                     .text("note", "说明：什么样的项目贴它").maybe, .number("proposal", 1...Int(Int32.max), "哪条建议的 id").maybe],
             calls: { filled, _ in
                 var body = filled.values
                 if let names = filled.text("names") { body["names"] = lines(names) }
                 return [.init(.post(ProjectTagsAPI.change), body)]
             }),
        Deed(name: "新收的都看过了", about: "刚收进来的项目不再单独摆在最上面", road: .post(ProjectHomeAPI.shelve)),
        .look("相近的项目", "和一个项目最像的几个", RelatedAPI.path, [project], only: ["lead", "source", "source_id", "author_name"]),
        Deed(name: "收 GitHub 项目", about: "照网址收一个 GitHub 项目", road: .post(PhoneAPI.addWaiting), needs: [.text("url", "项目主页的网址")]),
    ])

    /// 换成照条件找的那一张；没有就不用换
    private static func cover(_ filled: DeedFilled, _ door: DeedDoor, _ which: (JSONValue) -> Bool) async throws -> [DeedCall] {
        let covers = try await door.get(SavedArticle.path, ["id": "\(filled["id"].int ?? 0)"])["project"]["covers"].array ?? []
        return covers.first(where: which).map { [.init(.post(ProjectCoverAPI.use), ["id": filled["id"], "name": $0["name"]])] } ?? []
    }

    private static func lines(_ text: String) -> JSONValue {
        .array(text.split(whereSeparator: \.isNewline).map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }.map(JSONValue.string))
    }

    /// 没说到的照现在的写
    private static func intro(_ filled: DeedFilled, _ door: DeedDoor, _ new: [String: JSONValue]) async throws -> DeedCall {
        let now = try await door.get(ProjectHomeAPI.projects, ["ids": "\(filled["id"].int ?? 0)"])["projects"].array?.first?["intro"] ?? .null
        var body = ["id": filled["id"]]
        for part in parts {
            let isList = !["line", "about"].contains(part)
            body[part] = new[part].map { isList ? lines($0.string ?? "") : $0 } ?? (now[part] == .null ? (isList ? .array([]) : .string("")) : now[part])
        }
        return .init(.post(ProjectIntroAPI.edit), body)
    }
}
