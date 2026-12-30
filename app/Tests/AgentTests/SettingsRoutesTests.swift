import Foundation
import Shared
import Testing
@testable import Agent

// 设置页用的接口（第 1 段第 21 张工单，Shared 的 SettingsAPI）：像外框那样来要、来改，再看核心库、资料库里的文件对不对得上。
@Suite struct SettingsRoutesTests {
    typealias T = FakeTweets
    static let folder = "收藏/X/@tester/2026-10-22 虚构推文 100"

    @Test("图片清晰度：读出默认 80，改成 90 关掉再开还在；之后新存的图按 90 存") func imageQuality() async throws {
        let agent = try await TestAgent.start()
        let images = try FakeImageServer.start()
        defer { images.stop() }
        let first = try await agent.get(SettingsAPI.settings)
        #expect(first.status == 200)
        #expect(first.body["image_quality"].int == 80)
        #expect(first.body["image_quality_min"].int == 70)
        #expect(first.body["image_quality_max"].int == 95)
        #expect(first.body["image_ratios"].array?.count == 26)

        _ = try await agent.post("/v1/collect", T.collect(root: "100", [tweet("100", [photo(images.url("/photo/1200x800.jpg"))])]))
        await agent.downloaded()
        let changed = try await put(agent, ["image_quality": .int(90)])
        #expect(changed.status == 200)
        #expect(changed.body["image_quality"].int == 90)

        // 防：改了只记在内存里，重开后台又回到 80
        agent.stop(keepLibrary: true)
        let again = try await TestAgent.start(library: agent.library)
        defer { again.stop() }
        #expect(try await again.get(SettingsAPI.settings).body["image_quality"].int == 90)
        _ = try await again.post("/v1/collect", T.collect(root: "200", [tweet("200", [photo(images.url("/photo/1200x800.jpg"))])]))
        await again.downloaded()
        // 旧的那张还是 80、不重新压缩，新的是 90
        #expect(try again.rows("SELECT quality FROM files ORDER BY item_id") == [[.integer(80)], [.integer(90)]])
    }

    @Test("外观（第 37 张）：没选过是白纸、没调过；选纸、调不透明度，关掉再开还在；菜单栏图标那一项没有了（待定 33）") func appearance() async throws {
        let agent = try await TestAgent.start()
        let first = try await agent.get(SettingsAPI.settings).body
        #expect(first["paper"].string == "white")
        #expect(first["paper_alpha"] == .object([:]))
        #expect(first["menu_bar_icon"] == .null, "防止去掉了菜单栏图标，设置里还说着它")

        #expect(try await put(agent, ["paper": .string("mi"), "paper_alpha": .object(["mi": .int(40)])]).status == 200)
        // 再调一种纸：和记着的合在一起，米灰的 40 不丢（防：调白纸把米灰调过的值冲掉）
        let changed = try await put(agent, ["paper_alpha": .object(["white": .int(80)])])
        #expect(changed.status == 200)
        #expect(changed.body["paper"].string == "mi")
        #expect(changed.body["paper_alpha"] == .object(["mi": .int(40), "white": .int(80)]))

        agent.stop(keepLibrary: true)
        let again = try await TestAgent.start(library: agent.library)
        defer { again.stop() }
        let reopened = try await again.get(SettingsAPI.settings).body
        #expect(reopened["paper"].string == "mi")
        #expect(reopened["paper_alpha"] == .object(["mi": .int(40), "white": .int(80)]))
    }

    @Test("高级（待定第 37 张）：平常藏着；露出来以后关掉再开还露着，收回去也记着；不写这一项的改动不动它") func advanced() async throws {
        let agent = try await TestAgent.start()
        #expect(try await agent.get(SettingsAPI.settings).body["advanced"] == .bool(false))
        #expect(try await put(agent, ["advanced": .bool(true)]).body["advanced"] == .bool(true))
        // 改别的（图片清晰度）不碰它（防：存一下清晰度，「高级」那一页又藏回去了）
        #expect(try await put(agent, ["image_quality": .int(90)]).body["advanced"] == .bool(true))
        agent.stop(keepLibrary: true)
        let again = try await TestAgent.start(library: agent.library)
        #expect(try await again.get(SettingsAPI.settings).body["advanced"] == .bool(true))
        #expect(try await put(again, ["advanced": .bool(false)]).body["advanced"] == .bool(false))
        again.stop(keepLibrary: true)
        let third = try await TestAgent.start(library: agent.library)
        defer { third.stop() }
        #expect(try await third.get(SettingsAPI.settings).body["advanced"] == .bool(false))
    }

