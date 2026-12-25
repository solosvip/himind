import Foundation

/// 插件交来的一条 Instagram 只留这几样（Instagram这条线第 02 张）：网页手里那一份还夹着看的人赞没赞过、存没存过、
/// 和作者互相关注没有、统计用的记号，一样都不写进资料库。写法是「叫这个名字的一层里面留哪几样」，一串的每一个照这一串的名字算；没写到的整层照留。
enum InsKeep {
    private static let person = ["pk", "id", "username", "full_name", "profile_pic_url", "is_verified"]
    private static let picture = ["pk", "id", "media_type", "original_width", "original_height", "image_versions2", "display_uri",
                                  "video_versions", "video_duration", "video_dash_manifest", "has_audio", "accessibility_caption"]
    private static let music = ["music_info", "original_sound_info"]

    private static let keys: [String: [String]] = [
        "raw": ["media", "comments"],
        "media": picture + ["code", "product_type", "taken_at", "caption", "user", "coauthor_producers", "location", "like_count", "comment_count",
                            "play_count", "view_count", "like_and_view_counts_disabled", "carousel_media", "clips_metadata", "music_metadata"],
        "carousel_media": picture,
        "image_versions2": ["candidates"],
        "candidates": ["url", "width", "height"],
        "video_versions": ["url", "width", "height", "type"],
        "caption": ["text"],
        "user": person,
        "coauthor_producers": person,
        "ig_artist": person,
        "location": ["pk", "name"],
        "clips_metadata": music,
        "music_metadata": music,
        "music_info": ["music_asset_info"],
        "music_asset_info": ["title", "display_artist"],
        "original_sound_info": ["original_audio_title", "ig_artist"],
        "comments": ["pk", "id", "text", "created_at", "comment_like_count", "child_comment_count", "parent_comment_id", "user"],
    ]

    static func trimmed(_ value: JSONValue, as name: String = "raw") -> JSONValue {
        if let list = value.array { return .array(list.map { trimmed($0, as: name) }) }
        guard case .object(let fields) = value else { return value }
        let wanted = keys[name].map(Set.init)
        return .object(fields.reduce(into: [:]) { kept, field in
            if field.value != .null, wanted?.contains(field.key) ?? true { kept[field.key] = trimmed(field.value, as: field.key) }
        })
    }
}
