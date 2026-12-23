import Foundation
@testable import Agent

// 列表用的编造媒体；尺寸在原始数据里，没下载时也要看得到。
enum ListFixtures {
    static func tweet(_ id: String, handle: String = "tester", name: String = "列表样例作者", avatar: String? = nil, media: [JSONValue]) -> JSONValue {
        var tweet = FakeTweets.tweet(id, handle: handle, name: name).setting(["legacy", "extended_entities", "media"], .array(media))
        if let avatar { tweet = tweet.setting(["core", "user_results", "result", "avatar", "image_url"], .string(avatar)) }
        return tweet
    }
    static func photo(_ url: String, width: Int64, height: Int64) -> JSONValue {
        .object(["type": .string("photo"), "media_url_https": .string(url), "original_info": .object(["width": .int(width), "height": .int(height)])])
    }
    /// X 的视频（媒体下载第 03 张）：封面、各档 MP4（地址里写着宽x高）和码率、多长；X 还会给一档 m3u8，下载时不认它
    static func video(poster: String, variants: [(url: String, bitrate: Int64)], milliseconds: Int64 = 10_000,
                      width: Int64 = 1920, height: Int64 = 1080, link: String = "https://x.com/tester/status/100/video/1") -> JSONValue {
        .object([
            "type": .string("video"), "expanded_url": .string(link), "media_url_https": .string(poster),
            "original_info": .object(["width": .int(width), "height": .int(height)]),
            "video_info": .object([
                "duration_millis": .int(milliseconds),
                "variants": .array([.object(["content_type": .string("application/x-mpegURL"), "url": .string(poster + ".m3u8")])]
                    + variants.map { .object(["content_type": .string("video/mp4"), "bitrate": .int($0.bitrate), "url": .string($0.url)]) }),
            ]),
        ])
    }

    static func gif(_ url: String, width: Int64, height: Int64) -> JSONValue {
        .object(["type": .string("animated_gif"), "original_info": .object(["width": .int(width), "height": .int(height)]),
                 "video_info": .object(["variants": .array([.object(["content_type": .string("video/mp4"), "url": .string(url)])])])])
    }
}