    @Test("快捷键（待定第 40 张）：没改过是空的；改了关掉再开还在；整个换掉，不是合在一起；改别的不动它") func shortcuts() async throws {
        let agent = try await TestAgent.start()
        #expect(try await agent.get(SettingsAPI.settings).body["shortcuts"] == .object([:]))
        let mine: JSONValue = .object(["star": .string("ctrl+alt+KeyG"), "find": .string("")])
        #expect(try await put(agent, ["shortcuts": mine]).body["shortcuts"] == mine)
        // 防：存一下清晰度，改过的快捷键全变回默认的
        #expect(try await put(agent, ["image_quality": .int(90)]).body["shortcuts"] == mine)
        agent.stop(keepLibrary: true)
        let again = try await TestAgent.start(library: agent.library)
        #expect(try await again.get(SettingsAPI.settings).body["shortcuts"] == mine)
        // 防：点了「全部恢复默认」，后台还留着以前改的几个
        #expect(try await put(again, ["shortcuts": .object(["read": .string("KeyH")])]).body["shortcuts"] == .object(["read": .string("KeyH")]))
        #expect(try await put(again, ["shortcuts": .object([:])]).body["shortcuts"] == .object([:]))
        again.stop()
    }

    @Test("公众号列表怎么排（2026-12-05）：默认一行一篇；改成大图关掉再开还在；改别的不动它") func wechatLook() async throws {
        let agent = try await TestAgent.start()
        #expect(try await agent.get(SettingsAPI.settings).body["wechat_look"] == .string("rows"))
        #expect(try await put(agent, ["wechat_look": .string("cards")]).body["wechat_look"] == .string("cards"))
        // 防：改纸、改图片质量把选的排法冲回列表
        #expect(try await put(agent, ["paper": .string("mi"), "image_quality": .int(90)]).body["wechat_look"] == .string("cards"))
        agent.stop(keepLibrary: true)
        let again = try await TestAgent.start(library: agent.library)
        #expect(try await again.get(SettingsAPI.settings).body["wechat_look"] == .string("cards"))
        #expect(try await put(again, ["wechat_look": .string("rows")]).body["wechat_look"] == .string("rows"))
        again.stop()
    }

    @Test("导出放哪（下载与导出）：默认导出到「下载」、不问；改了关掉再开还在；两项各改各的，改别的不动它") func exportPlace() async throws {
        let agent = try await TestAgent.start()
        let first = try await agent.get(SettingsAPI.settings).body
        #expect(first["export_ask"] == .bool(false))
        #expect(first["export_folder"] == .string(""))
        let changed = try await put(agent, ["export_folder": .string("/Volumes/移动硬盘/导出")]).body
        #expect(changed["export_folder"] == .string("/Volumes/移动硬盘/导出"))
        #expect(changed["export_ask"] == .bool(false))
        // 防：选了「每次询问」，记着的文件夹被冲掉（面板就不从上次的位置打开了）
        let asking = try await put(agent, ["export_ask": .bool(true)]).body
        #expect(asking["export_ask"] == .bool(true))
        #expect(asking["export_folder"] == .string("/Volumes/移动硬盘/导出"))
        #expect(try await put(agent, ["image_quality": .int(90)]).body["export_folder"] == .string("/Volumes/移动硬盘/导出"))
        agent.stop(keepLibrary: true)
        let again = try await TestAgent.start(library: agent.library)
        let reopened = try await again.get(SettingsAPI.settings).body
        #expect(reopened["export_ask"] == .bool(true))
        #expect(reopened["export_folder"] == .string("/Volumes/移动硬盘/导出"))
        // 防：换回「下载」写不进去（空字是「下载」）
        #expect(try await put(again, ["export_folder": .string(""), "export_ask": .bool(false)]).body["export_folder"] == .string(""))
        again.stop()
    }

