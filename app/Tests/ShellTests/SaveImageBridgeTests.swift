import Foundation
import Shared
import Testing
@testable import Shell

// 看大图里存原尺寸图片（第 1 段第 20 张工单）走桥的那一段：网页只能叫外框存资料库里的原图，
// 外框从后台要那张图、存进给它的文件夹、回存成的路径；「在访达中显示」只认这次存过的文件。
// 存出来的 PNG、WebP 对不对见 ImageSaverTests；在真窗口里点、存出来的尺寸和资料库里那张一样见全链路检查。
@MainActor @Suite struct SaveImageBridgeTests {
    private func folder() -> URL {
        FileManager.default.temporaryDirectory.appending(path: "himind-save-bridge-\(UUID().uuidString)", directoryHint: .isDirectory)
    }

    @Test("电脑上拖进来的图片（电脑上的文件第 05 张）：原文件问后台在哪、照原样拷，PNG 照别的图存；别的格式不认")
    func parsesDragged() throws {
        let src = "himind://files/local/7/original"
        let image = try #require(ListImage(url: URL(string: src)!))
        let message = { (format: String) -> [String: Any] in ["type": "save", "id": 9, "src": src, "format": format, "name": "IMG_0001"] }
        #expect(BridgeMessage.parse(message("original")) == .saveDragged(id: 9, item: 7, name: "IMG_0001", folder: nil))
        #expect(BridgeMessage.parse(message("png")) == .save(id: 9, image: image, format: .png, name: "IMG_0001", folder: nil))
        #expect(BridgeMessage.parse(message("webp")) == .refused(id: 9, reason: "原图尚未载入，暂时无法保存"))
    }

