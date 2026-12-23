import Foundation
import Shared
import Testing
@testable import Agent

// 公众号原版里的视频点了现取、就地放（公众号这条线第 20 张）：后台取文章页找到这段视频，播放器按段要时由后台带着公众号文章的来路去微信取。
// 防：挑错档（拿了另一种编码、流畅那档）；转的时候没带来路、浏览器的样子（真微信回 403，第一次没带的之后带上也不放）；
// 地址过期了不会重新取；取不到时只说「出错了」，用户不知道为什么；别的来源、编造的视频编号也去取；
// 播放器一小段一小段地要、每段都去微信取（第 24 张：点了要等好几秒才放，拖一下也等）。
@Suite struct WechatVideoTests {
    typealias W = FakeWechat

    private func start(keeping kept: Int = 32) async throws -> (TestAgent, FakeWechatVideoServer, Int64) {
        let fake = try FakeWechatVideoServer.start()
        let agent = try await TestAgent.start(wechatEndpoints: fake.endpoints(keeping: kept), downloadMedia: false)
        #expect(try await agent.post("/v1/collect", W.collect()).body["status"].string == "accepted")
        let id = try #require(try agent.rows("SELECT id FROM items").first?[0].integer)
        return (agent, fake, id)
    }

    private func play(_ agent: TestAgent, _ id: Int64, _ video: String) async throws -> TestAgent.Reply {
        try await agent.post(WechatVideoAPI.play, .object(["id": .int(id), "video": .string(video)]), origin: nil)
    }

    private func fetch(_ agent: TestAgent, _ src: String, range: String) async throws -> (Data, HTTPURLResponse) {
        let url = try #require(URL(string: src))
        let address = try #require(ListImage(url: url))
        var request = URLRequest(url: try #require(URL(string: "http://127.0.0.1:\(agent.agent.port)\(address.requestPath)")))
        request.setValue(range, forHTTPHeaderField: "Range")
        let (data, response) = try await TestHTTP.session.data(for: request)
        return (data, try #require(response as? HTTPURLResponse))
    }

    @Test("点了播放：挑常见编码里最清楚的那档回尺寸；按段要时带着公众号的来路和浏览器的样子去取，原样回那一段")
    func plays() async throws {
        let (agent, fake, id) = try await start()
        defer { agent.stop(); fake.stop() }
        let reply = try await play(agent, id, "wxv_1001")
        #expect(reply.status == 200, "\(reply.body)")
        let answer = try WindowAPI.decoder.decode(WechatVideoAPI.Reply.self, from: reply.data)
        #expect(answer == WechatVideoAPI.Reply(src: "himind://files/wxvideo/\(id)/wxv_1001", width: 1280, height: 720, duration: 120),
                "防：挑了另一种编码（10102）或流畅那档")
        let (body, response) = try await fetch(agent, answer.src, range: "bytes=100-199")
        #expect(response.statusCode == 206 && body == FakeWechatVideoServer.video.subdata(in: 100..<200))
        #expect(response.value(forHTTPHeaderField: "Content-Range") == "bytes 100-199/5000")
        #expect(response.value(forHTTPHeaderField: "Content-Type") == "video/mp4")
        let asked = fake.videoRequests
        #expect(!asked.isEmpty && asked.allSatisfy { $0.referer == WechatVideos.referer && $0.agent == WechatVideos.userAgent },
                "防：第一次就没带来路（真微信记下不放，之后带上也没用）")
        #expect(asked.allSatisfy { $0.query["auth_info"] == "ab+c/d=" && $0.query["dis_t"] == "1797400000" }, "防：签名那几段在还原时坏了")
        #expect(fake.pageCount == 1, "文章页只取一回，按段要的用记着的地址")
    }

    @Test("微信先给一页不是文章的（验证页）：隔一会儿重取一回，接着放（防：第一次没取到就说文章可能删了，用户被打发去浏览器）")
    func retriesOddPage() async throws {
        let (agent, fake, id) = try await start()
        defer { agent.stop(); fake.stop() }
        fake.servePagesFirst([FakeWechatVideoServer.verifyPage])
        let reply = try await play(agent, id, "wxv_1001")
        #expect(reply.status == 200, "\(reply.body)")
        #expect(fake.pageCount == 2)
    }

    @Test("取回来的一直不是文章：照那一页说为什么，删了的不再重取（防：一律说「文章可能已被删除」，用户以为文章没了）")
    func explainsOddPage() async throws {
        let (agent, fake, id) = try await start()
        defer { agent.stop(); fake.stop() }
        typealias F = FakeWechatVideoServer
        fake.servePagesFirst([F.verifyPage, F.verifyPage])
        var reply = try await play(agent, id, "wxv_1001")
        #expect(reply.status == 502 && reply.body["error"].string == "微信要求先验证" && fake.pageCount == 2, "\(reply.body)")
        fake.servePagesFirst([F.deletedPage])
        reply = try await play(agent, id, "wxv_1001")
        #expect(reply.status == 410 && reply.body["error"].string == "这篇文章已被发布者删除", "\(reply.body)")
        #expect(fake.pageCount == 3, "删了的不会好，不再取第二回")
        fake.servePagesFirst([F.otherPage, F.otherPage])
        reply = try await play(agent, id, "wxv_1001")
        #expect(reply.status == 502 && reply.body["error"].string == "微信这会儿没给完整的文章页" && fake.pageCount == 5, "\(reply.body)")
    }

