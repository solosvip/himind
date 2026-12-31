import Foundation
import Shared

// 提示词、知识库、助手自己写的报告。改题目、标星、挪分类、改知识库里的句子归「prompt」「claim」「topic」那几种单子。
extension Deeds {
    private static let promptShelves = Deed.Need(word: "category", kind: .shelf, note: "哪一类，像「图片 › 风景」").named("id")

    static let prompts = Group(name: "提示词", deeds: [
        Deed(name: "整理提示词", about: "把收藏里能直接复制的提示词圈出来，放进提示词那一页；圈过的重来一遍", road: .post(PromptAPI.gather),
             needs: [Deed.Need.items("哪几条收藏").named("id").each], fixed: ["back": .bool(true)], asks: over(many, paid)),
        .look("整理到哪了", "一条收藏里的提示词整理到哪了", PromptAPI.gathering, [.item("哪一条")]),
        Deed(name: "重试整理提示词", about: "没整理成的从头再来，停住的接着做", road: .post(PromptAPI.retry)),
        Deed(name: "新建提示词分类", about: "提示词里加一个分类", road: .post(PromptAPI.addCategory),
             needs: [.one("kind", "哪一类里", [.init("图片", "image"), .init("视频", "video"), .init("前端", "web"), .init("文字", "text")]), .text("name", "叫什么")]),
        Deed(name: "提示词分类改名", about: "提示词的一个分类换个名字", road: .post(PromptAPI.renameCategory), needs: [promptShelves, .text("name", "改成什么")],
             also: [.get(PromptAPI.prompts)],
             back: { filled, door in
                 let all = try await door.get(PromptAPI.prompts, ["ids": ""])["categories"].array ?? []
                 return [.init(.post(PromptAPI.renameCategory),
                     ["id": filled["category"], "name": all.first { $0["id"] == filled["category"] }?["name"] ?? .null])]
             }),
        Deed(name: "删除提示词分类", about: "去掉一个分类，里面的归到「其他」", road: .post(PromptAPI.removeCategory), needs: [promptShelves]),
        Deed(name: "换提示词的图", about: "墙上换成原来那条收藏里的第几张图", road: .post(PromptAPI.pictures),
             needs: [.prompt("哪一条提示词"), .number("place", 1...500, "第几张，照原文的先后")], also: [.get(PromptAPI.pictures)],
             calls: { filled, door in
                 let all = try await door.get(PromptAPI.pictures, ["id": "\(filled["id"].int ?? 0)"])["choices"].array ?? [], at = Int(filled["place"].int ?? 1)
                 guard all.indices.contains(at - 1) else { throw Rejection.badRequest("能换的一共 \(all.count) 张") }
                 return [.init(.post(PromptAPI.pictures), ["id": filled["id"], "url": all[at - 1]["url"], "tile": all[at - 1]["tile"]]
                     .filter { $0.value != .null })]
             }),
        Deed(name: "彻底删除提示词", about: "把提示词废纸篓里的几条彻底删掉", road: .post(PromptAPI.purge),
             needs: [.init(word: "ids", kind: .prompts(trashed: true), note: "废纸篓里的哪几条")], weight: .ask("彻底删除后找不回来")),
        Deed(name: "清空提示词废纸篓", about: "提示词废纸篓里的都彻底删掉", road: .post(PromptAPI.purge), fixed: ["all": .bool(true)], weight: .ask("彻底删除后找不回来")),
    ])

    private static let directions = Deed.Listed(road: .get(KnowledgeAPI.directions), list: "directions")
    private static let direction = Deed.Need.listed("direction", "哪个方向", directions).named("id")

