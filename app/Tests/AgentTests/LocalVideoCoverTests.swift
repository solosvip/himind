import CoreGraphics
import Foundation
import ImageIO
import Shared
import Testing
@testable import Agent

// 拖进来的视频在列表卡片上的封面（第 01 张）。6 秒的测试视频：前 2 秒红、中间 2 秒绿、最后 2 秒蓝。
// 防：卡片一直是空底、缓存清掉以后再也出不来、放不了的给一个永远裂着的小图、做封面以前收进来的永远没有。
@Suite struct LocalVideoCoverTests {
    private static func listed(_ agent: TestAgent) async throws -> [WindowAPI.Item] {
        let reply = try await agent.get(WindowAPI.items + "?source=video")
        return try WindowAPI.decoder.decode(WindowAPI.Page.self, from: reply.data).items
    }

    /// 图正中间那一点的颜色
    private static func centre(_ data: Data) throws -> (red: Int, green: Int, blue: Int) {
        let source = try #require(CGImageSourceCreateWithData(data as CFData, nil))
        let image = try #require(CGImageSourceCreateImageAtIndex(source, 0, nil))
        let middle = try #require(image.cropping(to: CGRect(x: image.width / 2, y: image.height / 2, width: 1, height: 1)))
        var pixel = [UInt8](repeating: 0, count: 4)
        let context = try #require(CGContext(data: &pixel, width: 1, height: 1, bitsPerComponent: 8, bytesPerRow: 4,
                                             space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue))
        context.draw(middle, in: CGRect(x: 0, y: 0, width: 1, height: 1))
        return (Int(pixel[0]), Int(pixel[1]), Int(pixel[2]))
    }

    @Test("列表给一张视频配图和小图地址，小图现做、缓存清掉再做；放不了的不给")
    func cover() async throws {
        let agent = try await TestAgent.start()
        defer { agent.stop() }
        let data = try await FakeImageServer.scene.value
        let added = try await LocalFilesTests.added(agent, "色块.mp4", data)
        let item = try #require(try await Self.listed(agent).first)
        let media = try #require(item.media.first)
        #expect(item.media.count == 1 && media.kind == .video && media.width == 64 && media.height == 48)
        #expect(media.thumb == "himind://files/thumb/\(added.id)/1.webp?v=local-\(data.count)")
        let first = try await agent.get(LocalImagesTests.thumb(added.id, data))
        #expect(first.status == 200 && first.headers["content-type"] == "image/webp")
        let colour = try Self.centre(first.data)
        #expect(colour.red > 150 && colour.green < 100 && colour.blue < 100, "取的是第 1 秒那一帧（红的）：\(colour)")
        try FileManager.default.removeItem(at: agent.library.appending(path: "缓存/缩略图/\(added.id)"))
        #expect(try await agent.get(LocalImagesTests.thumb(added.id, data)).status == 200)

        _ = try await LocalFilesTests.added(agent, "打不开.avi", Data("不是视频".utf8))
        #expect(try await Self.listed(agent).first { $0.lead == "打不开" }?.media.isEmpty == true)
    }

    @Test("做封面以前收进来的视频：开后台补上配图；补过一回以后不再过")
    func old() async throws {
        let agent = try await TestAgent.start()
        _ = try await LocalFilesTests.added(agent, "色块.mp4", try await FakeImageServer.scene.value)
        let library = agent.library
        agent.stop(keepLibrary: true)
        let path = library.appending(path: "数据库/核心库.sqlite").path
        let forget = "DELETE FROM preview_media"
        try SQLite(path: path).script("\(forget); DELETE FROM settings WHERE key = '\(Library.localVideoCoversKey)';")

        let second = try await TestAgent.start(library: library)
        #expect(try second.rows("SELECT kind, width, height FROM preview_media") == [[.text("video"), .integer(64), .integer(48)]])
        second.stop(keepLibrary: true)

        try SQLite(path: path).script("\(forget);")
        let third = try await TestAgent.start(library: library)
        defer { third.stop() }
        #expect(try third.rows("SELECT COUNT(*) FROM preview_media") == [[.integer(0)]], "防：每回开后台都重算一遍")
    }
}
