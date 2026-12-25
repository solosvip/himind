import Foundation
@testable import Agent

/// 编的 Instagram 帖子：字段照 2026-12-24 不登录的公开帖子核对过的样子，内容全是编的。插件交来的 raw 是 { media, comments }。
/// 图和视频的地址带签名（oe 是十六进制的过期时间），同一张图每回给的都不一样：signed 的 round 换一个数就是又抓了一回
enum FakeIns {
    static let code = "Dmadeup0001"
    static let userId = "50000000001"
    static let handle = "madeup_harbor"
    /// 2026-12-15 20:00（上海）
    static let published: Int64 = 1_797_336_000
    static let text = "港口的清晨。\n第二行 *不是加粗*\n#海边日落 #周末去哪 #海边日落"
    static let host = "https://scontent-xyz1-1.cdninstagram.com"

    /// 带签名的地址；days 是从检查的「现在」起几天后过期
    static func signed(_ path: String, host: String = host, round: Int = 1, days: Double = 4) -> String {
        let expires = Int(TestAgent.now.timeIntervalSince1970 + days * 86_400)
        return "\(host)\(path)?stp=dst-jpg_e35&_nc_cat=\(round)&oh=00_made\(round)&oe=\(String(expires, radix: 16, uppercase: true))"
    }

    struct Taken {
        var host = FakeIns.host
        var round = 1
        var days = 4.0

        func url(_ path: String) -> String { FakeIns.signed(path, host: host, round: round, days: days) }

        /// 一张图：候选几档不写多大，头一个最大（不登录的页面就是这样）
        func photo(_ pk: String, _ path: String, width: Int64 = 1080, height: Int64 = 1350) -> [String: JSONValue] {
            let candidates = [path, "/photo/320x400.jpg"].map { JSONValue.object(["url": .string(url($0))]) }
            return ["pk": .string(pk), "id": .string("\(pk)_\(FakeIns.userId)"), "media_type": .int(1), "original_width": .int(width),
                    "original_height": .int(height), "image_versions2": .object(["candidates": .array(candidates)]),
                    "accessibility_caption": .string("编的图片说明")]
        }