    @Test("改设置写错了不改，原话说清哪里不对") func rejectsBadChanges() async throws {
        let agent = try await TestAgent.start()
        defer { agent.stop() }
        // 写成文字的正文 → 回的原话（都写成文字，省得编译器猜类型猜太久）
        let bad: KeyValuePairs<String, String> = [
            #"{"image_quality": 96}"#: "图片质量应为 70～95 的整数",
            #"{"image_quality": 85.5}"#: "图片质量应为 70～95 的整数",
            #"{"image_quality": "90"}"#: "图片质量应为 70～95 的整数",
            #"{"imageQuality": 90}"#: "不认识的设置：imageQuality",
            #"{"paper": "Mi"}"#: "纸的名字只能是小写字母、数字、连字符：Mi",
            #"{"paper": ""}"#: "纸的名字只能是小写字母、数字、连字符：",
            #"{"paper": 1}"#: "纸的名字要写成文字",
            #"{"paper_alpha": {"mi": 101}}"#: "纸的不透明度要 0～100 的整数",
            #"{"paper_alpha": {"mi": 40.5}}"#: "纸的不透明度要 0～100 的整数",
            #"{"paper_alpha": {"米灰": 40}}"#: "纸的名字只能是小写字母、数字、连字符：米灰",
            #"{"paper_alpha": 40}"#: "纸的不透明度要写成「纸的名字: 0～100 的整数」",
            #"{"menu_bar_icon": false}"#: "不认识的设置：menu_bar_icon",
            // 媒体下载第 01 张：这一样下不了的、不认识的来源勾不上；写法不对的不收。抖音能下视频、还不能下图片（抖音这条线第 03 张）
            #"{"media_download": {"enabled": true, "images": ["youtube"], "videos": []}}"#: "暂不支持下载的来源：youtube",
            #"{"media_download": {"enabled": true, "images": ["wxnote"], "videos": ["wxnote"]}}"#: "暂不支持下载的来源：wxnote",
            #"{"media_download": {"enabled": true, "images": ["douyin"], "videos": []}}"#: "暂不支持下载的来源：douyin",
            #"{"media_download": {"enabled": true, "images": ["facebook"], "videos": []}}"#: "暂不支持下载的来源：facebook",
            #"{"media_download": true}"#: #"下载媒体要写成 {"enabled": true 或 false, "images": [来源编号], "videos": [来源编号]}"#,
            #"{"media_download": {"enabled": "yes", "images": [], "videos": []}}"#: #"下载媒体要写成 {"enabled": true 或 false, "images": [来源编号], "videos": [来源编号]}"#,
            #"{"media_download": {"enabled": true, "sources": ["x"]}}"#: #"下载媒体要写成 {"enabled": true 或 false, "images": [来源编号], "videos": [来源编号]}"#,
            #"{"media_download": {"enabled": false, "images": [1], "videos": []}}"#: "下载媒体的来源要写来源编号（文字）",
            #"{"shortcuts": []}"#: "快捷键要写成「操作: 键」",
            #"{"shortcuts": {"star": 1}}"#: "快捷键要写成「操作: 键」",
            #"{"shortcuts": {"标星": "KeyG"}}"#: "快捷键要写成「操作: 键」",
            #"{"shortcuts": {"star": "⌘G"}}"#: "快捷键要写成「操作: 键」",
            // 导出放哪：文件夹要完整路径，「下载」写空字
            #"{"export_folder": "Downloads"}"#: "导出到的文件夹要写完整路径（/ 开头）",
            #"{"export_folder": "/Users/a\nb"}"#: "导出到的文件夹要写完整路径（/ 开头）",
            #"{"export_folder": null}"#: "导出到的文件夹要写完整路径（/ 开头），「下载」写空字",
            #"{"export_ask": "yes"}"#: "export_ask 要写 true 或 false",
            // 公众号列表怎么排：只有 rows、cards 两种
            #"{"wechat_look": "grid"}"#: "公众号列表只能是 rows（列表）或 cards（大图）",
            #"{"wechat_look": 1}"#: "公众号列表只能是 rows（列表）或 cards（大图）",
            // 一项不对就整个不改：图片质量对、纸不对，图片质量也不改
            #"{"image_quality": 90, "paper": "Bad"}"#: "纸的名字只能是小写字母、数字、连字符：Bad",
            "不是 JSON": "要改的设置不是合法的 JSON",
        ]
        for (text, message) in bad {
            let body = Data(text.utf8)
            let reply = try await agent.send("PUT", SettingsAPI.settings, body: body, origin: nil)
            #expect(reply.status == 400, "\(message)")
            #expect(reply.body["error"].string == message)
        }
        let after = try await agent.get(SettingsAPI.settings).body
        #expect(after["image_quality"].int == 80)
        #expect(after["paper"].string == "white")
        #expect(after["paper_alpha"] == .object([:]))
        #expect(after["media_download"] == .object(["enabled": .bool(true), "images": .array([.string("x")]), "videos": .array([.string("x")])]))
        #expect(try await agent.send("DELETE", SettingsAPI.settings, origin: nil).status == 405)
        #expect(try await agent.send("PUT", SettingsAPI.storage, origin: nil).status == 405)
    }

