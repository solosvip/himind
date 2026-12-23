import Foundation
import Shared
import Testing
@testable import Agent

// 小红书的视频笔记（小红书这条线第 06 张）：挑哪一档、记哪个地址、内容.md、列表那张卡片的时长、详情里的视频。
// 防：记成几天后就失效的带签名地址、sns-bak 带了签名就一档都不认（整篇拒收）、挑了最大的那档（1080p 56MB）、一组空着就读不出、卡片上没有时长、详情里没有视频。
@Suite struct XhsVideoTests {
    typealias F = FakeXhs
    static let folder = "收藏/小红书/@虚构的博主/2026-12-15 虚构的视频笔记"
    static let hevc720 = "https://sns-bak-v1.xhscdn.com/stream/fake/hevc-720.mp4"
    static let cover = "notes_pre_post/1040g0000000000000000009"
    static func clip(_ video: JSONValue = F.video()) -> JSONValue {
        F.note(type: "video", title: "虚构的视频笔记", images: [F.image(cover, width: 720, height: 1280)], video: video)
    }

    @Test("挑那一档：最接近 720p，一样近取小的（HEVC 13MB）；地址是不带签名的备用地址、换成 https；时长照每档的毫秒四舍五入")
    func picks() throws {
        let video = try #require(XhsVideo(F.video()))
        #expect(video.preferred == XhsVideo.Variant(url: Self.hevc720, width: 720, height: 1280, bytes: 13_000_000, millis: 15_400))
        #expect(video.variants.map(\.lines) == [720, 720, 1080, 1080], "四档都在，从小到大")
        #expect(video.seconds == 15)
    }

    @Test("只有带签名的地址的那档不要（过几天就取不到）；同一个地址只算一次；都没有、没有 stream 是 nil；每档没写时长用整篇的秒数")
    func addresses() throws {
        let signedOnly = F.stream(1080, 1920, size: 9, name: "signed", backup: false)
        let one = F.stream(480, 854, size: 5, name: "small", millis: 0)
        let video = try #require(XhsVideo(F.video(["EF4": .array([signedOnly, one]), "EF5": .array([one])], seconds: 116)))
        #expect(video.variants.map(\.url) == ["https://sns-bak-v1.xhscdn.com/stream/fake/small.mp4"])
        #expect(video.seconds == 116)
        #expect(XhsVideo(F.video(["EF4": .array([signedOnly]), "EF5": .array([])])) == nil)
        #expect(XhsVideo(.object([:])) == nil)
    }

    @Test("sns-bak 的备用地址带着签名（2026-12-16 晚上的真页面，存视频笔记被拒）：去掉问号后面那串照样存，地址和不带签名时一样")
    func signedBackups() throws {
        let streams: [String: JSONValue] = ["EF5": .array([F.stream(720, 1280, size: 13_000_000, name: "hevc-720", bakSigned: true)])]
        let video = try #require(XhsVideo(F.video(streams)))
        #expect(video.variants.map(\.url) == [Self.hevc720])
    }

    @Test("收下：封面记成 图片/1.webp、视频是 视频/2.mp4（地址是挑的那档）；「下载媒体」关着两样都只记地址，内容.md 写原地址（封面转 JPG）")
    func collects() async throws {
        let agent = try await TestAgent.start()
        defer { agent.stop() }
        let reply = try await agent.post("/v1/collect", F.collect(raw: Self.clip()))
        #expect(reply.body["status"].string == "accepted", "\(reply.body)")
        #expect(try agent.rows("SELECT name, kind, url, state FROM files ORDER BY name").map { $0.compactMap(\.text) } == [
            ["1.webp", "image", F.original(Self.cover), "remote"],
            ["2.mp4", "video", Self.hevc720, "remote"],
        ])
        let text = try agent.contents(Self.folder)
        #expect(text.contains("\n![视频封面](\(F.original(Self.cover))\(XhsImageLink.jpeg))\n![视频](\(Self.hevc720))\n"), "\(text)")
    }

    @Test("列表那张卡片：画封面、当视频画，一张，右下角写时长「0:15」")
    func listCard() async throws {
        let agent = try await TestAgent.start()
        defer { agent.stop() }
        _ = try await agent.post("/v1/collect", F.collect(raw: Self.clip()))
        let page = try WindowAPI.decoder.decode(WindowAPI.Page.self, from: try await agent.get("/v1/items?source=xhs&limit=10").data)
        let item = try #require(page.items.first)
        #expect(item.noteCount == 1 && item.duration == "0:15")
        #expect(item.media.map(\.kind) == [.video] && item.media.map { [$0.width, $0.height] } == [[720, 1280]])
    }

    @Test("详情：封面在 images，视频放挑的那档的地址（没下），带宽高、文件名、下没下")
    func detail() async throws {
        let agent = try await TestAgent.start()
        defer { agent.stop() }
        _ = try await agent.post("/v1/collect", F.collect(raw: Self.clip()))
        let id = try #require(try agent.rows("SELECT id FROM items").first?.first?.integer)
        let reply = try NoteAPI.Reply.decoded(try await agent.get("\(NoteAPI.path)?id=\(id)").data)
        #expect(reply.images == [NoteAPI.Image(src: F.original(Self.cover), width: 720, height: 1280, file: "1.webp", state: .remote)])
        #expect(reply.video == NoteAPI.Video(src: Self.hevc720, width: 720, height: 1280, file: "2.mp4", state: .remote))
    }

    @Test("图文的详情不带 video；卡片不写时长")
    func notVideo() async throws {
        let agent = try await TestAgent.start()
        defer { agent.stop() }
        _ = try await agent.post("/v1/collect", F.collect())
        let id = try #require(try agent.rows("SELECT id FROM items").first?.first?.integer)
        #expect(try NoteAPI.Reply.decoded(try await agent.get("\(NoteAPI.path)?id=\(id)").data).video == nil)
        let page = try WindowAPI.decoder.decode(WindowAPI.Page.self, from: try await agent.get("/v1/items?source=xhs&limit=10").data)
        #expect(page.items.first?.duration == nil)
    }

    @Test("卡片上的时长：不到一小时写「分:秒」，过了一小时写「时:分:秒」")
    func durationText() {
        #expect([0, 15, 116, 600, 3723].map(ItemPreviews.durationText) == ["0:00", "0:15", "1:56", "10:00", "1:02:03"])
    }
}
