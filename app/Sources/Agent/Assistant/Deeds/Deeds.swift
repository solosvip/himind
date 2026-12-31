import Foundation
import Shared

/// himind 里点得到的，助手都能替他做（docs/adr/0031）：一类一类登记在这里，规矩里只写有哪几类、各有哪几样，怎么写它先问。
/// 窗口多了一条路，要么在这里登记一样，要么在 kept 里写明为什么不给它：DeedsTests 守着，漏一条就红。
enum Deeds {
    struct Group: Sendable {
        let name: String, deeds: [Deed]
    }

    static let groups = [collected, media, words, prompts, knowledge, projects, settings, models, backup, inbox, sharing, papers]
    static let all = groups.flatMap(\.deeds)

    /// 一回点名超过几条，花钱的就先问他
    static let many = 10, paid = "会按所选模型的价钱收费，或者用掉订阅的额度"

    static func over(_ most: Int, _ why: String) -> @Sendable (DeedFilled, DeedDoor) async throws -> String? {
        { filled, _ in filled.count > most ? "一共 \(filled.count) 条，\(why)" : nil }
    }

    static func named(_ name: String) -> Deed? { all.first { $0.name == name.trimmingCharacters(in: .whitespaces) } }

    /// 有这一类，或者有这一样
    static func knows(_ name: String) -> Bool { groups.contains { $0.name == name } || named(name) != nil }

    // MARK: - 写给模型的

    /// 规矩里的那一段
    static let guide = """
        himind 里点得到的别的事，你都能替他点。先看这一类怎么写：{"do":[{"how":"下载和导出"}]}；再照着做：{"do":[{"act":"导出","ids":["x/123"],"format":"Markdown"}]}。
        有这几类，冒号后面是各样的名字：
        \(groups.map { "- \($0.name)：\($0.deeds.map(\.name).joined(separator: "、"))" }.joined(separator: "\n"))
        - 他叫你做的直接写上，不问他行不行。撤不回来的、要花钱的，himind 会先备好，在你的话下面放一颗按钮，他点了才做：你说清备好了什么、点了会怎样就行。
        - 他叫你「存一下」一个网址、网上的一页，是放进收藏：{"do":[{"act":"存链接","url":"照抄他写的网址，或者网页的编号 w12"}]}。你打不开的网址也存得了。
        - 他问现在怎样的（备份了没有、用的哪个模型、还剩几个没下），先看再答。
        - 他说「算了」「换回去」「刚才那个撤了」，说的是你替他点过的：{"do":[{"undo":"d41"}]}，编号 himind 做完时写给你了。没有编号的退不回去，能反着再点一样的就再点。
        - 密钥、密码不经过你。
        - 名单里没有的，就是 himind 还做不到：直说没有这一样，不拿像的凑数，也不叫他去哪一页找找看。
        - 你只在他说话的时候动，排着的、跑着的做完了不会回来告诉他：说清现在到哪了、在哪一页看得到，别答应「好了告诉你」「等会儿我再看」。
        - 做没做成，照 himind 回的说；回的话里没有的不猜。

        \(DeedPages.guide)
        """

    /// 这一类里各样怎么写。只记得名字的，写一样的名字也行
    static func how(_ name: String) -> String {
        let asked = name.trimmingCharacters(in: .whitespaces)
        if let group = groups.first(where: { $0.name == asked }) { return "\(group.name)：\n" + group.deeds.map(usage).joined(separator: "\n") }
        if let deed = named(asked) { return usage(deed) }
        let near = all.filter { $0.name.contains(asked) || $0.about.contains(asked) }
        guard !near.isEmpty else { return "没有「\(asked)」。有这几类：\(groups.map(\.name).joined(separator: "、"))" }
        return near.prefix(8).map(usage).joined(separator: "\n")
    }

    static func usage(_ deed: Deed) -> String {
        let shown = (["\"act\":\"\(deed.name)\""] + deed.needs.filter(\.isMust).map { "\"\($0.word)\":\(sample($0))" }).joined(separator: ",")
        let needs = deed.needs.map { need in "\(need.word) \(need.note)\(choices(need))\(need.isMust ? "" : "（可以不写）")" }.joined(separator: "；")
        let weight = switch deed.weight {
        case .look: "只看"
        case .act: deed.asks == nil ? "" : "有的时候要他点一下才做"
        case .ask: "要他点一下才做"
        }
        return "- {\(shown)}：\(deed.about)。" + [needs, weight].filter { !$0.isEmpty }.joined(separator: "。")
    }

    private static func choices(_ need: Deed.Need) -> String {
        guard case .one(let choices) = need.kind else { return "" }
        return "，只能写" + choices.map { "「\($0.name)」" }.joined()
    }

    private static func sample(_ need: Deed.Need) -> String {
        switch need.kind {
        case .text: "\"……\""
        case .number(let range): "\(range.lowerBound)"
        case .flag: "true"
        case .one(let choices): "\"\(choices.first?.name ?? "")\""
        case .items: "[\"x/123\"]"
        case .item: "\"x/123\""
        case .source: "\"X\""
        case .sources: "[\"X\"]"
        case .category: "\"影像\""
        case .categories: "[\"影像\"]"
        case .prompt: "\"p12\""
        case .prompts: "[\"p12\"]"
        case .shelf: "\"图片 › 风景\""
        case .listed: "\"名字\""
        }
    }
}

extension Deed {
    static func look(_ name: String, _ about: String, _ road: Road, _ needs: [Need] = [], calls: Calls? = nil, keeps: Set<String> = [],
                     only: Set<String> = []) -> Deed {
        .init(name: name, about: about, road: road, needs: needs, weight: .look, calls: calls, keeps: keeps, only: only)
    }

    static func look(_ name: String, _ about: String, _ path: String, _ needs: [Need] = [], calls: Calls? = nil, keeps: Set<String> = [],
                     only: Set<String> = []) -> Deed {
        look(name, about, .get(path), needs, calls: calls, keeps: keeps, only: only)
    }
}
