import Foundation
@testable import Agent

/// 编的 YouTube 视频：字段照插件从播放器那份、页面数据、评论那几份拼的（YouTube这条线第 03 张，YouTubeVideo 写着），内容全是编的。
/// 插件交来的 raw 是 { video, captions, comments }；字幕是播放器要回来的 json3 原样
enum FakeYouTube {
    static let videoId = "fakeVid0001"
    static let channelId = "UCfakechannel0000000001"
    static let handle = "made_up_channel"
    static let url = "https://www.youtube.com/watch?v=\(videoId)"
    static let thumbnail = "https://i.ytimg.com/vi/\(videoId)/maxresdefault.jpg"
    /// 2026-12-15 20:00（上海），毫秒
    static let published: Int64 = 1_797_336_000_000

    static let description = "How I take notes with *tiny* models.\n\n# Links\nhttps://example.com/notes"

    static func video(title: String = "Small models for notes", description: String = description, extra: [String: JSONValue] = [:]) -> JSONValue {
        var fields: [String: JSONValue] = [
            "id": .string(videoId), "title": .string(title), "description": .string(description),
            "channel_id": .string(channelId), "channel": .string("Made Up Channel"), "handle": .string("@" + handle),
            "avatar": .string("https://yt3.ggpht.com/fake-channel-avatar"), "published": .int(published), "duration": .int(754),
            "views": .int(12_345), "likes": .int(678), "category": .string("Education"), "language": .string("en"),
            "thumbnail": .string(thumbnail), "width": .int(1280), "height": .int(720), "embeddable": .bool(true), "shorts": .bool(false),
            "chapters": .array([
                .object(["start": .int(0), "title": .string("Intro")]),
                .object(["start": .int(65), "title": .string("Why small")]),
            ]),
        ]
        for (key, value) in extra { fields[key] = value }
        return .object(fields)
    }

    /// json3 的一行：开始、持续（毫秒），几截字
    static func event(_ start: Int64, _ duration: Int64, _ pieces: [String]) -> JSONValue {
        .object(["tStartMs": .int(start), "dDurationMs": .int(duration), "segs": .array(pieces.map { .object(["utf8": .string($0)]) })])
    }

    /// 人工字幕：两句话，第一句分在两行里；中间夹一个只有换行的 event
    static let events: [JSONValue] = [
        event(0, 1_500, ["Small models are"]),
        event(1_500, 1_500, ["fine for notes."]),
        .object(["tStartMs": .int(3_000), "aAppend": .int(1), "segs": .array([.object(["utf8": .string("\n")])])]),
        event(3_200, 2_000, ["They run ", "on a laptop."]),
    ]

    static func captions(kind: String = "manual", events: [JSONValue] = events) -> JSONValue {
        .object(["language": .string("en"), "kind": .string(kind), "name": .string("English"), "events": .array(events)])
    }

    static func comment(_ id: String, parent: String? = nil, author: String, text: String, likes: Int64 = 12, replies: Int64 = 0,
                        owner: Bool = false) -> JSONValue {
        var fields: [String: JSONValue] = [
            "id": .string(id), "author": .string(author), "channel_id": .string("UC" + id.replacingOccurrences(of: ".", with: "_")),
            "avatar": .string("https://yt3.ggpht.com/fake-\(id)"), "published": .string("1个月前"), "likes": .int(likes),
            "replies": .int(replies), "by_owner": .bool(owner), "text": .string(text),
        ]
        if let parent { fields["parent"] = .string(parent) }
        return .object(fields)
    }

    /// 页面上显示的评论，照页面先后平铺：c1 下面频道主回了一条（一共 3 条回复，展开了 1 条）；c2 另起一条，两行字
    static let comments: [JSONValue] = [
        comment("Ugc1", author: "@curious_viewer", text: "Which model is it?", likes: 1_000, replies: 3),
        comment("Ugc1.r1", parent: "Ugc1", author: "@" + handle, text: "The *tiny* one.", likes: 152, owner: true),
        comment("Ugc2", author: "@another_viewer", text: "Thanks!\nVery clear.", likes: 0),
    ]

    static func raw(video: JSONValue = video(), captions: JSONValue? = captions(), comments: [JSONValue] = comments) -> JSONValue {
        var fields: [String: JSONValue] = ["video": video, "comments": .array(comments)]
        if let captions { fields["captions"] = captions }
        return .object(fields)
    }

    /// 插件照第 2 版发来的收件请求
    static func collect(_ action: String = "save", rootId: String = videoId, kind: String = "video", raw: JSONValue = raw()) -> JSONValue {
        .object([
            "version": .int(PluginProtocol.version),
            "source": .string(Source.youtube.id),
            "action": .string(action),
            "page_url": .string(url),
            "root": .object(["kind": .string(kind), "id": .string(rootId), "url": .string(url)]),
            "raw": raw,
            "captured_at": .string("2026-12-17T01:00:00Z"),
        ])
    }
}
