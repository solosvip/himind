import Foundation
import Shared

// 下载、导出、转写、翻译。
extension Deeds {
    private static let kinds = [Deed.Need.sources("images", "哪几个平台的图片").maybe, .sources("videos", "哪几个平台的视频").maybe]
    private static let tools = Deed.Need.flag("tools", "视频下载工具（约 80 MB）还没下过、他答应先下的写 true", on: "", off: "").maybe

    static let media = Group(name: "下载和导出", deeds: [
        .look("下载情况", "图片下载还有几张在排、几张没下成、为什么", SettingsAPI.downloads),
        Deed(name: "重试下载", about: "没下成的图片都再试一次", road: .post(SettingsAPI.retry)),
        .look("图片视频下好没有", "这几条的图片、视频下好了几个", .post(MediaAPI.state), [.items("哪几条")]),
        Deed(name: "下载图片和视频", about: "把这几条的图片、视频下载到电脑上", road: .post(MediaAPI.download), needs: [.items("哪几条"), tools]),
        Deed(name: "删除已下载的", about: "把这几条已经下载的图片、视频删掉，改回从原网站看", road: .post(MediaAPI.remove), needs: [.items("哪几条")],
             weight: .ask("原网站没有了的就找不回来了")),
        Deed(name: "换视频清晰度", about: "把一条收藏里的视频换成另一档重新下载", road: .post(VideoAPI.download),
             needs: [.item("哪一条"), .number("lines", 144...4320, "几 p，像 1080")], also: [.get(MediaDetail.path)],
             calls: { filled, door in [.init(.post(VideoAPI.download),
                 ["id": filled["id"], "file": try await film(filled, door), "lines": filled["lines"]])] }),
        .look("补下载情况", "以前没下的图片、视频补到哪了、还差多少", BackfillAPI.state),
        .look("补下载要多久", "补这几个平台的要下多少、多大、多久", .post(BackfillAPI.plan), kinds),
        Deed(name: "补下载", about: "把以前没下的图片、视频慢慢补下来", road: .post(BackfillAPI.start), needs: kinds, weight: .ask("要下很久，也占硬盘")),
        Deed(name: "暂停补下载", about: "补下载先停下，或者接着下", road: .post(BackfillAPI.pause), needs: [.flag("paused", "暂停写 true，接着写 false", on: "", off: "接着下")]),
        .look("下好的占多大", "这几个平台已经下载的图片、视频占多少", .post(BackfillAPI.local), kinds),
        Deed(name: "删除整个平台已下载的", about: "把这几个平台已经下载的图片或者视频都删掉，改回从原网站看", road: .post(BackfillAPI.remove), needs: kinds,
             weight: .ask("原网站没有了的就找不回来了")),
        Deed(name: "导出", about: "把收藏导出成文件，放进一个文件夹", road: .post(ExportAPI.start),
             needs: [.items("导哪几条"), .one("format", "导成什么", [.init("Markdown", "markdown"), .init("HTML", "html"), .init("图片和视频", "media")]),
                     .text("folder", "导到哪个文件夹：桌面、下载、文稿，或者完整的位置；他没说就不写，照设置里的").maybe, tools],
             also: [.get(SettingsAPI.settings)],
             calls: { filled, door in
                 var body = ["ids": filled["ids"], "format": filled["format"], "folder": .string(try await folder(filled.text("folder"), door))]
                 if filled.on("tools") { body["tools"] = .bool(true) }
                 return [.init(.post(ExportAPI.start), body)]
             }, most: nil),
        .look("导出进度", "导出到第几条了、有没有没导成的", ExportAPI.state, keeps: ["folder"]),
        Deed(name: "取消导出", about: "正在导的停下，导好的留着", road: .post(ExportAPI.cancel)),
        .look("视频下载工具", "下载 YouTube、哔哩哔哩视频用的工具下好没有、是哪一版", YouTubeToolsAPI.status),
        Deed(name: "下载视频下载工具", about: "下载或者更新它", road: .post(YouTubeToolsAPI.status),
             needs: [.one("action", "下载还是更新", [.init("下载", "download"), .init("更新", "update")])]),
    ])

