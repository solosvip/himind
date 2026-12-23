import Foundation
import Testing
@testable import Agent

@Suite struct XLinkArticleTests {
    @Test("免费接口长文里的动图按官方字段生成 MP4 下载与正文引用")
    func articleGIF() throws {
        // FxEmbed/FxEmbed docs/specs/fxtwitter-openapi.json：ApiGif 的 variants 在 video_info 里。
        let article = try JSONValue.parse(Data(#"""
        {
          "title": "虚构长文",
          "content": {
            "blocks": [{"type": "atomic", "text": " ", "entityRanges": [{"offset": 0, "length": 1, "key": 0}]}],
            "entityMap": [{"key": "0", "value": {"type": "MEDIA", "data": {"mediaItems": [{"mediaId": "g1"}]}}}]
          },
          "media_entities": [{"media_id": "g1", "media_info": {
            "__typename": "ApiGif", "type": "animated_gif", "media_url_https": "https://pbs.twimg.com/g1.jpg",
            "video_info": {"variants": [{"content_type": "video/mp4", "bitrate": 0, "url": "https://video.twimg.com/tweet_video/g1.mp4"}]}
          }}]
        }
        """#.utf8))
        let contents = try contents(article)
        #expect(contents.files.contains { $0.kind == .clip && $0.url == "https://video.twimg.com/tweet_video/g1.mp4" })
        #expect(contents.text.contains("图片/1.mp4"))
    }

    @Test("免费接口长文的视频封面也保存，整段视频仍只留原帖链接")
    func videoCover() throws {
        let article = try JSONValue.parse(Data(#"""
        {
          "title": "有视频封面的虚构长文", "content": {"blocks": [], "entityMap": []},
          "cover_media": {"media_info": {
            "__typename": "ApiVideo", "type": "video", "media_url_https": "https://pbs.twimg.com/v1.jpg",
            "video_info": {"variants": [{"content_type": "video/mp4", "bitrate": 1000, "url": "https://video.twimg.com/v1.mp4"}]}
          }}
        }
        """#.utf8))
        let contents = try contents(article)
        #expect(contents.files.count == 1)
        #expect(contents.files.first?.kind == .image)
        #expect(contents.files.first?.url == "https://pbs.twimg.com/v1.jpg")
        #expect(contents.text.contains("![视频封面](图片/1.webp)"))
        #expect(contents.text.contains("[视频（在 X 上看）](https://x.com/tester/status/100)"))
    }

    private func contents(_ article: JSONValue) throws -> Contents {
        let remote = FakeXServer.tweet("100").setting(["article"], article)
        let normalized = try #require(XRemoteTweet.fx(remote))
        let capture = try XConversation.capture(CollectRequest(kind: .tweet, rootId: "100", raw: .object(["tweets": .array([normalized])])))
        return try capture.contents(capture.rawData([]), Date(), TimeZone(secondsFromGMT: 0)!, .none)
    }
}
