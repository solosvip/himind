import Foundation
import Shared

// 模型：接了哪几个、哪个功能用哪个、本地的开没开。密钥不经它：加模型、换密钥、换接口地址去窗口里填（换了地址，原来那把密钥就送到别处去了）。
extension Deeds {
    private static let features: [Deed.Choice] = [
        ("助手", "assistant"), ("语义搜索", "semanticSearch"), ("每日检查", "dailyCheck"), ("翻译", "translate"),
        ("识别图片文字", "readPictures"), ("校对", "tidyTranscript"), ("自动归类", "quickDecide"), ("知识库拆解", "knowledgeSplit"),
        ("知识树沉淀", "knowledgeSettle"), ("整理提示词", "promptGather"), ("GitHub 项目介绍", "projectIntro"), ("重做封面", "projectCover"),
    ].map { .init($0.0, $0.1) }
    private static let efforts = AIModelAPI.Effort.allCases.map { Deed.Choice($0.name, $0.rawValue) }
    private static let mine = Deed.Need.listed("model", "接的哪个模型，写名字",
        .init(road: .get(AIModelAPI.models), list: "models", names: ["name", "model"])).named("id")

    static let models = Group(name: "模型", deeds: [
        .look("看模型", "接了哪几个模型、这台 Mac 上有哪几个 AI 工具、哪个功能用哪个（uses 里写的是 id）", AIModelAPI.models,
              keeps: ["id"], only: ["id", "name", "model", "state", "note", "has_key", "embedding", "format", "models"]),
        Deed(name: "选模型", about: "一个功能换用哪个模型", road: .post(AIModelAPI.use),
             needs: [.one("feature", "哪个功能", features), .text("model", "哪个模型：看模型里的名字，「ChatGPT」「本地模型」也行，识别图片文字还能写「Mac 自带」；不用了写「不使用」"),
                     .text("tool_model", "本机的 AI 工具里再挑它的哪个模型，像 haiku").maybe, Deed.Need.one("effort", "思考深度", efforts).maybe],
             also: [.get(AIModelAPI.models), .get(ChatGPTAPI.state)],
             asks: { filled, door in
                 let models = try await door.get(AIModelAPI.models), use = try await use(filled, models, door), feature = filled.text("feature") ?? ""
                 let list = ["quickDecide": "to_agree", "dailyCheck": "to_agree_checks", "semanticSearch": "to_agree_vectors",
                             "readPictures": "to_agree_pictures"][feature]
                 guard let list, let id = use["model"]?.string, (models[list].array ?? []).contains(.string(id)) else { return nil }
                 return switch feature {
                 case "quickDecide": "以后新收藏的文字、全部分类的名字和说明会发给这一家"
                 case "dailyCheck": "以后新存的收藏、分类和知识库里的句子会发给这一家"
                 case "readPictures": "以后新收藏的图片会发给这一家，按它的价钱收费或算进订阅的额度"
                 default: "全部收藏和知识库的文字" + (models["letters"].int.map { "（约 \($0 / 10000 + 1) 万字）" } ?? "") + "会发给这一家，按它的价钱收费"
                 }
             },
             calls: { filled, door in [.init(.post(AIModelAPI.use), try await use(filled, try await door.get(AIModelAPI.models), door))] },
             back: { filled, door in
                 let now = try await door.get(AIModelAPI.models), feature = filled.text("feature") ?? "", was = now["uses"][feature]
                 var body = ["feature": filled["feature"], "model": was == .string(AIModelAPI.unused) ? .null : was, "agree": .bool(true)]
                 for (key, list) in [("tool_model", "tool_models"), ("effort", "efforts")] where now[list][feature] != .null { body[key] = now[list][feature] }
                 return [.init(.post(AIModelAPI.use), body)]
             }),
        Deed(name: "测试模型", about: "试一下接的一个模型通不通，通不通、为什么都写在回话里", road: .post(AIModelAPI.test), needs: [mine], also: [.get(AIModelAPI.models)],
             calls: { filled, door in
                 let one = try await one(filled, door)
                 return [.init(.post(AIModelAPI.test), Dictionary(uniqueKeysWithValues: ["id", "url", "model", "format", "embedding"].map { ($0, one[$0]) })
                     .filter { $0.value != .null })]
             }),
        Deed(name: "改模型", about: "接的一个模型改名字，或者换成同一家的另一个模型名；换地址、换密钥要他自己去填", road: .post(AIModelAPI.edit),
             needs: [mine, .text("name", "名字改成什么").maybe, .text("model_name", "模型名换成什么").maybe], also: [.get(AIModelAPI.models)],
             calls: { filled, door in
                 var new = try await draft(filled, door)
                 if filled["name"] != .null { new["name"] = filled["name"] }
                 if filled["model_name"] != .null { new["model"] = filled["model_name"] }
                 return [.init(.post(AIModelAPI.edit), new)]
             },
             back: { filled, door in [.init(.post(AIModelAPI.edit), try await draft(filled, door))] }),
        Deed(name: "删除模型", about: "接的一个模型不要了，它的密钥一起删，用着它的功能空出来", road: .post(AIModelAPI.remove), needs: [mine],
             weight: .ask("它的密钥会一起删掉，要再用得重新填")),
        Deed(name: "找本机的 AI 工具", about: "把这台 Mac 重新找一遍，看装了哪几个 AI 工具", road: .post(AIModelAPI.findLocal), fixed: ["deep": .bool(true)]),
        .look("ChatGPT 账号", "登录着没有、能用哪几个模型", ChatGPTAPI.state),
        Deed(name: "退出 ChatGPT", about: "退出登录，用着它的功能就停了", road: .post(ChatGPTAPI.signOut), weight: .ask("要再用得重新在浏览器里登录")),
        .look("本地模型情况", "本地的语义搜索、语音识别、识别图片文字下好没有、开没开，处理到第几条、什么时候处理", LocalModelAPI.state, keeps: ["key"]),
        Deed(name: "本地模型", about: "本地的语义搜索、语音识别、识别图片文字：打开、关闭、下载、暂停下载、接着下载、删除", road: .post(LocalModelAPI.model),
             needs: [.one("key", "哪个", [.init("语义搜索", "semantic"), .init("语音识别", "asr"), .init("识别图片文字", "pictures")]),
                     .one("action", "做什么", [.init("打开", "on"), .init("关闭", "off"), .init("下载", "download"), .init("暂停下载", "pause"), .init("接着下载", "resume"),
                                             .init("删除", "delete")])],
             asks: { filled, _ in
                 let size = filled.text("key") == "pictures" ? "约 300 MB" : "好几 GB"
                 return switch filled.text("action") {
                 case "download": "要下\(size)，也占这么多硬盘"
                 case "delete": "再用要重新下载\(size)"
                 default: nil
                 }
             }),
        Deed(name: "改处理时间", about: "本地的语义搜索、语音识别什么时候处理：夜里、一直、电脑空闲时；几点到几点、只在插电时、慢一点。只管这两样", road: .post(LocalModelAPI.queue),
             needs: [Deed.Need.one("mode", "什么时候", [.init("夜里", "night"), .init("一直", "now"), .init("电脑空闲时", "idle")]).maybe,
                     .text("from", "夜里从几点，像 23:00").maybe, .text("to", "到几点，像 08:00").maybe, .flag("plug", "只在插电时", on: "只在插电时", off: "用电池也行").maybe,
                     .flag("slow", "慢一点、少占电脑", on: "慢一点", off: "不放慢").maybe],
             also: [.get(LocalModelAPI.state)],
             back: { filled, door in
                 let now = try await door.get(LocalModelAPI.state)["queue"]
                 return [.init(.post(LocalModelAPI.queue), filled.values.reduce(into: [:]) { $0[$1.key] = now[$1.key] })]
             }),
        Deed(name: "现在就处理", about: "本地模型排着的马上开始，或者先停下", road: .post(LocalModelAPI.queue), needs: [.flag("running", "开始写 true，停下写 false", on: "", off: "先停下")]),
        Deed(name: "先处理这几条", about: "这几条插到最前面，马上算好能按意思搜", road: .post(LocalModelAPI.process), needs: [.items("哪几条")]),
    ])