    static let words = Group(name: "转写和翻译", deeds: [
        Deed(name: "转写视频", about: "把这几条里的视频转成文字", road: .post(TranscribeAPI.startMany), needs: [.items("哪几条"), tools], also: [.get(TranscribeAPI.settings)],
             asks: { filled, door in
                 guard filled.count > many, try await door.get(TranscribeAPI.settings)["engine"].string == "online" else { return nil }
                 return "网上的语音识别服务按时长收费"
             }),
        Deed(name: "校对文字稿", about: "视频转好的文字加上标点、分段、改错字", road: .post(TranscribeAPI.tidy), needs: [.item("哪一条")], also: [.get(MediaDetail.path)],
             calls: { filled, door in [.init(.post(TranscribeAPI.tidy), ["id": filled["id"], "file": try await film(filled, door)])] }),
        Deed(name: "翻译文字稿", about: "视频转好的外文文字翻成中文", road: .post(TranslateAPI.transcript), needs: [.item("哪一条")], also: [.get(MediaDetail.path)],
             calls: { filled, door in [.init(.post(TranslateAPI.transcript), ["id": filled["id"], "file": try await film(filled, door)])] }),
        Deed(name: "翻译收藏", about: "把外文的收藏翻成中文", road: .post(TranslateAPI.path), needs: [Deed.Need.items("哪几条").named("id").each],
             fixed: ["part": .string("main")], asks: over(many, paid)),
        Deed(name: "翻译提示词", about: "把外文的提示词翻成中文", road: .post(PromptAPI.translate),
             needs: [Deed.Need(word: "ids", kind: .prompts(), note: "哪几条提示词").named("id").each], asks: over(many, paid)),
        .look("看图片文字", "这一条的图里写着什么、认过没有", PictureAPI.pictures, [.item("哪一条")]),
        Deed(name: "识别图片文字", about: "把这几条收藏里图上的字认出来，写进收藏；认过的跳过", road: .post(PictureAPI.read),
             needs: [.items("哪几条"), Deed.Need.flag("again", "认过的也重新认写 true", on: "重新识别", off: "").maybe],
             also: [.get(PictureAPI.pictures), .get(AIModelAPI.models)],
             asks: { filled, door in
                 guard filled.count > many, try await ![AIModelAPI.macPictures, AIModelAPI.localPictures]
                     .contains(door.get(AIModelAPI.models)["uses"][AIModelAPI.Feature.readPictures.rawValue].string ?? "") else { return nil }
                 return "一共 \(filled.count) 条，\(paid)"
             }, calls: reading),
        .look("自动翻译情况", "开没开、还有几条在排、停在哪、以前存的有几条没翻", TranslateAPI.auto),
        Deed(name: "自动翻译", about: "新存的外文要不要自动翻", road: .post(TranslateAPI.auto), needs: [.flag("on", "开写 true，关写 false")], also: [.get(TranslateAPI.auto)],
             calls: { filled, _ in [turned(filled.on("on"))] }, back: { _, door in [turned(try await door.get(TranslateAPI.auto)["on"] == .bool(true))] }),
        Deed(name: "重试翻译", about: "没翻成的、停住的再来", road: .post(TranslateAPI.auto), fixed: ["action": .string("retry")]),
        Deed(name: "补翻以前的", about: "把以前存的外文也都翻了", road: .post(TranslateAPI.auto), fixed: ["action": .string("fill")], weight: .ask(paid)),
        Deed(name: "停下补翻", about: "补翻以前的停下，新存的照旧翻", road: .post(TranslateAPI.auto), fixed: ["action": .string("stop")]),
        .look("转写设置", "用什么转、什么时候转、转完校对不校对、翻不翻", TranscribeAPI.settings),
        Deed(name: "改转写设置", about: "用什么转、什么时候转、转完要不要校对和翻译", road: .post(TranscribeAPI.settings),
             needs: [Deed.Need.one("engine", "用什么转", [.init("网上的服务", "online"), .init("本机", "local")]).maybe,
                     Deed.Need.one("when", "什么时候转", [.init("我点了才转", "manual"), .init("视频下好就转", "downloaded")]).maybe,
                     Deed.Need.flag("tidy", "转完校对", on: "转完校对", off: "转完不校对").maybe,
                     Deed.Need.flag("translate", "外文的转完翻成中文", on: "转完翻译", off: "转完不翻译").maybe],
             also: [.get(TranscribeAPI.settings)],
             calls: { filled, door in [try await transcribing(filled.values, door)] }, back: { _, door in [try await transcribing([:], door)] }),
        Deed(name: "测试转写服务", about: "试一下网上的语音识别服务通不通", road: .post(TranscribeAPI.test), also: [.get(TranscribeAPI.settings)],
             calls: { _, door in
                 let now = try await door.get(TranscribeAPI.settings)
                 return [.init(.post(TranscribeAPI.test), ["url": now["url"], "model": now["model"]])]
             }),
    ])

