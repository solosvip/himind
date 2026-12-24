import Foundation
import Testing
@testable import Shared

@Suite struct ListImageTests {
    @Test("两种列表图地址能来回转，版本控制缓存") func addresses() throws {
        let thumb = try #require(ListImage(url: URL(string: "himind://files/thumb/12/1.webp?v=1731301234")!))
        #expect(thumb.target == .thumb(item: 12, name: "1.webp"))
        #expect(thumb.requestPath == "/v1/files/thumb/12/1.webp?v=1731301234")
        #expect(thumb.url.absoluteString == "himind://files/thumb/12/1.webp?v=1731301234")
        #expect(thumb.cacheControl.contains("immutable"))
        let avatar = try #require(ListImage(url: URL(string: "himind://files/avatar/x/123456")!))
        #expect(avatar.target == .avatar(source: "x", author: "123456"))
        #expect(avatar.cacheControl == "no-store")
        let cover = try #require(ListImage(url: URL(string: "himind://files/cover/12/own-1731301234")!))
        #expect(cover.target == .cover(item: 12, name: "own-1731301234") && cover == ListImage.cover(item: 12, name: "own-1731301234"))
        #expect(cover.contentType == "image/webp" && ListImage.cover(item: 12, name: "现用") == nil)
    }

    @Test("路径、主机、端口和查询只认约定的样子", arguments: [
        "himind://files/thumb/0/1.webp", "himind://files/thumb/1/1.mp4", "himind://files/thumb/1/%2fetc%2fpasswd",
        "himind://files/thumb/1/%2e%2e", "himind://files/cover/0/original", "himind://files/cover/1/%2e%2e", "himind://files/cover/1/a%2fb",
        "himind://files/avatar/x/..", "himind://files/avatar/x/%2fsecret",
        "himind://files/avatar/x/a?extra=1", "himind://files/avatar/x/a?v=", "himind://files/avatar/x/a?v=1&v=2",
        "himind://files:80/thumb/1/1.webp", "himind://user@files/thumb/1/1.webp", "http://files/thumb/1/1.webp",
        "himind://app/thumb/1/1.webp", "himind://files/thumb/1/1.webp#secret", "himind://files/thumb/1//1.webp",
    ]) func invalid(_ value: String) { #expect(ListImage(url: URL(string: value)!) == nil) }

    @Test("旧列表消息没有新字段仍能读，未知和零按约定写 null") func legacyItems() throws {
        let data = Data(#"{"id":1,"source":"x","url":"https://x.com/a/status/1","author_handle":"a","lead":"旧收藏","saved_at":"2026-11-10T01:00:00Z","published_at":"2026-11-10T01:00:00Z"}"#.utf8)
        let item = try WindowAPI.decoder.decode(WindowAPI.Item.self, from: data)
        #expect(item.authorName == "a" && item.avatar == nil && item.media.isEmpty && item.stats == nil)
        let written = try #require(JSONSerialization.jsonObject(with: WindowAPI.encoder.encode(item)) as? [String: Any])
        #expect(written["avatar"] is NSNull && written["stats"] is NSNull)
        let stats = try #require(JSONSerialization.jsonObject(with: WindowAPI.encoder.encode(WindowAPI.Stats(likes: 0))) as? [String: Any])
        #expect(stats["likes"] as? Int == 0 && stats["views"] is NSNull)
    }
}