    @Test("点了播放时问一声和播放器的头一段一起到：文章页只取一回，头一块也只取一回（防：每点一下取两回微信）")
    func onePage() async throws {
        let (agent, fake, id) = try await start()
        defer { agent.stop(); fake.stop() }
        async let asked = play(agent, id, "wxv_1001")
        async let first = fetch(agent, "himind://files/wxvideo/\(id)/wxv_1001", range: "bytes=0-")
        let (reply, (body, response)) = try await (asked, first)
        #expect(reply.status == 200 && response.statusCode == 206 && body == FakeWechatVideoServer.video.prefix(1000),
                "「从头到结尾」的一次给一块，播放器接着要")
        #expect(response.value(forHTTPHeaderField: "Content-Range") == "bytes 0-999/5000")
        #expect(fake.pageCount == 1)
        #expect(fake.videoRequests.filter { $0.range == "bytes=0-999" }.count == 1)
    }

    @Test("播放器一小段一小段地要：向微信按整块取、一块只取一回，跨块的拼起来，拖到后面取那一块（防：每一小段都去微信取，点了要等好几秒）")
    func blocks() async throws {
        let (agent, fake, id) = try await start()
        defer { agent.stop(); fake.stop() }
        let video = FakeWechatVideoServer.video, src = "himind://files/wxvideo/\(id)/wxv_1001"
        #expect(try await play(agent, id, "wxv_1001").status == 200)
        // 像 WebKit 读开头的目录：一次 8 个字节，一百二十回
        for at in stride(from: 0, to: 960, by: 8) {
            let (body, response) = try await fetch(agent, src, range: "bytes=\(at)-\(at + 7)")
            #expect(response.statusCode == 206 && body == video.subdata(in: at..<(at + 8)))
        }
        let (across, _) = try await fetch(agent, src, range: "bytes=990-1009")
        #expect(across == video.subdata(in: 990..<1010), "跨两块的拼起来")
        let (far, response) = try await fetch(agent, src, range: "bytes=3500-")
        #expect(far == video.subdata(in: 3500..<4500) && response.value(forHTTPHeaderField: "Content-Range") == "bytes 3500-4499/5000")
        let (tail, _) = try await fetch(agent, src, range: "bytes=4990-6000")
        #expect(tail == video.subdata(in: 4990..<5000), "要过了结尾的切到结尾")
        let ranges = fake.videoRequests.compactMap(\.range)
        let whole = (0..<5).map { "bytes=\($0 * 1000)-\($0 * 1000 + 999)" }
        #expect(ranges.allSatisfy(whole.contains) && Set(ranges).count == ranges.count, "向微信要的都是整块、每块一回：\(ranges)")
        #expect(fake.pageCount == 1)
    }

    @Test("只留最近用过的几块，往回拖到放掉的那块再取一回（防：放长视频时后台内存一直涨）")
    func keepsRecent() async throws {
        let (agent, fake, id) = try await start(keeping: 1)
        defer { agent.stop(); fake.stop() }
        let video = FakeWechatVideoServer.video, src = "himind://files/wxvideo/\(id)/wxv_1001"
        #expect(try await play(agent, id, "wxv_1001").status == 200)
        #expect(try await fetch(agent, src, range: "bytes=0-7").0 == video.prefix(8))
        #expect(try await fetch(agent, src, range: "bytes=2500-2507").0 == video.subdata(in: 2500..<2508))
        #expect(try await fetch(agent, src, range: "bytes=0-7").0 == video.prefix(8))
        #expect(fake.videoRequests.filter { $0.range == "bytes=0-999" }.count == 2, "头一块放掉了，往回拖时重取")
    }

    @Test("地址过期（微信回 403）：重新取一遍文章页再试，接着放")
    func refreshes() async throws {
        let (agent, fake, id) = try await start()
        defer { agent.stop(); fake.stop() }
        let answer = try WindowAPI.decoder.decode(WechatVideoAPI.Reply.self, from: try await play(agent, id, "wxv_1001").data)
        fake.expire()
        let (body, response) = try await fetch(agent, answer.src, range: "bytes=4990-")
        #expect(response.statusCode == 206 && body == FakeWechatVideoServer.video.subdata(in: 4990..<5000))
        #expect(fake.pageCount == 2, "最后一块还没取过，用旧地址取到 403，重新取文章页")
    }

    @Test("取不到说清为什么：删了的、原文里没有的、文章页取不到的、不是公众号文章的、编造的编号")
    func explains() async throws {
        let (agent, fake, id) = try await start()
        defer { agent.stop(); fake.stop() }
        let deleted = try await play(agent, id, "wxv_1002")
        #expect(deleted.status == 410 && deleted.body["error"].string == "这段视频已被发布者删除")
        let missing = try await play(agent, id, "wxv_1003")
        #expect(missing.status == 404 && missing.body["error"].string?.hasPrefix("原文里没找到这段视频") == true)
        let made = try await play(agent, id, "wxv_../x")
        #expect(made.status == 400)
        fake.setPageMissing(true)
        let down = try await play(agent, id, "wxv_1001")
        #expect(down.status == 502 && down.body["error"].string == "微信没给文章页")
        #expect(try await agent.post("/v1/collect", W.collect(raw: W.pictures())).body["status"].string == "accepted")
        let note = try #require(try agent.rows("SELECT id FROM items WHERE source = 'wxnote'").first?[0].integer)
        let other = try await play(agent, note, "wxv_1001")
        #expect(other.status == 404 && other.body["error"].string == "这条收藏不是公众号文章")
        #expect(try await agent.post(WechatVideoAPI.play, .object(["id": .int(id), "video": .string("wxv_1001")])).status == 403,
                "带 Origin 的（网页直接连）不收")
    }
}
