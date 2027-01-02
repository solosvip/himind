import Foundation
import Shared

// 设置、模型、给别的程序用。
extension Deeds {
    private static let autoSaves: [Deed.Choice] = [("公众号", "wechat"), ("收件箱里的推文", "inbox_tweet"), ("小红书", "xhs"), ("抖音", "douyin"), ("Reddit", "reddit"),
                                                   ("YouTube", "youtube"), ("哔哩哔哩", "bili"), ("Instagram", "ins")].map { .init($0.0, "\($0.1)_auto_save") }
    private static let automatic: [Deed.Choice] = [.init("自动归类", "filing"), .init("自动识别图片文字", "pictures"), .init("自动写项目介绍", "intros"), 
                                                   .init("自动找提示词", "prompts"), .init("每日检查", "check"), .init("每月恢复演练", "drill"), .init("助手上网查找", "web")]

    static let settings = Group(name: "设置", deeds: [
        .look("看设置", "现在的设置：纸、图片质量、自动保存、自动做的几样、导出放哪", SettingsAPI.settings, keeps: ["export_folder"]),
        change("改外观", "窗口用哪种纸、多透，公众号列表怎么排；字的大小改不了",
               [Deed.Need.one("paper", "哪种纸", [.init("白", "white"), .init("米灰", "mi"), .init("淡蓝", "blue")]).maybe,
                Deed.Need.number("alpha", 75...100, "纸有多不透，100 是不透").maybe,
                Deed.Need.one("wechat_look", "公众号列表怎么排", [.init("一行一篇", "rows"), .init("大图卡片", "cards")]).maybe]) { filled, now in
            var new: [String: JSONValue] = [:]
            for word in ["paper", "wechat_look"] where filled[word] != .null { new[word] = filled[word] }
            if filled["alpha"] != .null { new["paper_alpha"] = .object([(filled.text("paper") ?? now["paper"].string
                ?? SettingsAPI.defaultPaper): filled["alpha"]]) }
            return new
        },
        change("改图片质量", "下载的图片存多清楚", [.number("image_quality", SettingsAPI.imageQualities, "多少，越大越清楚也越占地方")]) { filled, _ in
            ["image_quality": filled["image_quality"]]
        },
        change("改导出放哪", "以后导出到哪个文件夹，或者每次都问", [Deed.Need.text("folder", "文件夹完整的位置").maybe,
                                                            Deed.Need.flag("ask", "每次都问写 true", on: "每次询问", off: "不再询问").maybe]) { filled, _ in
            var new: [String: JSONValue] = [:]
            if filled["folder"] != .null { new["export_folder"] = filled["folder"] }
            if filled["ask"] != .null { new["export_ask"] = filled["ask"] }
            return new
        },
        change("开关自动保存", "在 Chrome 里一打开就存：哪个平台开还是关", [.one("source", "哪个平台", autoSaves), .flag("on", "开写 true，关写 false")]) { filled, _ in
            [filled.text("source") ?? "": filled["on"]]
        },
        change("开关自动做的事", "himind 自己做的那几样，开还是关", [.one("which", "哪一样", automatic), .flag("on", "开写 true，关写 false")]) { filled, _ in
            ["automatic": .object([filled.text("which") ?? "": filled["on"]])]
        },
        change("图片自动归类", "图片照画面自动归类，开还是关", [.flag("photo_filing", "开写 true，关写 false")]) { filled, _ in ["photo_filing": filled["photo_filing"]] },
        change("网页上的保存按钮", "普通网页右下角的保存按钮，出不出现", [.flag("web_dot", "出现写 true，不出现写 false")]) { filled, _ in ["web_dot": filled["web_dot"]] },
        Deed(name: "恢复某个网站的保存按钮", about: "在网页上关掉了保存按钮的网站，让它再出现", road: .put(SettingsAPI.settings),
             needs: [Deed.Need.text("site", "网站的域名，有哪几个看「看设置」的 web_dot_hidden").named("web_dot_restore")]),
        change("显示高级设置", "设置里「高级」那一页（导入旧推文），出不出现", [.flag("advanced", "出现写 true，不出现写 false")]) { filled, _ in ["advanced": filled["advanced"]] },
        change("改下载哪些平台", "收藏里的图片、视频以后自动下载哪几个平台的；没写的那一半不动",
               [Deed.Need.flag("on", "总开关：下载写 true，都不下写 false").maybe, .sources("images", "图片下载哪几个平台，整个换掉").maybe,
                .sources("videos", "视频下载哪几个平台，整个换掉").maybe]) { filled, now in
            var new = now["media_download"]
            for (word, field) in [("on", "enabled"), ("images", "images"),
                ("videos", "videos")] where filled[word] != .null { new = new.merged(with: .object([field: filled[word]])) }
            return ["media_download": new]
        },
        .look("占用空间", "资料库各部分占多少", SettingsAPI.storage),
        Deed(name: "重新计算占用空间", about: "占用空间重新数一遍", road: .post(SettingsAPI.storage), weight: .look),
        .look("浏览器插件", "插件连上没有、上次存下东西是什么时候", SettingsAPI.plugin),
        .look("统计", "收了多少、最近 30 天、收得最多的作者、转写翻译了多少", StatsAPI.stats),
        .look("开始使用清单", "刚开始用要做的几件事做了哪几件", StartAPI.path),
        Deed(name: "收起开始使用清单", about: "那张清单不再显示", road: .put(StartAPI.path), fixed: ["hidden": .bool(true)],
             back: { _, _ in [.init(.put(StartAPI.path), ["hidden": .bool(false)])] }),
        .look("排版样式", "公众号排版有哪几种样式、默认是哪种", TypesetStyleAPI.styles, keeps: ["default_style"]),
        Deed(name: "新建排版样式", about: "从起步的模板建一种，用默认的编辑器打开", road: .post(TypesetStyleAPI.styles), needs: [.text("name", "叫什么")]),
        Deed(name: "导入排版样式", about: "电脑上写好的一份 md 拷进来当一种样式", road: .post(TypesetStyleAPI.importing), needs: [.text("path", "文件完整的位置")]),
        Deed(name: "打开排版样式", about: "用默认的编辑器打开一种样式", road: .post(TypesetStyleAPI.open), needs: [style]),
        Deed(name: "排版样式改名", about: "一种样式换个名字", road: .post(TypesetStyleAPI.rename), needs: [style, .text("to", "改成什么")],
             back: { filled, _ in [.init(.post(TypesetStyleAPI.rename), ["name": filled["to"], "to": filled["name"]])] }),
        Deed(name: "设默认排版样式", about: "排版公众号时默认用哪种", road: .post(TypesetStyleAPI.makeDefault), needs: [style], also: [.get(TypesetStyleAPI.styles)],
             back: { _, door in [.init(.post(TypesetStyleAPI.makeDefault), ["name": try await door.get(TypesetStyleAPI.styles)["default_style"]])] }),
        Deed(name: "删除排版样式", about: "一种样式放进这台 Mac 的废纸篓", road: .post(TypesetStyleAPI.remove), needs: [style], weight: .ask("要在访达的废纸篓里才找得回来")),
    ])