    @Test("存拖进来那张图的原文件：后台说在哪就从哪拷、扩展名跟着原件；后台说没有就回原话")
    func savesDragged() async throws {
        let home = folder(), mine = folder()
        try FileManager.default.createDirectory(at: home, withIntermediateDirectories: true)
        try FileManager.default.createDirectory(at: mine, withIntermediateDirectories: true)
        defer { [home, mine].forEach { try? FileManager.default.removeItem(at: $0) } }
        let original = home.appending(path: "IMG_0001.heic")
        try Data("原件".utf8).write(to: original)
        let agent = FakeAgent()
        let bridge = Bridge(client: AgentClient(port: agent.port, configuration: agent.configuration)) { _ in }
        agent.setOriginalFile(200, #"{"path":"\#(original.path(percentEncoded: false))"}"#)
        let saver = ImageSaver(folder: mine)
        #expect(await bridge.saveDragged(id: 1, item: 7, name: "IMG_0001", into: saver)["status"] as? Int == 200)
        #expect(try Data(contentsOf: mine.appending(path: "IMG_0001.heic")) == Data("原件".utf8))
        agent.setOriginalFile(404, #"{"error":"没有"}"#)
        #expect(await bridge.saveDragged(id: 2, item: 7, name: "IMG_0001", into: saver)["status"] as? Int == 404)
    }

    @Test("读得懂存图片：只认资料库里的原图和动图（不是缩略图、头像、网上的地址），图片存 webp、png，动图只存 mp4，名字不空不太长") func parsesSave() throws {
        let image = try #require(ListImage(url: URL(string: "himind://files/item/7/1.webp?v=3")!))
        let good: [String: Any] = ["type": "save", "id": 9, "src": "himind://files/item/7/1.webp?v=3", "format": "png", "name": "@amu 2026-10-22 1"]
        #expect(BridgeMessage.parse(good) == .save(id: 9, image: image, format: .png, name: "@amu 2026-10-22 1", folder: nil))
        // 防：网页里混进来的脚本借外框把别的文件、网上的东西存进「下载」；不照办也回一句原因（防：网页一直等着，点了没反应）
        for src in ["himind://files/thumb/7/1.webp", "himind://files/avatar/x/amu", "file:///etc/passwd", "himind://files/item/7/../1.webp", "https:///a.jpg"] {
            #expect(BridgeMessage.parse(good.merging(["src": src]) { $1 }) == .refused(id: 9, reason: "原图尚未载入，暂时无法保存"), "\(src)")
        }
        for (key, value) in [("format", "jpg" as Any), ("name", ""), ("name", String(repeating: "字", count: BridgeMessage.maxName + 1))] {
            #expect(BridgeMessage.parse(good.merging([key: value]) { $1 }) == .refused(id: 9, reason: "存成什么格式、叫什么没写对"), "\(key)")
        }
        // 动图（待定第 42 张）：资料库里的 1.mp4 原样存成 MP4；图片不能说成 mp4，动图也不能转成 PNG
        let clip = try #require(ListImage(url: URL(string: "himind://files/item/7/2.mp4")!))
        #expect(BridgeMessage.parse(good.merging(["src": "himind://files/item/7/2.mp4", "format": "mp4"]) { $1 })
                == .save(id: 9, image: clip, format: .mp4, name: "@amu 2026-10-22 1", folder: nil))
        for (src, format) in [("himind://files/item/7/2.mp4", "png"), ("himind://files/item/7/2.mp4", "webp"), ("himind://files/item/7/1.webp", "mp4")] {
            #expect(BridgeMessage.parse(good.merging(["src": src, "format": format]) { $1 }) == .refused(id: 9, reason: "存成什么格式、叫什么没写对"), "\(src) \(format)")
        }
        // 只记了原地址的（待定第 42 张）：原网站的地址原样交给后台核对、下，外框自己不去网上下
        let remote = "https://pbs.twimg.com/media/a.jpg?name=orig"
        #expect(BridgeMessage.parse(good.merging(["src": remote]) { $1 })
                == .saveOriginal(id: 9, src: remote, format: .png, name: "@amu 2026-10-22 1", folder: nil))
        #expect(BridgeMessage.parse(good.merging(["src": remote, "format": "jpg"]) { $1 }) == .refused(id: 9, reason: "存成什么格式、叫什么没写对"))
        #expect(BridgeMessage.parse(good.merging(["id": "9"]) { $1 }) == nil)
        // 导出到哪（下载与导出「导出放哪」）：带 place 给过的文件夹；不是完整路径的不照办
        #expect(BridgeMessage.parse(good.merging(["folder": "/Volumes/T7/导出"]) { $1 })
                == .save(id: 9, image: image, format: .png, name: "@amu 2026-10-22 1", folder: "/Volumes/T7/导出"))
        for bad: Any in ["导出", 7, NSNull()] {
            #expect(BridgeMessage.parse(good.merging(["folder": bad]) { $1 }) == .refused(id: 9, reason: "导出到的文件夹没写对"), "\(bad)")
        }
        var replies: [[String: Any]] = []
        let bridge = Bridge(client: AgentClient(port: 1, configuration: .ephemeral)) { replies.append($0) }
        bridge.receive(.ready)
        bridge.receive(.refused(id: 9, reason: "原图尚未载入，暂时无法保存"))
        let refused = try #require(replies.last)
        #expect(refused["id"] as? Int == 9 && refused["status"] as? Int == 400)
        #expect((refused["body"] as? [String: Any])?["error"] as? String == "原图尚未载入，暂时无法保存")
        #expect(BridgeMessage.parse(["type": "reveal", "id": 2, "what": "saved", "path": "/Users/me/Downloads/a.png"]) == .reveal(id: 2, what: .saved("/Users/me/Downloads/a.png")))
        #expect(BridgeMessage.parse(["type": "reveal", "id": 2, "what": "saved"]) == nil)
        #expect(BridgeMessage.parse(["type": "reveal", "id": 2, "what": "saved", "path": "Downloads/a.png"]) == nil)
    }

    @Test("导出到 place 给过的文件夹（下载与导出「导出放哪」）：存进那里；没给过的文件夹不照办，回原因") func savesIntoPlacedFolder() async throws {
        let agent = FakeAgent()
        let root = folder()
        let mine = root.appending(path: "我的 导出", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: mine, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }
        var replies: [[String: Any]] = []
        let bridge = Bridge(client: AgentClient(port: agent.port, configuration: agent.configuration),
                            saver: ImageSaver(folder: root.appending(path: "下载", directoryHint: .isDirectory))) { replies.append($0) }
        let image = try #require(ListImage(url: URL(string: "himind://files/item/7/1.webp")!))
        agent.setFile("/v1/files/item/7/1.webp", ImageSaverTests.lossy)
        // 防：网页里混进来的脚本借外框往任意文件夹里写
        bridge.receive(.save(id: 1, image: image, format: .webp, name: "@amu", folder: Bridge.folderPath(mine)))
        try await waitFor { replies.count == 1 }
        #expect(replies[0]["status"] as? Int == 400)
        #expect((replies[0]["body"] as? [String: Any])?["error"] as? String == "无法导出到此文件夹，请重新选择")
        #expect(try FileManager.default.contentsOfDirectory(atPath: mine.path(percentEncoded: false)).isEmpty)
        bridge.receive(.place(id: 2, how: .init(purpose: .files, ask: false, folder: Bridge.folderPath(mine))))
        try await waitFor { replies.count == 2 }
        bridge.receive(.save(id: 3, image: image, format: .webp, name: "@amu", folder: Bridge.folderPath(mine)))
        try await waitFor { replies.count == 3 }
        let path = try #require((replies[2]["body"] as? [String: Any])?["path"] as? String)
        #expect(path == mine.appending(path: "@amu.webp").path(percentEncoded: false))
        #expect(try Data(contentsOf: URL(filePath: path)) == ImageSaverTests.lossy)
    }

    @Test("存：从后台要那张原图，存进文件夹，回路径；再存一次不盖掉；之后在访达里显示的就是它") func savesAndReveals() async throws {
        let agent = FakeAgent()
        let saved = folder()
        defer { try? FileManager.default.removeItem(at: saved) }
        var shown: [URL] = []
        let bridge = Bridge(client: AgentClient(port: agent.port, configuration: agent.configuration), reveal: { shown.append($0) },
                            saver: ImageSaver(folder: saved)) { _ in }
        let image = try #require(ListImage(url: URL(string: "himind://files/item/7/1.webp?v=3")!))
        agent.setFile("/v1/files/item/7/1.webp", ImageSaverTests.lossy)

        let reply = await bridge.save(id: 3, image: image, format: .webp, name: "@amu 2026-10-22 1")
        #expect(reply["id"] as? Int == 3 && reply["status"] as? Int == 200)
        let path = try #require((reply["body"] as? [String: Any])?["path"] as? String)
        #expect(path == saved.appending(path: "@amu 2026-10-22 1.webp").path(percentEncoded: false))
        #expect(try Data(contentsOf: URL(filePath: path)) == ImageSaverTests.lossy)
        #expect(agent.requests.last?.url?.query == "v=3")

        let again = await bridge.save(id: 4, image: image, format: .webp, name: "@amu 2026-10-22 1")
        #expect((again["body"] as? [String: Any])?["path"] as? String == saved.appending(path: "@amu 2026-10-22 1 2.webp").path(percentEncoded: false))

        let revealed = await bridge.show(id: 5, .saved(path))
        #expect(revealed["status"] as? Int == 200)
        #expect(shown.map { $0.path(percentEncoded: false) } == [path])

        // 防：网页叫外框在访达里打开它没存过的东西（钥匙串、资料库里别的文件）
        let other = await bridge.show(id: 6, .saved("/Users"))
        #expect(other["status"] as? Int == 404)
        // 存过、后来被删掉的：说不在了，不开访达
        try FileManager.default.removeItem(atPath: path)
        let gone = await bridge.show(id: 7, .saved(path))
        #expect(gone["status"] as? Int == 404)
        #expect(((gone["body"] as? [String: Any])?["error"] as? String)?.hasPrefix("此文件不存在") == true)
        #expect(shown.count == 1)
    }

    @Test("存只记了原地址的图：叫后台核对、下回来再存，回路径、能在访达里显示；后台说原图已无法访问，原话交给网页、什么都不留（待定第 42 张）") func savesOriginal() async throws {
        let agent = FakeAgent()
        let saved = folder()
        defer { try? FileManager.default.removeItem(at: saved) }
        var shown: [URL] = []
        let bridge = Bridge(client: AgentClient(port: agent.port, configuration: agent.configuration), reveal: { shown.append($0) },
                            saver: ImageSaver(folder: saved)) { _ in }
        let remote = "https://pbs.twimg.com/media/a.jpg?name=orig"
        agent.setOriginal(200, ImageSaverTests.lossy)
        let reply = await bridge.saveOriginal(id: 3, src: remote, format: .webp, name: "@amu 2026-10-22 1")
        #expect(reply["status"] as? Int == 200)
        let path = try #require((reply["body"] as? [String: Any])?["path"] as? String)
        #expect(try Data(contentsOf: URL(filePath: path)) == ImageSaverTests.lossy)
        // 防：问后台要的不是网页给的那个地址（存错了图）
        #expect(agent.originalsAsked == [remote])
        #expect(await bridge.show(id: 4, .saved(path))["status"] as? Int == 200)

        agent.setOriginal(410, Data(#"{"error":"原图已不可访问"}"#.utf8))
        let gone = await bridge.saveOriginal(id: 5, src: remote, format: .png, name: "@amu 2026-10-22 2")
        #expect(gone["status"] as? Int == 410)
        #expect((gone["body"] as? [String: Any])?["error"] as? String == "原图已不可访问")
        #expect(try FileManager.default.contentsOfDirectory(atPath: saved.path).count == 1)
        agent.setDown(true)
        #expect((await bridge.saveOriginal(id: 6, src: remote, format: .png, name: "x")["body"] as? [String: Any])?["error"] as? String == "无法连接后台")
    }

    @Test("存不成都回原因：资料库里没有这张、后台没开、不是图；什么都不留") func saveFailures() async throws {
        let agent = FakeAgent()
        let saved = folder()
        defer { try? FileManager.default.removeItem(at: saved) }
        let bridge = Bridge(client: AgentClient(port: agent.port, configuration: agent.configuration), saver: ImageSaver(folder: saved)) { _ in }
        let image = try #require(ListImage(url: URL(string: "himind://files/item/7/2.webp")!))

        let missing = await bridge.save(id: 1, image: image, format: .png, name: "x")
        #expect(missing["status"] as? Int == 404)
        #expect((missing["body"] as? [String: Any])?["error"] as? String == "资料库中找不到此图片")

        agent.setFile("/v1/files/item/7/2.webp", Data("<html>".utf8))
        let garbage = await bridge.save(id: 2, image: image, format: .png, name: "x")
        #expect(garbage["status"] as? Int == 500)
        #expect((garbage["body"] as? [String: Any])?["error"] as? String == "无法读取此图片")

        agent.setDown(true)
        #expect(await bridge.save(id: 3, image: image, format: .webp, name: "x")["status"] as? Int == 0)
        #expect(!FileManager.default.fileExists(atPath: saved.path))
    }

    @Test("存到哪：写了 --save-to 放那里；检查版不写也绝不放进用户的「下载」") func saveFolder() throws {
        #expect(try ShellOptions(arguments: ["--save-to", "/tmp/存图"]).saveFolder().path == "/tmp/存图")
        #expect(throws: ShellOptions.BadArgument.self) { try ShellOptions(arguments: ["--save-to"]) }
        #expect(throws: ShellOptions.BadArgument.self) { try ShellOptions(arguments: ["--save-to", "相对/路径"]) }
        // 问后台还在不在（待定 33）：平时 10 秒，全链路检查调短
        #expect(try ShellOptions(arguments: []).pulse == 10)
        #expect(try ShellOptions(arguments: ["--pulse", "2"]).pulse == 2)
        #expect(throws: ShellOptions.BadArgument.self) { try ShellOptions(arguments: ["--pulse", "0"]) }
        let plain = try ShellOptions(arguments: [])
        #expect(plain.saveFolder(isCheckBuild: false) == ImageSaver.downloads)
        #expect(plain.saveFolder(isCheckBuild: true) != ImageSaver.downloads)
        #expect(plain.saveFolder(isCheckBuild: true).path.hasPrefix(FileManager.default.temporaryDirectory.path))
    }

    private func waitFor(_ done: () -> Bool) async throws {
        for _ in Patience() { guard !done() else { break }; try await Task.sleep(for: .milliseconds(10)) }
        try #require(done(), "\(Patience.ranOut)")
    }
}
