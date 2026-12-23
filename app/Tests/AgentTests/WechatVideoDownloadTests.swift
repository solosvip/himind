import Foundation
import Shared
import Testing
@testable import Agent

// 公众号原版里的视频也能下进资料库（公众号这条线第 23 张）：设置「下载媒体」公众号那一行的视频那格勾了，存文章时跟着下；
// 没勾的只记着，单独下载能下；下好了放本机那份（断网也能放）。微信给的地址几个小时就失效，下的时候现取文章页拿新地址。
// 防：视频没记进核心库（勾了也不下、单独下载找不到）；拿过期的地址去下；下好了还去微信取；发布者删了的一直重试；
// 以前存的文章没有视频那几行；几百 MB 的视频还在下时，图明明下好了，原版还从微信显示。
@Suite struct WechatVideoDownloadTests {
    typealias W = FakeWechat

    private func start(videos: Bool) async throws -> (TestAgent, FakeWechatVideoServer, Int64) {
        let fake = try FakeWechatVideoServer.start()
        let agent = try await TestAgent.start(wechatEndpoints: fake.endpoints, downloadMedia: false)
        try await agent.agent.library.setMediaDownload(.init(enabled: true, images: [], videos: videos ? [Source.wechat.id] : []))
        let raw = W.article(page: W.page(body: W.videoBody))
        #expect(try await agent.post("/v1/collect", W.collect(raw: raw)).body["status"].string == "accepted")
        let id = try #require(try agent.rows("SELECT id FROM items").first?[0].integer)
        return (agent, fake, id)
    }

    /// 视频那几行：地址 → (文件名, 状态)
    private func videos(_ agent: TestAgent, _ id: Int64) throws -> [String: (name: String, state: String)] {
        var found: [String: (name: String, state: String)] = [:]
        for row in try agent.rows("SELECT url, name, state FROM files WHERE item_id = \(id) AND kind = 'video'") {
            if let url = row[0].text, let name = row[1].text, let state = row[2].text { found[url] = (name, state) }
        }
        return found
    }

    private func folder(_ agent: TestAgent, _ id: Int64) throws -> URL {
        let folder = try #require(try agent.rows("SELECT folder FROM items WHERE id = \(id)").first?[0].text)
        return agent.library.appending(path: folder, directoryHint: .isDirectory)
    }

    private func play(_ agent: TestAgent, _ id: Int64, _ video: String) async throws -> TestAgent.Reply {
        try await agent.post(WechatVideoAPI.play, .object(["id": .int(id), "video": .string(video)]), origin: nil)
    }

