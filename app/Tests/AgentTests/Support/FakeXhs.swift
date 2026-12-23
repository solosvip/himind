import Foundation
@testable import Agent

/// 编的小红书笔记：字段照真页面的笔记表（2026-12-16 核对的结构），内容全是编的。插件交来的 raw 是 { note, comments }
enum FakeXhs {
    static let noteId = "6a0000000000000000000001"
    static let userId = "5f0000000000000000000001"
    /// 2026-12-15 20:00（上海）
    static let published: Int64 = 1_797_336_000_000
    static let fileIds = ["notes_pre_post/1040g0000000000000000001", "notes_pre_post/1040g0000000000000000002"]
    static let text = "周末去海边拍日落。\n第二行 *不是加粗*\n#海边日落[话题]# #周末去哪[话题]#"

    static func signed(_ fileId: String) -> String {
        "https://sns-webpic-qc.xhscdn.com/202612160800/0123456789abcdef0123456789abcdef/\(fileId)!nd_dft_wlteh_webp_3"
    }

    static func image(_ fileId: String, width: Int64 = 1080, height: Int64 = 1440, withFileId: Bool = true) -> JSONValue {
        var fields: [String: JSONValue] = [
            "width": .int(width), "height": .int(height), "livePhoto": .bool(false), "url": .string(""),
            "urlDefault": .string(signed(fileId)), "urlPre": .string(signed(fileId)),
            "infoList": .array([.object(["imageScene": .string("WB_PRV"), "url": .string(signed(fileId))]),
                                .object(["imageScene": .string("WB_DFT"), "url": .string(signed(fileId))])]),
        ]
        if withFileId { fields["fileId"] = .string(fileId) }
        return .object(fields)
    }

    /// 实况图（小红书这条线第 07 张，照 2026-12-18 存下的真数据的样子）：livePhoto 是 true，stream 里只有 EF4 有一档，
    /// masterUrl 是带签名的 sns-video，backupUrls 是带签名的 sns-bak（去掉签名照样取得到）；stream 给了就用给的
    static func livePhoto(_ fileId: String, clip: String, stream: JSONValue? = nil) -> JSONValue {
        guard case .object(var fields) = image(fileId) else { return .null }
        let signed = "?b=c5a3b2806741519f04&csig=n_hKk0n7jwZw4zwH"
        let one = JSONValue.object(["masterUrl": .string("https://sns-video-v4.xhscdn.com/stream/fake/\(clip).mp4" + signed),
                                    "backupUrls": .array([.string("https://sns-bak-v1.xhscdn.com/stream/fake/\(clip).mp4" + signed)]),
                                    "qualityType": .string("HD")])
        fields["livePhoto"] = .bool(true)
        fields["stream"] = stream ?? .object(["EF4": .array([one]), "EF5": .array([]), "EF6": .array([]), "EF7": .array([])])
        return .object(fields)
    }

    /// 实况图会动的那一段存的地址（不带签名的 sns-bak）
    static func liveClip(_ clip: String) -> String { "https://sns-bak-v1.xhscdn.com/stream/fake/\(clip).mp4" }

    static func comment(_ id: String, name: String, text: String, tags: [String] = [], likes: String = "12", replies: [JSONValue] = []) -> JSONValue {
        .object([
            "id": .string(id), "noteId": .string(noteId), "content": .string(text), "createTime": .int(published + 3_600_000),
            "ipLocation": .string("上海"), "likeCount": .string(likes), "showTags": .array(tags.map(JSONValue.string)), "pictures": .array([]),
            "userInfo": .object(["userId": .string("u-\(id)"), "nickname": .string(name), "image": .string("https://sns-avatar-qc.xhscdn.com/avatar/\(id)")]),
            "subComments": .array(replies),
        ])
    }

    static let comments: [JSONValue] = [
        comment("c1", name: "看海的人", text: "在哪个海边？", likes: "1.2万", replies: [comment("c2", name: "虚构的博主", text: "青岛的，傍晚去", tags: ["is_author"])]),
        comment("c3", name: "路人", text: "好看"),
    ]

