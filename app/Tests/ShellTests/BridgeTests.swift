import Foundation
import Shared
import Testing
@testable import Shell

// 桥（第 1 段第 05 张工单）：网页的请求转到后台、结果回到网页；后台推送、后台在不在、窗口在不在前台告诉网页。
// 后台用进程里的假后台（Support/FakeAgent.swift），网页换成一个收消息的数组。
@MainActor
@Suite struct BridgeTests {
    final class Inbox {
        var messages: [[String: Any]] = []
        var types: [String] { messages.compactMap { $0["type"] as? String } }
    }

    func bridge(_ agent: FakeAgent) -> (Bridge, Inbox) {
        let inbox = Inbox()
        let bridge = Bridge(client: AgentClient(port: agent.port, configuration: agent.configuration)) { inbox.messages.append($0) }
        return (bridge, inbox)
    }

    @Test("网页要列表：转给后台，后台回的原样回到网页，请求不带 Origin") func forwardsRequests() async throws {
        let agent = FakeAgent()
        agent.setItems(#"{"items":[{"id":1,"lead":"第一条"}]}"#)
        let (bridge, _) = bridge(agent)
        let reply = await bridge.forward(id: 7, method: "GET", path: "/v1/items?limit=50", body: nil)
        #expect(reply["type"] as? String == "response")
        #expect(reply["id"] as? Int == 7)
        #expect(reply["status"] as? Int == 200)
        let items = (reply["body"] as? [String: Any])?["items"] as? [[String: Any]]
        #expect(items?.first?["lead"] as? String == "第一条")
        let request = try #require(agent.requests.first)
        #expect(request.url?.absoluteString == "http://127.0.0.1:\(agent.port)/v1/items?limit=50")
        #expect(request.value(forHTTPHeaderField: "Origin") == nil)  // 防：后台当它是网页发来的拒收
    }

    @Test("只转窗口的路：插件的收件、推送、乱写的路都不转") func onlyForwardsWindowPaths() async {
        let agent = FakeAgent()
        let (bridge, _) = bridge(agent)
        for path in ["/v1/collect", "/v1/events?after=0", "/v1/items/../collect", "http://example.com/v1/items", ""] {
            let reply = await bridge.forward(id: 1, method: "POST", path: path, body: "{}")
            #expect(reply["status"] as? Int == 403, "\(path)")
        }
        #expect(agent.requests.isEmpty)  // 防：网页里混进的脚本借外框去收件、改东西
    }

    @Test("后台没开：网页拿到 status 0 和一句话，不卡住") func agentDown() async {
        let agent = FakeAgent()
        agent.setDown(true)
        let (bridge, _) = bridge(agent)
        let reply = await bridge.forward(id: 3, method: "GET", path: "/v1/items", body: nil)
        #expect(reply["status"] as? Int == 0)
        #expect((reply["body"] as? [String: Any])?["error"] as? String == "无法连接后台")
    }

    @Test("网页说准备好了才告诉它：窗口在不在前台、后台在不在；之前的不发") func waitsForReady() {
        let agent = FakeAgent()
        let (bridge, inbox) = bridge(agent)
        bridge.agent(.online(true))
        bridge.setActive(true)
        bridge.agent(.changed([1]))
        #expect(inbox.messages.isEmpty)  // 网页还没开好，发了也收不到

        bridge.receive(.ready)
        #expect(inbox.types == ["active", "agent"])
        #expect(inbox.messages[0]["active"] as? Bool == true)
        #expect(inbox.messages[1]["online"] as? Bool == true)

        bridge.agent(.changed(nil))
        bridge.agent(.changed([4, 5]))
        bridge.setActive(false)
        #expect(inbox.types == ["active", "agent", "changed", "changed", "active"])
        #expect(inbox.messages[2]["ids"] is NSNull)  // null：全部重取
        #expect(inbox.messages[3]["ids"] as? [Int64] == [4, 5])

        // 网页重新加载了：等它再说一次
        bridge.reset()
        bridge.agent(.online(false))
        #expect(inbox.messages.count == 5)
        bridge.receive(.ready)
        #expect(inbox.messages.last?["online"] as? Bool == false)
        #expect(inbox.messages.last?["approval"] == nil)
    }

    @Test("后台要用户在系统设置里允许：告诉网页，网页重新加载了再说一遍；连上了不再带着（待定 07）") func approval() {
        let agent = FakeAgent()
        let (bridge, inbox) = bridge(agent)
        bridge.receive(.ready)
        bridge.agent(.approval)
        #expect(inbox.messages.last?["online"] as? Bool == false)
        #expect(inbox.messages.last?["approval"] as? Bool == true)

        bridge.reset()
        bridge.receive(.ready)
        #expect(inbox.messages.last?["approval"] as? Bool == true, "防：网页重新加载后只说「后台没开」，用户不知道去哪里允许")

        bridge.agent(.online(true))
        #expect(inbox.messages.last?["online"] as? Bool == true)
        #expect(inbox.messages.last?["approval"] == nil)
        bridge.reset()
        bridge.receive(.ready)
        #expect(inbox.messages.last?["approval"] == nil, "防：允许了、连上了，重新加载后还说要允许")
    }

    @Test("后台卡住不回话（待定 33）：告诉网页正在重启；重开的那几秒连不上也还说正在重启；连上了不再带着") func restarting() {
        let agent = FakeAgent()
        let (bridge, inbox) = bridge(agent)
        bridge.receive(.ready)
        bridge.agent(.online(true))
        bridge.stalled(true)
        #expect(inbox.messages.last?["online"] as? Bool == false)
        #expect(inbox.messages.last?["restarting"] as? Bool == true)
        bridge.agent(.online(false))
        #expect(inbox.messages.last?["restarting"] as? Bool == true, "防：后台退出重开的那几秒，提示从「正在重启」跳成「后台没开」")
        bridge.reset()
        bridge.receive(.ready)
        #expect(inbox.messages.last?["restarting"] as? Bool == true, "防：网页重新加载后不知道正在重启")
        bridge.agent(.online(true))
        #expect(inbox.messages.last?["online"] as? Bool == true)
        #expect(inbox.messages.last?["restarting"] == nil)
        bridge.agent(.online(false))
        #expect(inbox.messages.last?["restarting"] == nil, "防：重启过一回以后，后台真没开也一直说正在重启")
        bridge.stalled(true)
        bridge.stalled(false)
        #expect(inbox.messages.last?["online"] as? Bool == false, "防：推送断着，卡住的说法一撤就说连上了")
        #expect(inbox.messages.last?["restarting"] == nil, "防：后台起不来，一直写正在重新启动，不说后台没开")
        bridge.agent(.online(true))
        bridge.stalled(true)
        bridge.stalled(false)
        #expect(inbox.messages.last?["online"] as? Bool == true, "防：没重开、自己缓过来了，网页的提示一直挂着、列表不重取")
    }

    @Test("网页重新加载后，旧网页还在路上的请求的回话不交给新网页") func dropsRepliesAcrossReloads() async throws {
        let agent = FakeAgent()
        let (bridge, inbox) = bridge(agent)
        bridge.receive(.ready)
        bridge.receive(.request(id: 1, method: "GET", path: "/v1/items?limit=50", body: nil))
        bridge.reset()  // 回话还没回来，网页就重新加载了
        bridge.receive(.ready)
        bridge.receive(.request(id: 1, method: "GET", path: "/v1/items?limit=1", body: nil))
        for _ in Patience() { guard !inbox.types.contains("response") else { break }; try await Task.sleep(for: .milliseconds(20)) }
        try await Task.sleep(for: .milliseconds(100))
        // 防：新网页的编号又从 1 排起，旧请求的回话被当成新请求的
        #expect(inbox.types.filter { $0 == "response" }.count == 1)
        #expect(agent.requests.count == 2)
    }

    @Test("设置页的几条也转：改设置的正文原样带过去") func forwardsSettings() async throws {
        let agent = FakeAgent()
        let (bridge, _) = bridge(agent)
        _ = await bridge.forward(id: 1, method: "PUT", path: SettingsAPI.settings, body: #"{"image_quality":90}"#)
        let request = try #require(agent.requests.first)
        #expect(request.httpMethod == "PUT")
        #expect(request.url?.path == SettingsAPI.settings)
        #expect(request.value(forHTTPHeaderField: "Origin") == nil)
    }

    @Test("在访达中显示：问后台资料库在哪，文件夹在才开访达；不在、后台没开都回原因") func revealsLibrary() async throws {
        let agent = FakeAgent()
        var shown: [URL] = []
        let bridge = Bridge(client: AgentClient(port: agent.port, configuration: agent.configuration), reveal: { shown.append($0) }) { _ in }
        let folder = FileManager.default.temporaryDirectory.appending(path: "himind-reveal-\(UUID().uuidString)", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let path = String(decoding: try JSONSerialization.data(withJSONObject: ["path": folder.path]), as: UTF8.self)
        agent.setLibrary(path)

        let ok = await bridge.show(id: 4, .library)
        #expect(ok["id"] as? Int == 4 && ok["status"] as? Int == 200)
        #expect(shown.map(\.path) == [folder.path])

        // 防：资料库被挪走了还说「打开了」
        agent.setLibrary(#"{"path":"/没有这个文件夹/himind"}"#)
        let gone = await bridge.show(id: 5, .library)
        #expect(gone["status"] as? Int == 404)
        #expect(((gone["body"] as? [String: Any])?["error"] as? String)?.hasPrefix("资料库文件夹不存在") == true)
        agent.setDown(true)
        #expect(await bridge.show(id: 6, .library)["status"] as? Int == 0)
        #expect(shown.count == 1)
    }

    @Test("在访达中显示一条收藏（公众号这条线第 21 张）：问后台 内容.md 在哪，文件在才选中它；挪走了、只存了链接、后台没开都回原因")
    func revealsItem() async throws {
        #expect(BridgeMessage.parse(["type": "reveal", "id": 3, "what": "item", "item": 7]) == .reveal(id: 3, what: .item(7)))
        for bad: Any in [0, -1, "7", "/Users"] {
            #expect(BridgeMessage.parse(["type": "reveal", "id": 3, "what": "item", "item": bad]) == nil, "防：网页叫外框开编出来的东西")
        }
        #expect(BridgeMessage.parse(["type": "reveal", "id": 3, "what": "item", "path": "/Users"]) == nil, "防：网页直接给路径叫外框开")
        let agent = FakeAgent()
        var shown: [URL] = []
        let bridge = Bridge(client: AgentClient(port: agent.port, configuration: agent.configuration), reveal: { shown.append($0) }) { _ in }
        let folder = FileManager.default.temporaryDirectory.appending(path: "himind-reveal-item-\(UUID().uuidString)", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let file = folder.appending(path: "内容.md")
        try Data("# 标题".utf8).write(to: file)
        agent.setContentPath(7, file.path)

        let ok = await bridge.show(id: 3, .item(7))
        #expect(ok["id"] as? Int == 3 && ok["status"] as? Int == 200)
        #expect(shown.map(\.path) == [file.path], "选中的是这一条的 内容.md")

        let error = { (reply: [String: Any]) in (reply["body"] as? [String: Any])?["error"] as? String }
        try FileManager.default.removeItem(at: file)
        let moved = await bridge.show(id: 4, .item(7))
        #expect(moved["status"] as? Int == 404 && error(moved) == "找不到这一条的文件，可能已被移动或删除", "防：文件挪走了还说打开了")
        agent.setContentPath(7, nil)
        let none = await bridge.show(id: 5, .item(7))
        #expect(none["status"] as? Int == 404 && error(none) == "找不到这一条的文件，可能已被移动或删除", "只存了链接的没有 内容.md")
        agent.setDown(true)
        let down = await bridge.show(id: 6, .item(7))
        #expect(down["status"] as? Int == 0 && error(down) == "无法连接后台")
        #expect(shown.count == 1)
    }

    @Test("网页只能叫外框显示资料库：别的、乱写的不认") func revealOnlyKnownThings() {
        #expect(BridgeMessage.parse(["type": "reveal", "id": 1, "what": "library"]) == .reveal(id: 1, what: .library))
        #expect(BridgeMessage.parse(["type": "reveal", "id": 1, "what": "/Users"]) == nil)
        #expect(BridgeMessage.parse(["type": "reveal", "what": "library"]) == nil)
    }

    @Test("用浏览器打开：只开网上的地址，交给浏览器以后不回话") func opensOnlyWebLinks() {
        #expect(BridgeMessage.parse(["type": "open", "url": "https://x.com/a/status/1"]) == .open(URL(string: "https://x.com/a/status/1")!))
        #expect(BridgeMessage.parse(["type": "open", "url": "HTTP://example.com"]) != nil)
        // 防：网页里混进来的脚本借外框打开本机文件、别的应用（file:、javascript:、自己的 himind:、没有网站的）
        for bad in ["file:///etc/passwd", "javascript:alert(1)", "himind://files/item/1/1.webp", "mailto:a@b.c", "https://", "x.com/a", ""] {
            #expect(BridgeMessage.parse(["type": "open", "url": bad]) == nil, "\(bad)")
        }
        #expect(BridgeMessage.parse(["type": "open"]) == nil)
        var opened: [URL] = []
        let bridge = Bridge(client: AgentClient(port: 1, configuration: .ephemeral), open: { opened.append($0) }) { _ in Issue.record("打开链接不该回话") }
        bridge.receive(.open(URL(string: "https://x.com/a/status/1")!))
        #expect(opened == [URL(string: "https://x.com/a/status/1")!])
    }

    @Test("用 Chrome 打开（公众号这条线第 09 张）：只认网上的地址，不用默认浏览器；开好了回 200，没装 Chrome 回 409 和原因") func opensInChrome() async throws {
        let link = URL(string: "https://mp.weixin.qq.com/s/AbCdEf_GhIjKlMnOpQrStU")!
        #expect(BridgeMessage.parse(["type": "chrome", "id": 1, "url": link.absoluteString]) == .chrome(id: 1, url: link))
        // 防：网页里混进来的脚本借 Chrome 打开本机文件、别的应用；带着编号的回一句原因，网页不会一直等着
        for bad in ["file:///etc/passwd", "javascript:alert(1)", "himind://files/item/1/1.webp", "https://", "x.com/a", ""] {
            #expect(BridgeMessage.parse(["type": "chrome", "id": 2, "url": bad]) == .refused(id: 2, reason: "只能用 Chrome 打开网上的链接"), "\(bad)")
        }
        #expect(BridgeMessage.parse(["type": "chrome", "url": link.absoluteString]) == nil, "没带编号的没法回话，不理")
        var opened: [URL] = [], problem: String?, replies: [[String: Any]] = []
        let bridge = Bridge(client: AgentClient(port: 1, configuration: .ephemeral), open: { _ in Issue.record("不该交给默认浏览器") },
                            chrome: { opened.append($0); return problem }) { replies.append($0) }
        bridge.receive(.chrome(id: 3, url: link))
        try await waitFor { replies.count == 1 }
        #expect(opened == [link])
        #expect(replies.first?["id"] as? Int == 3 && replies.first?["status"] as? Int == 200)
        problem = ChromeOpener.missing
        bridge.receive(.chrome(id: 4, url: link))
        try await waitFor { replies.count == 2 }
        #expect(replies.last?["status"] as? Int == 409 && (replies.last?["body"] as? [String: Any])?["error"] as? String == ChromeOpener.missing)
        // 真的找 Chrome 那一段：给一个没装的应用编号，不去开、回「没找到」
        #expect(await ChromeOpener.open(link, bundleID: "com.example.himind-checks.not-installed") == ChromeOpener.missing)
    }

    @Test("放进剪贴板（第 17 张工单）：读得懂一段字，交给剪贴板以后不回话；空的、太长的、不是字的不理") func copiesText() {
        #expect(BridgeMessage.parse(["type": "copy", "text": "/Users/me/himind资料库/收藏/X/@a/内容.md"]) == .copy("/Users/me/himind资料库/收藏/X/@a/内容.md"))
        // 防：网页写错了，一下子往剪贴板里塞几百兆，或者把原来剪贴板里的换成空的
        for bad: Any in ["", String(repeating: "字", count: BridgeMessage.maxCopy + 1), 7, NSNull()] {
            #expect(BridgeMessage.parse(["type": "copy", "text": bad]) == nil, "\(bad)")
        }
        #expect(BridgeMessage.parse(["type": "copy"]) == nil)
        var copied: [String] = []
        let bridge = Bridge(client: AgentClient(port: 1, configuration: .ephemeral), copy: { copied.append($0) }) { _ in Issue.record("放进剪贴板不该回话") }
        bridge.receive(.copy("两行\n字"))
        #expect(copied == ["两行\n字"])
    }

    @Test("选文件夹（第 27 张工单）、选旧推文数据库（第 35 张）、选 HiGitHub 的导出（GitHub这条线第 06 张）、选封面图：只认这几样；回选的完整路径，点了取消回 null；--pick-folder 不弹面板") func picksFolder() async throws {
        #expect(BridgeMessage.parse(["type": "pick", "id": 3, "what": "folder"]) == .pick(id: 3, what: .folder))
        #expect(BridgeMessage.parse(["type": "pick", "id": 3, "what": "tweet-database"]) == .pick(id: 3, what: .tweetDatabase))
        #expect(BridgeMessage.parse(["type": "pick", "id": 3, "what": "higithub-export"]) == .pick(id: 3, what: .higithubExport))
        #expect(!BridgeMessage.Pick.higithubExport.isFolder)
        #expect(BridgeMessage.parse(["type": "pick", "id": 3, "what": "cover-image"]) == .pick(id: 3, what: .coverImage))
        #expect(BridgeMessage.parse(["type": "pick", "id": 3, "what": "export"]) == nil, "导出到哪走 place（下载与导出「导出放哪」）")
        // 防：网页借这条路让外框去选别的（随便什么文件、要读的东西）
        for bad: Any in ["file", "", 7] { #expect(BridgeMessage.parse(["type": "pick", "id": 3, "what": bad]) == nil, "\(bad)") }
        #expect(BridgeMessage.parse(["type": "pick", "what": "folder"]) == nil)
        var replies: [[String: Any]] = []
        var asked: [BridgeMessage.Pick] = []
        var answer: URL? = URL(filePath: "/Volumes/T7 盘/备份", directoryHint: .isDirectory)
        let bridge = Bridge(client: AgentClient(port: 1, configuration: .ephemeral), pick: { asked.append($0); return answer }) { replies.append($0) }
        bridge.receive(.pick(id: 3, what: .folder))
        try await waitFor { replies.count == 1 }
        #expect(replies[0]["id"] as? Int == 3 && replies[0]["status"] as? Int == 200)
        #expect((replies[0]["body"] as? [String: Any])?["path"] as? String == "/Volumes/T7 盘/备份", "路径原样，不转义空格和中文")
        answer = nil
        bridge.receive(.pick(id: 4, what: .folder))
        try await waitFor { replies.count == 2 }
        #expect((replies[1]["body"] as? [String: Any])?["path"] is NSNull, "点了取消")
        answer = URL(filePath: "/Users/someone/旧 服务/twitter.db")
        bridge.receive(.pick(id: 5, what: .tweetDatabase))
        try await waitFor { replies.count == 3 }
        #expect((replies[2]["body"] as? [String: Any])?["path"] as? String == "/Users/someone/旧 服务/twitter.db")
        #expect(asked == [.folder, .folder, .tweetDatabase], "网页要选什么就弹哪一种")
        #expect(try ShellOptions(arguments: ["--pick-folder", "/tmp/备份到这"]).pickFolder?.path == "/tmp/备份到这")
        #expect(throws: ShellOptions.BadArgument.self) { try ShellOptions(arguments: ["--pick-folder", "相对/路径"]) }
    }

    @Test("导出好的在访达里显示（媒体下载第 04 张）：只认这次 place 给过的导出文件夹里面的；没给过的、「..」绕出去的、不在了的都不开") func revealsExported() async throws {
        #expect(BridgeMessage.parse(["type": "reveal", "id": 2, "what": "exported", "path": "/a/b"]) == .reveal(id: 2, what: .exported("/a/b")))
        #expect(BridgeMessage.parse(["type": "reveal", "id": 2, "what": "exported", "path": "a/b"]) == nil)
        let root = FileManager.default.temporaryDirectory.appending(path: "himind-export-reveal-\(UUID().uuidString)", directoryHint: .isDirectory)
        let item = root.appending(path: "导出 的", directoryHint: .isDirectory).appending(path: "一条 2", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: item, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let chosen = root.appending(path: "导出 的", directoryHint: .isDirectory)
        var revealed: [String] = []
        var replies: [[String: Any]] = []
        let bridge = Bridge(client: AgentClient(port: 1, configuration: .ephemeral), reveal: { revealed.append($0.path(percentEncoded: false)) },
                            pickExport: { _, _ in chosen }) { replies.append($0) }
        let itemPath = Bridge.folderPath(item)
        #expect(await bridge.show(id: 1, .exported(itemPath))["status"] as? Int == 404, "还没选过导出文件夹")
        bridge.receive(.place(id: 2, how: .init(purpose: .items, ask: true, folder: "")))
        try await waitFor { replies.count == 1 }
        #expect((replies[0]["body"] as? [String: Any])?["path"] as? String == Bridge.folderPath(chosen), "导出文件夹的路径不带最后的 /")
        #expect(await bridge.show(id: 3, .exported(itemPath))["status"] as? Int == 200)
        #expect(revealed.map { $0.hasSuffix("/") ? String($0.dropLast()) : $0 } == [itemPath])
        #expect(await bridge.show(id: 4, .exported(Bridge.folderPath(root)))["status"] as? Int == 404, "选的文件夹外面的不开")
        #expect(await bridge.show(id: 5, .exported(Bridge.folderPath(chosen) + "/../..")) ["status"] as? Int == 404, "不认 .. 绕出去")
        #expect(await bridge.show(id: 6, .exported(Bridge.folderPath(chosen) + "/没有这条"))["status"] as? Int == 404, "不在了")
        // 后台回的路径是 /private/var/… 这种写法、面板给的是 /var/…：认得是同一个
        #expect(await bridge.show(id: 7, .exported("/private" + itemPath))["status"] as? Int == 200, "符号链接两头的写法都认")
        #expect(revealed.count == 2)
    }

    @Test("导出放哪（下载与导出）：不问的照设置里的文件夹，找不到了退回「下载」并说一声；问的从上次的打开，点了取消回 null；设置里「其他…」一定问") func placesExports() async throws {
        #expect(BridgeMessage.parse(["type": "place", "id": 2, "for": "files", "ask": false, "folder": ""])
                == .place(id: 2, how: .init(purpose: .files, ask: false, folder: "")))
        let bad: [[String: Any]] = [["for": "other", "ask": false, "folder": ""], ["for": "files", "folder": ""], ["for": "files", "ask": false],
                                    ["for": "files", "ask": false, "folder": "相对/路径"], ["for": "files", "ask": "no", "folder": ""]]
        for one in bad { #expect(BridgeMessage.parse(one.merging(["type": "place", "id": 2]) { old, _ in old }) == nil, "\(one)") }
        let root = FileManager.default.temporaryDirectory.appending(path: "himind-place-\(UUID().uuidString)", directoryHint: .isDirectory)
        let home = root.appending(path: "下载", directoryHint: .isDirectory)
        let mine = root.appending(path: "我的 导出", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: mine, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }
        var asked: [String] = []
        var answer: URL? = root.appending(path: "面板选的", directoryHint: .isDirectory)
        var replies: [[String: Any]] = []
        let bridge = Bridge(client: AgentClient(port: 1, configuration: .ephemeral), saver: ImageSaver(folder: home), pickExport: { purpose, from in
            asked.append("\(purpose.rawValue) \(Bridge.folderPath(from))")
            return answer
        }) { replies.append($0) }
        func place(_ how: BridgeMessage.Place) async throws -> [String: Any] {
            bridge.receive(.place(id: replies.count + 1, how: how))
            let count = replies.count
            try await waitFor { replies.count == count + 1 }
            return try #require(replies.last?["body"] as? [String: Any])
        }
        let gone = "/Volumes/拔掉的盘/导出"
        var got = try await place(.init(purpose: .files, ask: false, folder: Bridge.folderPath(mine)))
        #expect(got["path"] as? String == Bridge.folderPath(mine) && got["downloads"] as? Bool == false && got["fell_back"] as? Bool == false)
        got = try await place(.init(purpose: .items, ask: false, folder: ""))
        #expect(got["path"] as? String == Bridge.folderPath(home) && got["downloads"] as? Bool == true && got["fell_back"] as? Bool == false)
        #expect(FileManager.default.fileExists(atPath: home.path(percentEncoded: false)), "「下载」没有就建上：整条导出时后台往里写")
        // 防：移动硬盘拔了，导出时说找不到、导不出来
        got = try await place(.init(purpose: .files, ask: false, folder: gone))
        #expect(got["path"] as? String == Bridge.folderPath(home) && got["downloads"] as? Bool == true && got["fell_back"] as? Bool == true)
        #expect(asked.isEmpty, "不问的不弹面板")
        // 每次询问：面板从上次选的打开；上次的找不到了从「下载」打开
        got = try await place(.init(purpose: .items, ask: true, folder: Bridge.folderPath(mine)))
        #expect(got["path"] as? String == Bridge.folderPath(answer!) && got["downloads"] as? Bool == false && got["fell_back"] as? Bool == false)
        got = try await place(.init(purpose: .files, ask: true, folder: gone))
        #expect(got["fell_back"] as? Bool == false, "自己选的不算退回")
        answer = nil
        got = try await place(.init(purpose: .setting, ask: false, folder: ""))
        #expect(got["path"] is NSNull, "点了取消")
        #expect(asked == ["items \(Bridge.folderPath(mine))", "files \(Bridge.folderPath(home))", "setting \(Bridge.folderPath(home))"])
    }

    @Test("外框重开过（没记着选过哪个）：后台在导、刚导完的那批导到哪也认，别的照样不开") func revealsAfterRelaunch() async throws {
        let root = FileManager.default.temporaryDirectory.appending(path: "himind-export-relaunch-\(UUID().uuidString)", directoryHint: .isDirectory)
        let chosen = root.appending(path: "导出", directoryHint: .isDirectory)
        let item = chosen.appending(path: "一条", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: item, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let agent = FakeAgent()
        var revealed: [URL] = []
        let bridge = Bridge(client: AgentClient(port: agent.port, configuration: agent.configuration), reveal: { revealed.append($0) }) { _ in }
        #expect(await bridge.show(id: 1, .exported(Bridge.folderPath(item)))["status"] as? Int == 404, "后台没在导：不认")
        let folder = Bridge.folderPath(chosen).replacingOccurrences(of: "\"", with: "\\\"")
        agent.setExports(#"{"phase":"done","format":"html","folder":"\#(folder)","total":1,"done":1,"missing":0,"saved":[],"failures":[]}"#)
        #expect(await bridge.show(id: 2, .exported(Bridge.folderPath(item)))["status"] as? Int == 200)
        #expect(revealed.count == 1)
        #expect(await bridge.show(id: 3, .exported(Bridge.folderPath(root)))["status"] as? Int == 404, "那批导出文件夹外面的照样不开")
    }

    private func waitFor(_ done: () -> Bool) async throws {
        for _ in Patience() { guard !done() else { break }; try await Task.sleep(for: .milliseconds(10)) }
        try #require(done(), "\(Patience.ranOut)")
    }
}

// 后台的客户端自己也只连本机的后台：桥万一漏了，这里再拦一道
@Suite struct AgentClientTests {
    @Test("等推送时连后台的超时比后台的等待长") func timeoutOutlastsHold() {
        // 防：有人把后台等推送调长，外框先超时，每 20 秒报一次后台没开
        #expect(AgentClient.network.timeoutIntervalForRequest >= WindowAPI.holdSeconds + 5)
    }

    @Test("写成整个网址、不以 / 开头的不连") func refusesOtherHosts() async {
        let agent = FakeAgent()
        let client = AgentClient(port: agent.port, configuration: agent.configuration)
        for path in ["http://example.com/v1/items", "//example.com/v1/items", "v1/items"] {
            await #expect(throws: AgentClient.Unreachable.self, "\(path)") { try await client.send("GET", path) }
        }
        #expect(agent.requests.isEmpty)
    }

    @MainActor @Test("用默认程序打开：路径问后台，拿到才开；后台说不在了照原话回、什么也不开")
    func openOriginal() async throws {
        let agent = FakeAgent()
        var opened: [String] = []
        var replies: [[String: Any]] = []
        let bridge = Bridge(client: AgentClient(port: agent.port, configuration: agent.configuration), reveal: { _ in },
                            open: { opened.append($0.path) }) { replies.append($0) }
        agent.setOriginalFile(200, #"{"path":"/库/收藏/视频/a/老录像.avi"}"#)
        var reply = await bridge.openOriginal(id: 1, 7)
        #expect(reply["status"] as? Int == 200 && opened == ["/库/收藏/视频/a/老录像.avi"])
        agent.setOriginalFile(404, #"{"error":"资料库中的原文件已丢失"}"#)
        reply = await bridge.openOriginal(id: 2, 7)
        #expect(reply["status"] as? Int == 404 && (reply["body"] as? [String: Any])?["error"] as? String == "资料库中的原文件已丢失")
        #expect(opened.count == 1)
    }

    @MainActor @Test("在访达中显示一条电脑上的文件：选中原件本身；别的收藏、原件丢了的照旧选中 内容.md")
    func revealsTheOriginal() async throws {
        let root = FileManager.default.temporaryDirectory.appending(path: "himind-reveal-original-\(UUID().uuidString)", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let text = root.appending(path: "内容.md")
        try Data("说明".utf8).write(to: text)
        let agent = FakeAgent()
        var revealed: [String] = []
        let bridge = Bridge(client: AgentClient(port: agent.port, configuration: agent.configuration),
                            reveal: { revealed.append($0.path(percentEncoded: false)) }) { _ in }
        agent.setContentPath(7, text.path(percentEncoded: false))
        agent.setOriginalFile(200, #"{"path":"/库/收藏/文件/a/报告.pdf"}"#)
        #expect(await bridge.showItem(id: 1, 7)["status"] as? Int == 200)
        agent.setOriginalFile(404, #"{"error":"资料库中的原文件已丢失"}"#)
        #expect(await bridge.showItem(id: 2, 7)["status"] as? Int == 200)
        #expect(revealed == ["/库/收藏/文件/a/报告.pdf", text.path(percentEncoded: false)])
    }
}
