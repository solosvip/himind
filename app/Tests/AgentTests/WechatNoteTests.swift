import Foundation
import Shared
import Testing
@testable import Agent

// 公众号小绿书照图文显示（公众号这条线第 08 张）：列表那一条带着几张图（窗口照它换成图文的详情），打开时后台给全部的图和字（NoteAPI）。
// 防：小绿书还照公众号文章那样画；图文详情要不到、图的地址指到还不在本机的图、下好了还从原网站拿；普通文章、推文也当图文。
@Suite struct WechatNoteTests {
    typealias W = FakeWechat

    @Test("列表：小绿书带着几张图，普通公众号文章、推文不带")
    func listCount() async throws {
        let agent = try await TestAgent.start()
        defer { agent.stop() }
        #expect(try await agent.post("/v1/collect", W.collect(raw: W.pictures())).body["status"].string == "accepted")
        #expect(try await agent.post("/v1/collect", W.collect(page: W.longLink)).body["status"].string == "accepted")
        // 小绿书在自己的来源里（第 19 张）
        let notes = try WindowAPI.decoder.decode(WindowAPI.Page.self, from: try await agent.get("/v1/items?source=wxnote&limit=10").data)
        let articles = try WindowAPI.decoder.decode(WindowAPI.Page.self, from: try await agent.get("/v1/items?source=wechat&limit=10").data)
        #expect(notes.items.map { [$0.lead: $0.noteCount] } == [["周末": 2]] && articles.items.map { [$0.lead: $0.noteCount] } == [["虚构的公众号文章": nil]])
        let json = try #require(String(data: try await agent.get("/v1/items?source=wechat&limit=10").data, encoding: .utf8))
        #expect(!json.contains("note_count"), "防：没图的也写一个空的")
    }

    @Test("图文详情：图照先后、带宽高（没写的照 3:4），不下载时给原地址；下好了给本机那一份；字照原样")
    func note() async throws {
        let images = try FakeImageServer.start()
        defer { images.stop() }
        let agent = try await TestAgent.start(downloadMedia: false)
        defer { agent.stop() }
        let urls = [images.url("/photo/120x80.jpg"), images.url("/photo/90x60.jpg")]
        _ = try await agent.post("/v1/collect", W.collect(raw: W.pictures([W.picture(urls[0], 1080, 1440), W.picture(urls[1], 0, 0)], cover: urls[0])))
        let id = try #require(try agent.rows("SELECT id FROM items").first?.first?.integer)
        let remote = try NoteAPI.Reply.decoded(try await agent.get("\(NoteAPI.path)?id=\(id)").data)
        #expect(remote == NoteAPI.Reply(id: id, text: W.pictureText,
                                         images: [.init(src: urls[0], width: 1080, height: 1440, file: "1.webp", state: .remote),
                                                  .init(src: urls[1], width: 1080, height: 1440, file: "2.webp", state: .remote)]))

        #expect(try await agent.send("POST", MediaAPI.download, body: Data(#"{"ids": [\#(id)]}"#.utf8), origin: nil).status == 200)
        await agent.downloaded()
        let local = try NoteAPI.Reply.decoded(try await agent.get("\(NoteAPI.path)?id=\(id)").data)
        #expect(local.images.map(\.src).allSatisfy { $0.hasPrefix("himind://files/item/\(id)/") }, "\(local.images)")
        let names = local.images.map { $0.src.split(separator: "?").first.map(String.init) }
        #expect(names == ["himind://files/item/\(id)/1.webp", "himind://files/item/\(id)/2.webp"])
        #expect(local.images.map { "\($0.file ?? "-") \($0.state.rawValue)" } == ["1.webp done", "2.webp done"])
    }

    @Test("不是图文的要不到：普通公众号文章、没有这一条、写错的；插件来要也不给")
    func refuses() async throws {
        let agent = try await TestAgent.start()
        defer { agent.stop() }
        _ = try await agent.post("/v1/collect", W.collect())
        #expect(try await agent.get("\(NoteAPI.path)?id=1").status == 404)
        #expect(try await agent.get("\(NoteAPI.path)?id=99").status == 404)
        #expect(try await agent.get("\(NoteAPI.path)?id=x").status == 400)
        #expect(try await agent.get("\(NoteAPI.path)?id=1", origin: TestAgent.pluginOrigin).status == 403)
    }
}

extension NoteAPI.Reply {
    static func decoded(_ data: Data) throws -> Self { try JSONDecoder().decode(Self.self, from: data) }
}