    @Test("只给窗口：插件、网页来读来改都拒收") func onlyForTheWindow() async throws {
        let agent = try await TestAgent.start()
        defer { agent.stop() }
        // 防：网页脚本改掉设置，或读到资料库放在哪
        for path in SettingsAPI.paths.sorted() {
            #expect(try await agent.get(path, origin: TestAgent.pluginOrigin).status == 403, "\(path)")
            #expect(try await agent.get(path, origin: "https://x.com").status == 403, "\(path)")
        }
        let reply = try await agent.send("PUT", SettingsAPI.settings, body: Data(#"{"image_quality": 90}"#.utf8))
        #expect(reply.status == 403)
        #expect(try await agent.get(SettingsAPI.settings).body["image_quality"].int == 80)
    }

    @Test("资料库在哪、各部分占多少：和 du 数的一样") func storage() async throws {
        let agent = try await TestAgent.start()
        let images = try FakeImageServer.start()
        defer { agent.stop(); images.stop() }
        _ = try await agent.post("/v1/collect", T.collect(root: "100", [tweet("100", [photo(images.url("/photo/1600x900.jpg"))])]))
        await agent.downloaded()
        try Data(count: 300_000).write(to: agent.library.appending(path: "随手放的.bin"))

        #expect(try await agent.get(SettingsAPI.library).body["path"].string == agent.library.path)
        let databaseBefore = try du(agent.library.appending(path: "数据库"))
        let reply = try await agent.get(SettingsAPI.storage)
        #expect(reply.status == 200)
        // 小的资料库等一小会儿就数完（第 1 段第 46 张）：给的是刚数的，不是「正在数」
        #expect(reply.body["measuring"] == .bool(false) && reply.body["measured_at"].string != nil, "\(reply.body)")
        let parts = Dictionary(uniqueKeysWithValues: (reply.body["parts"].array ?? []).map { ($0["name"].string ?? "", $0["bytes"].int ?? -1) })
        #expect((reply.body["parts"].array ?? []).compactMap { $0["name"].string } == ["items", "database", "cache", "models", "runtimes", "other"])
        // 防：数成文件里有几个字节（和访达「磁盘上」对不上），或漏了隐藏文件
        let items = try du(agent.library.appending(path: "收藏"))
        #expect(parts["items"] == items)
        // 数据库在后台手上，数之前、数的那一刻、数之后各长一点（待定第 198 张）：落在前后两回 du 之间就对
        let databaseAfter = try du(agent.library.appending(path: "数据库"))
        let around = min(databaseBefore, databaseAfter)...max(databaseBefore, databaseAfter)
        #expect(parts["database"].map { around.contains($0) } == true, "\(parts)，du：\(around)")
        let cache = try du(agent.library.appending(path: "缓存"))
        #expect(parts["cache"] == cache)
        let other = try du(agent.library.appending(path: "随手放的.bin"))
        #expect(parts["other"] == other)
        #expect(parts["models"] == 0)
        #expect(reply.body["total"].int == parts.values.reduce(0, +))
        #expect(parts["items"].map { $0 > 0 } == true)
    }

    #if os(macOS)
    // 只在 Mac 上：几个文件共用硬盘上同一份（克隆），Linux 的硬盘格式没有
    @Test("下库的缓存算在本地模型里，和运行环境共用的同一份只算一次（待定第 60 张；防：写成「缓存（缩略图）1.2 GB」，装一份库算两遍，已用空间虚高一大截）")
    func storageCountsClonesOnce() async throws {
        let agent = try await TestAgent.start()
        defer { agent.stop() }
        let venv = agent.library.appending(path: "运行环境/向量服务/lib"), other = agent.library.appending(path: "运行环境/语音识别/lib")
        let uv = agent.library.appending(path: "缓存/uv/archive"), thumbnails = agent.library.appending(path: "缓存/缩略图/1")
        for folder in [venv, other, uv, thumbnails] { try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true) }
        func random(_ count: Int) -> Data { Data((0..<count).map { _ in UInt8.random(in: 0...255) }) }
        let shared = uv.appending(path: "torch.dylib")
        try random(400_000).write(to: shared)
        // uv 装库时就是这样克隆的（UV_LINK_MODE=clone）：三处是硬盘上同一份
        for folder in [venv, other] { #expect(clonefile(shared.path, folder.appending(path: "torch.dylib").path, 0) == 0) }
        // 内容一样、各存各的一份：不是克隆，照算两遍
        let same = random(200_000)
        try same.write(to: venv.appending(path: "own.bin"))
        try same.write(to: other.appending(path: "own.bin"))
        try random(50_000).write(to: thumbnails.appending(path: "1.webp"))

        let reply = try await agent.get(SettingsAPI.storage)
        let parts = Dictionary(uniqueKeysWithValues: (reply.body["parts"].array ?? []).map { ($0["name"].string ?? "", $0["bytes"].int ?? -1) })
        let one = try du(shared), own = try du(venv.appending(path: "own.bin")), thumbnail = try du(thumbnails.appending(path: "1.webp"))
        #expect(parts["runtimes"] == one + own * 2, "\(parts)")
        let others = try du(agent.library.appending(path: "缓存")) - one
        #expect(parts["cache"] == others && others >= thumbnail, "缓存里不算下库的：\(parts)")
    }
    #endif

    @Test("没下成的图片：几张、什么原因；联网后重试能下好") func failedDownloads() async throws {
        let agent = try await TestAgent.start()
        let images = try FakeImageServer.start()
        defer { agent.stop(); images.stop() }
        images.failNext("/photo/300x300.jpg", times: 1)
        // 不是本机的地址，检查里一律当网断了
        let tweets = [tweet("100", [photo(images.url("/photo/300x300.jpg")), photo("https://pbs.twimg.com/media/a.jpg"),
                                    photo("https://pbs.twimg.com/media/b.jpg")])]
        _ = try await agent.post("/v1/collect", T.collect(root: "100", tweets))
        await agent.downloaded()

        let failed = try await agent.get(SettingsAPI.downloads)
        #expect(failed.status == 200)
        #expect(failed.body["failed"].int == 3)
        #expect(failed.body["waiting"].int == 0)
        #expect(failed.body["busy"] == .bool(false))
        // 张数多的原因在前
        #expect((failed.body["reasons"].array ?? []).map { [$0["reason"].string ?? "", String($0["count"].int ?? 0)] }
                == [["无法连接网络", "2"], ["下载时原网站出错（500）", "1"]])

        // 这回那边好了的下好；还连不上的照旧记着
        let retried = try await agent.send("POST", SettingsAPI.retry, body: Data("{}".utf8), origin: nil)
        #expect(retried.status == 200)
        await agent.downloaded()
        let after = try await agent.get(SettingsAPI.downloads)
        #expect(after.body["failed"].int == 2)
        #expect((after.body["reasons"].array ?? []).map { $0["reason"].string } == ["无法连接网络"])
        #expect(FileManager.default.fileExists(atPath: agent.library.appending(path: Self.folder).appending(path: "图片/1.webp").path))
        #expect(try await agent.get(SettingsAPI.retry).status == 405)
    }

    @Test("浏览器插件：没来过不写；查蓝勾算来过，存下一条两样都记；检查、命令行发的不算") func pluginStatus() async throws {
        let clock = TestClock()
        let agent = try await TestAgent.start(clock: clock)
        defer { agent.stop() }
        let never = try await agent.get(SettingsAPI.plugin)
        #expect(never.status == 200)
        #expect(never.body["seen_at"] == .null && never.body["saved_at"] == .null)

        // 不带插件 Origin 的不算（检查、命令行）
        _ = try await agent.post("/v1/collected", lookup(["1"]), origin: nil)
        #expect(try await agent.get(SettingsAPI.plugin).body["seen_at"] == .null)

        _ = try await agent.post("/v1/collected", lookup(["1"]))
        let seen = try await agent.get(SettingsAPI.plugin)
        #expect(seen.body["seen_at"].string == "2026-11-10T01:00:00Z")
        #expect(seen.body["saved_at"] == .null)

        // 插件一直来查：隔 30 秒才再记一回
        clock.advance(seconds: 10)
        _ = try await agent.post("/v1/collected", lookup(["1"]))
        #expect(try await agent.get(SettingsAPI.plugin).body["seen_at"].string == "2026-11-10T01:00:00Z")
        clock.advance(seconds: 30)
        _ = try await agent.post("/v1/collected", lookup(["1"]))
        #expect(try await agent.get(SettingsAPI.plugin).body["seen_at"].string == "2026-11-10T01:00:40Z")

        clock.advance(seconds: 5)
        _ = try await agent.post("/v1/collect", T.collect(root: "100", [T.tweet("100")]))
        let saved = try await agent.get(SettingsAPI.plugin)
        #expect(saved.body["saved_at"].string == "2026-11-10T01:00:45Z")
        #expect(saved.body["seen_at"].string == "2026-11-10T01:00:45Z")
        // 已经收过的再点一次不算「存下一条」
        clock.advance(seconds: 60)
        _ = try await agent.post("/v1/collect", T.collect(root: "100", [T.tweet("100")]))
        #expect(try await agent.get(SettingsAPI.plugin).body["saved_at"].string == "2026-11-10T01:00:45Z")
    }

    @Test("约为原图的多少：70～95 一档一个，越往高清越大，最高那档也比原图小") func imageSizes() {
        #expect(ImageSizes.ofOriginal.count == SettingsAPI.imageQualities.count)
        // 防：表里有一档比前一档小，拖滑块时「约为原图的多少」倒着走
        #expect(zip(ImageSizes.ofOriginal, ImageSizes.ofOriginal.dropFirst()).allSatisfy { $0 < $1 })
        // 防：又写回和某一档比的倍数（80 那档是 1、95 那档 2.72），用户读成比原图还大
        #expect(ImageSizes.ofOriginal.allSatisfy { $0 > 0 && $0 < 1 })
    }

    @Test("网页发的样例请求后台都读得懂（app/Tests/Samples/WindowMessages.json）") func samplesFromWeb() async throws {
        let agent = try await TestAgent.start()
        defer { agent.stop() }
        let file = URL(filePath: #filePath).deletingLastPathComponent().deletingLastPathComponent().appending(path: "Samples/WindowMessages.json")
        let samples = try JSONValue.parse(Data(contentsOf: file))["webToShell"]
        for name in ["requestSettings", "saveSettings", "retryDownloads"] {
            let sample = samples[name]
            let method = try #require(sample["method"].string, "样例里没有 \(name)")
            let reply = try await agent.send(method, try #require(sample["path"].string), body: Data((sample["body"].string ?? "").utf8), origin: nil)
            // 防：网页改了正文的写法（字段名、类型），后台不认，设置一直存不上
            #expect(reply.status == 200, "\(name)：\(reply.body)")
        }
        #expect(try await agent.get(SettingsAPI.settings).body["image_quality"].int == 90)
    }

    // MARK: - 小工具

    func put(_ agent: TestAgent, _ fields: [String: JSONValue]) async throws -> TestAgent.Reply {
        try await agent.send("PUT", SettingsAPI.settings, body: try JSONValue.object(fields).encoded(), origin: nil)
    }

    func lookup(_ ids: [String]) -> JSONValue {
        .object(["version": .int(PluginProtocol.version), "source": .string("x"), "ids": .array(ids.map(JSONValue.string))])
    }

    func tweet(_ id: String, _ media: [JSONValue]) -> JSONValue {
        T.tweet(id, conversation: "100").setting(["legacy", "extended_entities"], .object(["media": .array(media)]))
    }

    func photo(_ url: String) -> JSONValue {
        .object(["type": .string("photo"), "url": .string("https://t.co/p"), "media_url_https": .string(url)])
    }

    /// du 数的（按块算），换成字节。只数文件：Linux 上每个文件夹自己也占一块，Mac 上不占
    func du(_ url: URL) throws -> Int64 {
        let process = Process()
        process.executableURL = URL(filePath: "/bin/sh")
        process.arguments = ["-c", #"find "$1" -type f -exec du -k {} + | awk '{ all += $1 } END { print all + 0 }'"#, "du", url.path]
        let pipe = Pipe()
        process.standardOutput = pipe
        try process.run()
        process.waitUntilExit()
        let text = String(decoding: pipe.fileHandleForReading.readDataToEndOfFile(), as: UTF8.self)
        return (Int64(text.trimmingCharacters(in: .whitespacesAndNewlines)) ?? -1) * 1024
    }
}