    static let knowledge = Group(name: "存到知识库", deeds: [
        Deed(name: "存到知识库", about: "照拆解方向把收藏拆开，核对后写进知识库", road: .post(KnowledgeAPI.extract),
             needs: [.keys("哪几条收藏"), .listed("direction", "照哪个方向拆；他没说就不写，照各自合适的", directions).maybe],
             also: [.post(KnowledgeAPI.extractPlan), .get(KnowledgeAPI.directions)], asks: over(5, paid),
             calls: { filled, door in
                 let keys = filled["ids"].array ?? []
                 if filled["direction"] != .null { return [.init(.post(KnowledgeAPI.extract),
                     ["keys": .array(keys), "directions": .array([filled["direction"]])])] }
                 // 没说照哪个：和窗口里的小窗一样，先问合适的有哪几个；一条一条问，各有各的
                 var calls: [DeedCall] = []
                 for key in keys {
                     let plan = try await door.ask(.init(.post(KnowledgeAPI.extractPlan), ["keys": .array([key]), "wait": .bool(true)]))
                     if let cannot = plan["cannot"].string { throw Rejection.badRequest(cannot) }
                     calls.append(.init(.post(KnowledgeAPI.extract), ["keys": .array([key]), "directions": plan["checked"]]))
                 }
                 return calls
             }),
        .look("拆解进度", "存到知识库的几条各到哪了、停在哪", KnowledgeAPI.extract, only: ["id", "key", "title", "state", "why", "waits", "until", "ahead"]),
        Deed(name: "取消拆解", about: "一件还没拆完的不拆了", road: .post(KnowledgeAPI.extractCancel), needs: [.text("id", "拆解进度里那一件的 id，j 开头")]),
        Deed(name: "重试拆解", about: "一件没拆成的再来一次", road: .post(KnowledgeAPI.extractRetry), needs: [.text("id", "拆解进度里那一件的 id，j 开头")]),
        .look("自动读收藏情况", "每存一条自动读进知识库：开没开、读到哪、花了多少", KnowledgeAPI.study),
        Deed(name: "自动读收藏", about: "新存的收藏要不要自动读进知识库", road: .post(KnowledgeAPI.study), needs: [.flag("on", "开写 true，关写 false")],
             also: [.get(KnowledgeAPI.study)],
             asks: { filled, _ in filled.on("on") ? "以后每存一条都要问一遍所选的模型，会按它的价钱收费，或者用掉订阅的额度" : nil },
             calls: { filled, _ in [studying(filled.on("on"))] }, back: { _, door in [studying(try await door.get(KnowledgeAPI.study)["on"] == .bool(true))] }),
        .look("以前的还有几条没读", "以前存的收藏里还有几条没自动读过", KnowledgeAPI.studyOlder, [.sources("sources", "只数哪几个平台").maybe],
              calls: { filled, _ in
                  let ids = (filled["sources"].array ?? []).compactMap(\.string)
                  return [.init(.get(KnowledgeAPI.studyOlder), query: ids.isEmpty ? [:] : ["sources": ids.joined(separator: ",")])]
              }),
        Deed(name: "补读以前的", about: "以前存的收藏也自动读进知识库；写了平台、分类的只读那些", road: .post(KnowledgeAPI.study),
             needs: [.sources("sources", "哪几个平台").maybe, Deed.Need(word: "categories", kind: .categories, note: "哪几个分类").maybe],
             fixed: ["action": .string("fill")], weight: .ask(paid)),
        Deed(name: "停下补读", about: "补读以前的停下", road: .post(KnowledgeAPI.study), fixed: ["action": .string("stop")]),
        Deed(name: "重试自动读", about: "没读成的、停住的再来", road: .post(KnowledgeAPI.study), fixed: ["action": .string("retry")]),
        .look("拆解方向", "有哪几个拆解方向、各拆什么、开没开", KnowledgeAPI.directions, only: ["name", "when", "when_not", "use", "on", "body", "entries"]),
        Deed(name: "新建拆解方向", about: "教 himind 以后照一个新的方向拆收藏，像「菜谱」「合同条款」", road: .post(KnowledgeAPI.change),
             needs: [.text("name", "叫什么"), .text("text", "怎么拆：要拆出哪几样、每样写什么、什么不要，写成给另一个 AI 看的说明"), .text("when", "什么样的收藏适合这么拆")],
             fixed: ["op": .string("create"), "kind": .string("direction"), "use": .string("read")]),
        Deed(name: "改拆解方向", about: "改一个方向的说明", road: .post(KnowledgeAPI.change), needs: [direction, .text("text", "改好以后的整段说明")],
             also: [.get(KnowledgeAPI.directions)], fixed: ["op": .string("edit"), "field": .string("body")]),
        Deed(name: "开关拆解方向", about: "一个方向用不用", road: .post(KnowledgeAPI.change), needs: [direction, .flag("on", "用写 true，不用写 false")],
             fixed: ["op": .string("edit"), "field": .string("on")]),
        Deed(name: "删除拆解方向", about: "去掉一个方向，它拆出来的条目一起删", road: .post(KnowledgeAPI.change), needs: [direction],
             fixed: ["op": .string("remove")], weight: .ask("它拆出来的条目会一起删掉")),
    ])

    private static func studying(_ on: Bool) -> DeedCall { .init(.post(KnowledgeAPI.study), ["action": .string(on ? "on" : "off")]) }

    private static let reports = Deed.Listed(road: .get(ReportAPI.list), list: "reports", names: ["title"], mark: "r")
    private static let binned = Deed.Listed(road: .get(ReportAPI.list), list: "trashed", names: ["title"], mark: "r")

    static let papers = Group(name: "报告和每日检查", deeds: [
        .look("写过的报告", "写过哪几份报告、废纸篓里有哪几份", ReportAPI.list, keeps: ["id"], only: ["id", "title", "began_at", "state"]),
        Deed(name: "报告改名", about: "一份报告换个题目", road: .post(ReportAPI.rename), needs: [.listed("report", "哪一份", reports).named("id"), .text("title", "改成什么")],
             also: [.get(ReportAPI.list)],
             back: { filled, door in
                 let was = try await door.get(ReportAPI.list)["reports"].array?.first { $0["id"] == filled["report"] }?["title"] ?? .null
                 return [.init(.post(ReportAPI.rename), ["id": filled["report"], "title": was])]
             }),
        Deed(name: "删除报告", about: "一份报告放进废纸篓", road: .post(ReportAPI.remove), needs: [.listed("report", "哪一份", reports).named("id")],
             back: { filled, _ in [.init(.post(ReportAPI.restore), ["id": filled["report"]])] }),
        Deed(name: "放回报告", about: "废纸篓里的一份报告放回来", road: .post(ReportAPI.restore), needs: [.listed("report", "废纸篓里的哪一份", binned).named("id")],
             back: { filled, _ in [.init(.post(ReportAPI.remove), ["id": filled["report"]])] }),
        Deed(name: "彻底删除报告", about: "废纸篓里的一份报告彻底删掉", road: .post(ReportAPI.purge), needs: [.listed("report", "废纸篓里的哪一份", binned)],
             weight: .ask("彻底删除后找不回来"), calls: { filled, _ in [.init(.post(ReportAPI.purge), ["ids": .array([filled["report"]])])] }),
        Deed(name: "立即检查", about: "每日检查现在就看一遍新存的", road: .post(CheckAPI.run)),
        .look("每日检查的单子", "单子上还有几处等他点、上次什么时候查的。开着的每天晚上 9 点查一回，几点查改不了", CheckAPI.sheet),
    ])
}