    private static let style = Deed.Need.listed("name", "哪一种", .init(road: .get(TypesetStyleAPI.styles), list: "styles", value: "name"))

    /// 改几项设置：退回去就是把改以前的那几项写回去
    private static func change(_ name: String, _ about: String, _ needs: [Deed.Need],
                               _ new: @escaping @Sendable (DeedFilled, JSONValue) -> [String: JSONValue]) -> Deed {
        Deed(name: name, about: about, road: .put(SettingsAPI.settings), needs: needs, also: [.get(SettingsAPI.settings)],
             calls: { filled, door in
                 let new = new(filled, try await door.get(SettingsAPI.settings))
                 guard !new.isEmpty else { throw Rejection.badRequest("没有写要改什么") }
                 return [.init(.put(SettingsAPI.settings), new)]
             },
             back: { filled, door in
                 let now = try await door.get(SettingsAPI.settings)
                 return [.init(.put(SettingsAPI.settings), Dictionary(uniqueKeysWithValues: new(filled, now).map { key, value in
                     // 只改一格里的几项的（纸的透明度、自动做的几样），也只写回那几项
                     guard case .object(let some) = value, key != "media_download" else { return (key, now[key]) }
                     return (key, .object(Dictionary(uniqueKeysWithValues: some.keys.map { ($0, now[key][$0] == .null ? .int(100) : now[key][$0]) })))
                 }))]
             })
    }

    private static let program = Deed.Need.listed("program", "哪个程序", .init(road: .get(ModelSharingAPI.state), list: "programs")).named("remove")

    static let sharing = Group(name: "给别的程序和 AI 用", deeds: [
        .look("共享情况", "共享本地模型开没开、哪几个程序在用", ModelSharingAPI.state),
        Deed(name: "共享本地模型", about: "让这台 Mac 上别的程序用 himind 的本地模型，开还是关", road: .post(ModelSharingAPI.change), needs: [.flag("on", "开写 true，关写 false")],
             also: [.get(ModelSharingAPI.state)],
             back: { _, door in [.init(.post(ModelSharingAPI.change), ["on": try await door.get(ModelSharingAPI.state)["on"]])] }),
        Deed(name: "不让程序用了", about: "从名单里去掉一个程序，它的钥匙作废", road: .post(ModelSharingAPI.change), needs: [program], weight: .ask("它的钥匙会作废，要再用得重新添")),
        .look("给其他 AI 看的情况", "别的 AI 能不能看收藏和知识库、能不能往里存", ReadingAPI.state),
        Deed(name: "给其他 AI 看", about: "别的 AI 能不能看收藏和知识库", road: .post(ReadingAPI.change), needs: [.flag("on", "能看写 true，不能写 false")],
             also: [.get(ReadingAPI.state)], back: { _, door in [.init(.post(ReadingAPI.change), ["on": try await door.get(ReadingAPI.state)["on"]])] }),
        Deed(name: "让其他 AI 往里存", about: "别的 AI 能不能往 himind 里存", road: .post(ReadingAPI.change), needs: [.flag("saving", "能存写 true，不能写 false")],
             also: [.get(ReadingAPI.state)], back: { _, door in [.init(.post(ReadingAPI.change),
                 ["saving": try await door.get(ReadingAPI.state)["saving"]])] }),
    ])
}