    /// 一条一回：先看它有哪些图、认过哪几张
    private static let reading: Deed.Calls = { filled, door in
        var calls: [DeedCall] = []
        for id in filled.ids() {
            let pictures = try await door.get(PictureAPI.pictures, ["id": "\(id)"])["pictures"].array ?? []
            let files = pictures.filter { filled.on("again") || ![PictureAPI.Picture.State.done.rawValue, "reading"].contains($0["state"].string ?? "") }
                .map { $0["file"] }
            if !files.isEmpty { calls.append(.init(.post(PictureAPI.read), ["id": .int(id), "files": .array(files)])) }
        }
        guard !calls.isEmpty else { throw Rejection.badRequest("这几条里没有还没识别的图片") }
        return calls
    }

    private static func turned(_ on: Bool) -> DeedCall { .init(.post(TranslateAPI.auto), ["action": .string(on ? "on" : "off")]) }

    /// 那条路要整份交：没说到的照现在的写；密钥不写，就是不动
    private static func transcribing(_ new: [String: JSONValue], _ door: DeedDoor) async throws -> DeedCall {
        let now = try await door.get(TranscribeAPI.settings)
        let fields = ["engine", "url", "model", "when", "tidy", "translate"].map { ($0, new[$0] ?? now[$0]) }.filter { $0.1 != .null }
        return .init(.post(TranscribeAPI.settings), Dictionary(uniqueKeysWithValues: fields))
    }

    /// 这条收藏的视频文件叫什么
    private static func film(_ filled: DeedFilled, _ door: DeedDoor) async throws -> JSONValue {
        let file = try await door.get(MediaDetail.path, ["id": "\(filled["id"].int ?? 0)"])["file"]
        guard file.string != nil else { throw Rejection.badRequest("这一条没有能这样做的视频") }
        return file
    }

    /// 「桌面」「下载」认成这台 Mac 上的文件夹；没说的照设置里的
    private static func folder(_ said: String?, _ door: DeedDoor) async throws -> String {
        let home = FileManager.default.homeDirectoryForCurrentUser
        let known = ["桌面": "Desktop", "下载": "Downloads", "文稿": "Documents", "文档": "Documents", "desktop": "Desktop", "downloads": "Downloads",
            "documents": "Documents"]
        if let said {
            if let name = known[said.lowercased()] { return home.appending(path: name).path }
            let path = (said as NSString).expandingTildeInPath
            guard path.hasPrefix("/") else { throw Rejection.badRequest("folder 写桌面、下载、文稿，或者完整的位置") }
            return path
        }
        let set = try await door.get(SettingsAPI.settings)["export_folder"].string ?? ""
        return set.isEmpty ? home.appending(path: "Downloads").path : set
    }
}
