import Foundation
@testable import Agent

/// 编的抖音作品：字段照真页面自己要来的作品详情和评论（2026-12-17 核对的结构，抖音这条线第 02 张），内容全是编的。插件交来的 raw 是 { aweme, comments }
enum FakeDouyin {
    static let awemeId = "7700000000000000001"
    static let uid = "100000000001"
    static let secUid = "MS4wLjABAAAAfakeAuthor0000000000000000000000001"
    /// 2026-12-15 20:00（上海）
    static let published: Int64 = 1_797_336_000
    static let videoUri = "v0200fg10000fake0000000000000001"
    static var play: String { DouyinAweme.playHost + videoUri }

    /// 检查用的来源名单：抖音的视频从本机的假视频服务取（playHost 是它的 url("/vid/1080x1920/")，地址就是它后面接视频编号）
    static func sources(playHost: String) -> [Source] {
        let douyin = Source.douyin
        let local = Source(id: douyin.id, folder: douyin.folder, images: douyin.images, videos: douyin.videos, remoteUntilStored: douyin.remoteUntilStored,
                           platform: douyin.platform, adapter: DouyinAdapter(playHost: playHost))
        return Source.all.map { $0.id == douyin.id ? local : $0 }
    }
    static let cover = "https://p3-pc-sign.douyinpic.com/obj/tos-cn-i-dy/fakecover0001?lk3s=138a59ce&x-expires=1798714800&x-signature=fake%3D"
    static let avatar = "https://p3-pc.douyinpic.com/aweme/100x100/aweme-avatar/fake-me.jpeg?from=327834062"
    static let text = "虚构的山里露营 第一次带猫去露营，*它* 比我还兴奋。\n第二行 #露营 #带猫出门"

    /// 作品详情里的一张图：地址都带签名，页面写的宽高（dynamic_cover 写的不准，真图是竖的）
    static func image(_ url: String, width: Int64 = 720, height: Int64 = 720) -> JSONValue {
        .object(["uri": .string("fake"), "url_list": .array([.string(url), .string(url.replacingOccurrences(of: "p3-", with: "p9-"))]),
                 "width": .int(width), "height": .int(height)])
    }

    /// 作品的 video：只带视频编号的 play_addr（另有几个带签名的地址）、几档清晰度、时长（毫秒）、几种封面
    static func video(uri: String? = videoUri, millis: Int64 = 749_310, width: Int64 = 1080, height: Int64 = 1920, covers: Bool = true) -> JSONValue {
        var addr: [String: JSONValue] = [
            "url_list": .array([.string("https://v26-web.douyinvod.com/fake/video/tos/cn/?a=6383&sign=1"),
                                .string("https://www.douyin.com/aweme/v1/play/?video_id=\(uri ?? "")&line=0&sign=1")]),
            "width": .int(width), "height": .int(height), "data_size": .int(152_168_605),
        ]
        if let uri { addr["uri"] = .string(uri) }
        var fields: [String: JSONValue] = [
            "play_addr": .object(addr), "duration": .int(millis), "width": .int(width), "height": .int(height), "ratio": .string("default"),
            "bit_rate": .array([.object(["gear_name": .string("normal_1080_0"), "play_addr": .object(addr)])]),
        ]
        if covers {
            fields["dynamic_cover"] = image(cover)
            fields["origin_cover"] = image("https://p3-pc-sign.douyinpic.com/tos-cn-p-0015/fakeframe~tplv-dy-360p.jpeg?x-expires=1", width: 360, height: 640)
            fields["cover"] = image("https://p3-pc-sign.douyinpic.com/image-cut-tos-priv/fakecut~tplv-dy-resize-origshort-autoq-75:330.jpeg?x-expires=1")
        }
        return .object(fields)
    }

    static func comment(_ id: String, name: String, text: String, uid: String = "200000000001", replies: [JSONValue]? = nil) -> JSONValue {
        var fields: [String: JSONValue] = [
            "cid": .string(id), "aweme_id": .string(awemeId), "text": .string(text), "create_time": .int(published + 3_600),
            "digg_count": .int(768), "ip_label": .string("湖南"), "label_text": .string(""), "reply_comment_total": .int(Int64(replies?.count ?? 0)),
            "user": .object(["uid": .string(uid), "sec_uid": .string("MS4wLjABAAAAfake-\(id)"), "nickname": .string(name),
                             "avatar_thumb": .object(["url_list": .array([.string("https://p3-pc.douyinpic.com/aweme/100x100/fake-\(id).jpeg")])])]),
        ]
        fields["reply_comment"] = replies.map(JSONValue.array) ?? .null
        return .object(fields)
    }

    static let comments: [JSONValue] = [
        comment("c1", name: "看山的人", text: "在哪个营地？", replies: [comment("c2", name: "虚构的博主", text: "浙江安吉的", uid: uid)]),
        comment("c3", name: "路人", text: "猫好乖"),
    ]