        /// 一段视频：封面和一张图一样，另有几档视频和分轨清单
        func video(_ pk: String, cover: String, _ path: String, sound: Bool = true) -> [String: JSONValue] {
            var fields = photo(pk, cover, width: 720, height: 1280)
            fields["media_type"] = .int(2)
            fields["has_audio"] = .bool(sound)
            fields["video_versions"] = .array([(101, path), (103, "/vid/360x640/small.mp4")].map { type, path in
                .object(["type": .int(type), "url": .string(url(path))])
            })
            fields["video_dash_manifest"] = .string(#"<?xml version="1.0"?><MPD type="static" mediaPresentationDuration="PT1M4.65052S"></MPD>"#)
            return fields
        }

        func comment(_ pk: String, _ name: String, _ text: String, by user: String? = nil, parent: String? = nil, likes: Int64 = 3,
                     replies: Int64 = 0) -> JSONValue {
            .object(["pk": .string(pk), "text": .string(text), "created_at": .int(FakeIns.published + 3_600), "comment_like_count": .int(likes),
                     "child_comment_count": .int(replies), "parent_comment_id": parent.map(JSONValue.string) ?? .null, "has_liked_comment": .bool(true),
                     "user": .object(["pk": .string(user ?? "6000000\(pk)"), "username": .string(name),
                                      "profile_pic_url": .string(url("/photo/6\(pk)x60.jpg"))])])
        }

        /// 整条：media 是里面的几张；一张的摊在最外层，几张的放进 carousel_media
        func post(_ media: [[String: JSONValue]], text: String? = FakeIns.text, type: String? = nil, comments: [JSONValue]? = nil,
                  extra: [String: JSONValue] = [:]) -> JSONValue {
            var post: [String: JSONValue] = media.count == 1 ? media[0] : photo("7000000000000000001", "/photo/1080x1350.jpg")
            if media.count > 1 {
                post["media_type"] = .int(8)
                post["carousel_media"] = .array(media.map(JSONValue.object))
            }
            post["code"] = .string(FakeIns.code)
            post["product_type"] = .string(type ?? (media.count > 1 ? "carousel_container" : "feed"))
            post["taken_at"] = .int(FakeIns.published)
            post["caption"] = text.map { .object(["text": .string($0), "pk": .string("18000000000000001")]) } ?? .null
            post["user"] = .object(["pk": .string(FakeIns.userId), "username": .string(FakeIns.handle), "full_name": .string("虚构的港口"),
                                    "profile_pic_url": .string(url("/photo/150x150.jpg")), "friendship_status": .object(["following": .bool(true)])])
            post["coauthor_producers"] = .array([.object(["pk": .string("50000000002"), "username": .string("madeup_boat")])])
            post["location"] = .object(["pk": .int(1), "name": .string("虚构港"), "lat": .double(1.5), "lng": .double(2.5)])
            post["like_count"] = .int(3_400)
            post["comment_count"] = .int(12)
            // 和看的人有关的、统计用的：不能存
            post["has_liked"] = .bool(true)
            post["has_viewer_saved"] = .bool(true)
            post["organic_tracking_token"] = .string("made-up-token")
            for (key, value) in extra { post[key] = value }
            return .object(["media": .object(post), "comments": .array(comments ?? [
                comment("11", "madeup_reader", "在哪个港口？", replies: 3),
                comment("12", FakeIns.handle, "虚构港，早上去", by: FakeIns.userId, parent: "11", likes: 0),
                comment("13", "madeup_passer", "好看"),
            ])])
        }

        /// 三张：图、视频、图
        func mixed(comments: [JSONValue]? = nil) -> JSONValue {
            post([photo("7000000000000000011", "/photo/1080x1350.jpg"), video("7000000000000000012", cover: "/photo/720x1280.jpg", "/vid/720x1280/a.mp4"),
                  photo("7000000000000000013", "/photo/1080x1080.jpg", height: 1080)], comments: comments)
        }

        func reel(sound: Bool = true) -> JSONValue {
            post([video("7000000000000000021", cover: "/photo/720x1280.jpg", "/vid/720x1280/a.mp4", sound: sound)], type: "clips",
                 extra: ["play_count": .int(56_000), "clips_metadata": .object(["music_info": .object(["music_asset_info": .object(["title": .string("虚构的浪"),
                    "display_artist": .string("虚构乐队"), "audio_cluster_id": .string("1")])])])])
        }
    }

    static func collect(_ action: String = "save", rootId: String = code, kind: String = "post", raw: JSONValue) -> JSONValue {
        .object([
            "version": .int(PluginProtocol.version),
            "source": .string(Source.ins.id),
            "action": .string(action),
            "page_url": .string("https://www.instagram.com/p/\(code)/?igsh=made-up-share"),
            "root": .object(["kind": .string(kind), "id": .string(rootId), "url": .string("https://www.instagram.com/p/\(code)/")]),
            "raw": raw,
            "captured_at": .string("2026-12-16T01:00:00Z"),
        ])
    }

    /// 检查用的来源名单：图和视频从本机的假图片服务取
    static var sources: [Source] {
        let ins = Source.ins
        let local = Source(id: ins.id, folder: ins.folder, images: ins.images, videos: ins.videos, remoteUntilStored: ins.remoteUntilStored,
                           expires: ins.expires, adapter: InsAdapter(allowsLocal: true))
        return Source.all.map { $0.id == ins.id ? local : $0 }
    }

    static func address(_ key: String, video: Bool = false) -> String { "https://www.instagram.com/p/\(code)/#\(key)\(video ? ".mp4" : "")" }
}