    private func fetch(_ agent: TestAgent, _ id: Int64, _ video: String, range: String) async throws -> (Data, HTTPURLResponse) {
        let address = try #require(ListImage.wechatVideo(item: id, video: video))
        var request = URLRequest(url: try #require(URL(string: "http://127.0.0.1:\(agent.agent.port)\(address.requestPath)")))
        request.setValue(range, forHTTPHeaderField: "Range")
        let (data, response) = try await TestHTTP.session.data(for: request)
        return (data, try #require(response as? HTTPURLResponse))
    }

    @Test("勾了公众号的视频：存文章时一段一个文件跟着下（排在图后面编号），带着来路现取新地址；发布者删了的记成拿不到；下好了微信停了也能放")
    func downloadsWhenTicked() async throws {
        let (agent, fake, id) = try await start(videos: true)
        defer { agent.stop(); fake.stop() }
        await agent.downloaded()
        let found = try videos(agent, id)
        #expect(found.count == 2, "同一段出现两次只记一个：\(found)")
        let playable = try #require(found[WechatVideoFile.address("wxv_1001")])
        #expect(playable.state == "done", "\(found)")
        #expect(found[WechatVideoFile.address("wxv_1002")]?.state == "gone", "发布者删了的不再试：\(found)")
        let images = try agent.rows("SELECT name FROM files WHERE item_id = \(id) AND kind = 'image'").compactMap { $0[0].text }
        #expect(playable.name == "\(images.count + 1).mp4", "视频接着图往下编号，不和图撞名：\(images) \(playable.name)")
        let stored = try folder(agent, id).appending(path: "视频").appending(path: playable.name)
        #expect(try Data(contentsOf: stored) == FakeWechatVideoServer.video)
        #expect(fake.videoRequests.contains { $0.range == nil && $0.referer == WechatVideos.referer }, "防：下的时候没带来路，真微信回 403")

        fake.stop()
        let reply = try await play(agent, id, "wxv_1001")
        #expect(reply.status == 200, "微信停了，存好的照样放：\(reply.body)")
        let answer = try WindowAPI.decoder.decode(WechatVideoAPI.Reply.self, from: reply.data)
        #expect(answer.file == playable.name && answer.state == .done, "播放器的「⋯」照它写「删除已下载的视频」：\(answer)")
        let (body, response) = try await fetch(agent, id, "wxv_1001", range: "bytes=100-199")
        #expect(response.statusCode == 206 && body == FakeWechatVideoServer.video.subdata(in: 100..<200))
        #expect(response.value(forHTTPHeaderField: "Content-Range") == "bytes 100-199/5000")
    }

    @Test("没勾：视频只记着、不下，放的时候去微信现取；单独下载这一段能下，下的是现取的新地址（防：拿存的时候那个过期的去下）")
    func downloadsOneWhenAsked() async throws {
        let (agent, fake, id) = try await start(videos: false)
        defer { agent.stop(); fake.stop() }
        await agent.downloaded()
        let playable = try #require(try videos(agent, id)[WechatVideoFile.address("wxv_1001")])
        #expect(playable.state == "remote")
        #expect(fake.pageCount == 0, "没勾就不去微信")

        fake.expire()
        let asked = try await agent.post(MediaAPI.download, .object(["ids": .array([.int(id)]), "file": .string(playable.name)]), origin: nil)
        #expect(asked.status == 200, "\(asked.body)")
        await agent.downloaded()
        #expect(try videos(agent, id)[WechatVideoFile.address("wxv_1001")]?.state == "done")
        #expect(fake.pageCount == 1, "下的时候现取了一回文章页")
        let stored = try folder(agent, id).appending(path: "视频").appending(path: playable.name)
        #expect(try Data(contentsOf: stored) == FakeWechatVideoServer.video)
    }

    @Test("放的时候说这段视频在资料库里叫什么、下没下（播放器上的下载、删除照它）；原版里有、核心库里没记的不说（第 23 张）")
    func playTellsFile() async throws {
        let (agent, fake, id) = try await start(videos: false)
        defer { agent.stop(); fake.stop() }
        await agent.downloaded()
        let playable = try #require(try videos(agent, id)[WechatVideoFile.address("wxv_1001")])
        let reply = try await play(agent, id, "wxv_1001")
        let answer = try WindowAPI.decoder.decode(WechatVideoAPI.Reply.self, from: reply.data)
        #expect(answer.file == playable.name && answer.state == .remote, "\(answer)")
        await agent.agent.oldVideos.value  // 开后台时补记视频的那一遍先过完再删：机器挤的时候它晚到，会把删掉的又记回来（待定第 195 张）
        try agent.sql("DELETE FROM files WHERE kind = 'video'")
        let unknown = try WindowAPI.decoder.decode(WechatVideoAPI.Reply.self, from: try await play(agent, id, "wxv_1001").data)
        #expect(unknown.file == nil && unknown.state == nil, "\(unknown)")
    }

    @Test("以前存的公众号文章（这一版以前没记视频）：开后台时补记一遍，只记着不下；过完了不再过")
    func recordsOldArticles() async throws {
        let (agent, fake, id) = try await start(videos: true)
        defer { agent.stop(); fake.stop() }
        await agent.downloaded()
        await agent.agent.oldVideos.value  // 同上
        try agent.sql("DELETE FROM files WHERE kind = 'video'")
        try agent.sql("DELETE FROM settings WHERE key = 'wechat-videos-recorded'")
        await agent.agent.library.recordOldVideos()
        let found = try videos(agent, id)
        #expect(found.count == 2 && found.values.allSatisfy { $0.state == "remote" }, "补记的只记着，等用户自己补：\(found)")
        #expect(try agent.rows("SELECT value FROM settings WHERE key = 'wechat-videos-recorded'").first?[0].text == "1")
    }

    @Test("还在下视频时，图都下好了就把内容.md、原版改回本地路径（防：几百 MB 的视频拖着图一直从微信显示）")
    func videosDoNotHoldImages() async throws {
        let (agent, fake, id) = try await start(videos: false)
        defer { agent.stop(); fake.stop() }
        await agent.downloaded()
        let database = try CoreDatabase(path: agent.library.appending(path: Library.Area.database.rawValue).appending(path: CoreDatabase.fileName).path)
        try agent.sql("UPDATE files SET state = 'pending' WHERE item_id = \(id) AND kind = 'video'")
        try agent.sql("UPDATE files SET state = 'done' WHERE item_id = \(id) AND kind = 'image'")
        #expect(try database.downloads.downloading(item: id) == false)
        try agent.sql("UPDATE files SET state = 'pending' WHERE item_id = \(id) AND kind = 'image'")
        #expect(try database.downloads.downloading(item: id) == true)
    }
}