    static func aweme(title: String? = "虚构的山里露营", text: String = text, video: JSONValue = video(), images: [JSONValue]? = nil,
                      comments: [JSONValue] = comments) -> JSONValue {
        var aweme: [String: JSONValue] = [
            "aweme_id": .string(awemeId), "desc": .string(text), "create_time": .int(published), "aweme_type": .int(0),
            "author": .object(["uid": .string(uid), "sec_uid": .string(secUid), "nickname": .string("虚构的博主"), "unique_id": .string("fakeblogger"),
                               "avatar_thumb": .object(["url_list": .array([.string(avatar)])])]),
            "statistics": .object(["digg_count": .int(34_000), "collect_count": .int(890), "comment_count": .int(2_637), "share_count": .int(55)]),
            "text_extra": .array([.object(["hashtag_name": .string("露营"), "type": .int(1)]), .object(["hashtag_name": .string("带猫出门"), "type": .int(1)])]),
            "video": video, "duration": .int(749_310), "images": images.map(JSONValue.array) ?? .null,
        ]
        if let title { aweme["item_title"] = .string(title) }
        return .object(["aweme": .object(aweme), "comments": .array(comments)])
    }

    static let photoId = "7700000000000000101"
    /// 图文作品的三张图（真页面上的地址都带签名、一个月左右过期）
    static let photos = (1...3).map {
        "https://p3-pc-sign.douyinpic.com/tos-cn-p-0015c000-ce/fakephoto\($0)~tplv-dy-aweme-images-v2:3000:3000:q75.webp?x-expires=1&x-signature=f"
    }

    /// 第一张图会动的那一段的视频编号（实况图，小红书这条线第 07 张）
    static let clipId = "v0d00fg10000fakeclip00000000001"

    /// 图文作品的第几张图；clip 是它会动的那一段（images[].video），nil 是不会动的
    static func photo(_ index: Int, clip: JSONValue? = nil) -> JSONValue {
        var one: [String: JSONValue] = ["uri": .string("fake\(index)"), "url_list": .array([.string(photos[index])]), "width": .int(index == 0 ? 2560 : 1080),
                                        "height": .int(1440), "clip_type": .int(clip == nil ? 2 : 4)]
        if let clip { one["video"] = clip }
        return .object(one)
    }

    /// 图文作品（第 06 张，2026-12-17 照真页面核对的结构）：images 一张张图（第一张带一小段会动的，实况那种），带背景音乐；
    /// video 是抖音拿图和音乐拼的那一段（有 play_addr，不当视频）
    static func photoPost(images: [JSONValue]? = nil, music: JSONValue? = nil, comments: [JSONValue] = comments) -> JSONValue {
        let clip = JSONValue.object(["play_addr": .object(["uri": .string(clipId), "url_list": .array([])]), "duration": .int(1_500)])
        let shown: [JSONValue] = images ?? photos.indices.map { photo($0, clip: $0 == 0 ? clip : nil) }
        guard case .object(var whole) = aweme(title: "虚构的周末书店", text: "虚构的周末书店 三家小店，一家比一家安静\n第二行 #书店 #周末去哪", comments: comments),
              case .object(var fields) = whole["aweme"] else { return .null }
        fields["aweme_id"] = .string(photoId)
        fields["aweme_type"] = .int(68)
        fields["images"] = .array(shown)
        fields["duration"] = .int(0)
        fields["video"] = video(uri: "v0300fg10000fakeslides0000000001", millis: 0)
        fields["music"] = music ?? .object(["title": .string("虚构的午后"), "author": .string("虚构乐队"), "id_str": .string("7600000000000000001")])
        whole["aweme"] = .object(fields)
        return .object(whole)
    }

    /// 插件照第 2 版发来的图文作品
    static func collectPhotos(_ action: String = "save", raw: JSONValue = photoPost()) -> JSONValue {
        .object([
            "version": .int(PluginProtocol.version),
            "source": .string(Source.douyin.id),
            "action": .string(action),
            "page_url": .string("https://www.douyin.com/note/\(photoId)"),
            "root": .object(["kind": .string("note"), "id": .string(photoId), "url": .string("https://www.douyin.com/note/\(photoId)")]),
            "raw": raw,
            "captured_at": .string("2026-12-17T01:00:00Z"),
        ])
    }

    /// 插件照第 2 版发来的收件请求
    static func collect(_ action: String = "save", rootId: String = awemeId, kind: String = "video", raw: JSONValue = aweme()) -> JSONValue {
        .object([
            "version": .int(PluginProtocol.version),
            "source": .string(Source.douyin.id),
            "action": .string(action),
            "page_url": .string("https://www.douyin.com/video/\(awemeId)"),
            "root": .object(["kind": .string(kind), "id": .string(rootId), "url": .string("https://www.douyin.com/video/\(awemeId)")]),
            "raw": raw,
            "captured_at": .string("2026-12-17T01:00:00Z"),
        ])
    }
}