    /// 视频笔记的一档（照 2026-12-16 真页面的字段）：宽高、大小（字节）、时长（毫秒）、带签名的 masterUrl、不带签名的 backupUrls 排第一个；
    /// bakSigned 是同一天晚上真页面的样子：sns-bak 的两个备用地址也带着签名
    static func stream(_ width: Int64, _ height: Int64, size: Int64, name: String, millis: Int64 = 15_400, backup: Bool = true,
                       bakSigned: Bool = false) -> JSONValue {
        let signed = "http://sns-video-qc.xhscdn.com/stream/fake/\(name).mp4?sign=0123456789abcdef&t=6a000000"
        let query = bakSigned ? "?b=c5a3b2806741519f04&csig=n_hKk0n7jwZw4zwH&oi=5157&trid=5244" : ""
        let baks = ["v1", "v6"].map { JSONValue.string("http://sns-bak-\($0).xhscdn.com/stream/fake/\(name).mp4" + query) }
        return .object([
            "width": .int(width), "height": .int(height), "size": .int(size), "duration": .int(millis), "format": .string("mp4"),
            "streamDesc": .string("WEB_\(height)"), "masterUrl": .string(signed),
            "backupUrls": .array(backup ? baks + [.string(signed)] : [.string(signed)]),
        ])
    }

    /// 真页面那一篇的样子：H.264 两档（720p 15MB、1080p 56MB）、HEVC 两档（720p 13MB、1080p 18MB），另两组空着
    static let streams: [String: JSONValue] = [
        "EF4": .array([stream(720, 1280, size: 15_000_000, name: "h264-720"), stream(1080, 1920, size: 56_000_000, name: "h264-1080")]),
        "EF5": .array([stream(720, 1280, size: 13_000_000, name: "hevc-720"), stream(1080, 1920, size: 18_000_000, name: "hevc-1080")]),
        "EF6": .array([]), "EF7": .array([]),
    ]

    /// 视频笔记的 video：capa、media.video 里是整篇的秒数
    static func video(_ streams: [String: JSONValue] = streams, seconds: Int64 = 15) -> JSONValue {
        .object(["capa": .object(["duration": .int(seconds)]),
                 "media": .object(["video": .object(["duration": .int(seconds)]), "stream": .object(streams)])])
    }

    /// 这一篇自己的分享凭证（带 + / =，看原文链接里转没转码）；原文链接照它拼成 noteUrl
    static let shareToken = "CBfakeNote+token/="
    static var noteUrl: String { "https://www.xiaohongshu.com/explore/\(noteId)?xsec_token=CBfakeNote%2Btoken%2F%3D&xsec_source=pc_feed" }

    static func note(type: String = "normal", title: String = "虚构的海边日落", images: [JSONValue]? = nil, location: String? = "山东",
                     comments: [JSONValue] = comments, video: JSONValue? = nil, token: String? = shareToken) -> JSONValue {
        var note: [String: JSONValue] = [
            "noteId": .string(noteId), "type": .string(type), "title": .string(title), "desc": .string(text),
            "time": .int(published), "lastUpdateTime": .int(published),
            "user": .object(["userId": .string(userId), "nickname": .string("虚构的博主"), "avatar": .string("https://sns-avatar-qc.xhscdn.com/avatar/me")]),
            "interactInfo": .object(["likedCount": .string("3.4万"), "collectedCount": .string("890"),
                                     "commentCount": .string("2"), "shareCount": .string("5")]),
            "tagList": .array([.object(["id": .string("t1"), "name": .string("海边日落"), "type": .string("topic")]),
                               .object(["id": .string("t2"), "name": .string("周末去哪"), "type": .string("topic")])]),
            "atUserList": .array([]),
            "imageList": .array(images ?? fileIds.map { image($0) }),
        ]
        if let location { note["ipLocation"] = .string(location) }
        if let video { note["video"] = video }
        if let token { note["xsecToken"] = .string(token) }
        return .object(["note": .object(note), "comments": .array(comments)])
    }

    /// 插件照第 2 版发来的收件请求
    static func collect(_ action: String = "save", rootId: String = noteId, kind: String = "note", raw: JSONValue = note()) -> JSONValue {
        .object([
            "version": .int(PluginProtocol.version),
            "source": .string(Source.xhs.id),
            "action": .string(action),
            "page_url": .string("https://www.xiaohongshu.com/explore/\(noteId)"),
            "root": .object(["kind": .string(kind), "id": .string(rootId), "url": .string("https://www.xiaohongshu.com/explore/\(noteId)")]),
            "raw": raw,
            "captured_at": .string("2026-12-16T01:00:00Z"),
        ])
    }

    static func original(_ fileId: String) -> String { XhsNote.imageHost + fileId }

    /// 检查用的来源名单：小红书的原图从本机的假图片服务取（imageHost 是它的 url("/")），图片编号写成「photo/宽x高」，假图片服务照它出图
    static func sources(imageHost: String) -> [Source] {
        let xhs = Source.xhs
        let local = Source(id: xhs.id, folder: xhs.folder, images: xhs.images, videos: xhs.videos, remoteUntilStored: xhs.remoteUntilStored,
                           platform: xhs.platform, adapter: XhsAdapter(imageHost: imageHost))
        return Source.all.map { $0.id == xhs.id ? local : $0 }
    }
}