    private static func one(_ filled: DeedFilled, _ door: DeedDoor) async throws -> JSONValue {
        try await door.get(AIModelAPI.models)["models"].array?.first { $0["id"] == filled["model"] } ?? .null
    }

    /// 那条路要整份交；没写密钥就是不动
    private static func draft(_ filled: DeedFilled, _ door: DeedDoor) async throws -> [String: JSONValue] {
        let now = try await one(filled, door)
        return Dictionary(uniqueKeysWithValues: ["id", "name", "url", "model", "format", "image", "embedding"].map { ($0, now[$0]) })
            .filter { $0.value != .null }
    }

    /// 他说的模型是哪一个：接的、本机工具、ChatGPT、本地的
    private static func use(_ filled: DeedFilled, _ models: JSONValue, _ door: DeedDoor) async throws -> [String: JSONValue] {
        func plain(_ text: String?) -> String { (text ?? "").lowercased().filter { !$0.isWhitespace && $0 != "-" } }
        let asked = plain(filled.text("model"))
        var body = ["feature": filled["feature"], "agree": .bool(true)]
        if filled["effort"] != .null { body["effort"] = filled["effort"] }
        if ["不使用", "不用", "关闭", "无"].contains(asked) {
            body["model"] = .null
            return body
        }
        if filled.text("feature") == AIModelAPI.Feature.readPictures.rawValue {
            let own = asked.contains("自带") || asked == AIModelAPI.macPictures ? AIModelAPI.macPictures
                : asked.contains("本地") || asked.contains("ocr") || asked == AIModelAPI.localPictures ? AIModelAPI.localPictures : nil
            if let own {
                body["model"] = .string(own)
                return body
            }
        }
        if asked.contains("本地") || asked == AIModelAPI.localVectors, filled.text("feature") == AIModelAPI.Feature.semanticSearch.rawValue {
            body["model"] = .string(AIModelAPI.localVectors)
            return body
        }
        let mine = models["models"].array ?? []
        var tools = models["local"].array ?? []
        let account = try await door.get(ChatGPTAPI.state)
        if account["signed_in"] == .bool(true) { tools.append(.object(["id": .string(ChatGPTAPI.id), "name": .string("ChatGPT"),
            "models": account["models"]])) }
        func hits(_ rows: [JSONValue]) -> [JSONValue] {
            let same = rows.filter { [plain($0["name"].string), plain($0["model"].string), plain($0["id"].string)].contains(asked) }
            return same.isEmpty ? rows.filter { !asked.isEmpty
                && (plain($0["name"].string).contains(asked) || plain($0["model"].string).contains(asked)) } : same
        }
        let found = hits(mine) + hits(tools), names = (mine + tools).compactMap { $0["name"].string }
        guard found.count == 1 else {
            throw Rejection.badRequest((found.isEmpty ? "没有「\(filled.text("model") ?? "")」。" : "对得上好几个。") + "能选的：\(names.joined(separator: "、"))、不使用")
        }
        body["model"] = found[0]["id"]
        if let wanted = filled.text("tool_model") {
            let all = found[0]["models"].array ?? []
            guard let one = all.first(where: { [plain($0["id"].string), plain($0["name"].string)].contains(plain(wanted)) })
                ?? all.first(where: { plain($0["name"].string).contains(plain(wanted)) }) else {
                throw Rejection.badRequest("它没有「\(wanted)」。能挑的：\(all.compactMap { $0["name"].string }.joined(separator: "、"))")
            }
            body["tool_model"] = one["id"]
        }
        return body
    }
}
