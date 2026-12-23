import Foundation

// 把免费接口里的配图转成 XMedia 已经会读的实体；图片编号和下载仍由 XMarkdown / Downloads 管。
enum XRemoteMedia {
    static func fx(_ media: JSONValue, tweetURL: String) -> [JSONValue] {
        let all = media["all"].array ?? ((media["photos"].array ?? []) + (media["videos"].array ?? []))
        return all.compactMap { item in
            guard let type = item["type"].string, let url = item["url"].string else { return nil }
            let size = JSONValue.object(["width": item["width"], "height": item["height"]])
            if type == "photo" { return .object(["type": .string("photo"), "media_url_https": .string(url), "original_info": size]) }
            guard type == "video" || type == "gif" else { return nil }
            let variants = (item["formats"].array ?? []).filter { $0["container"].string == "mp4" }.map { file in
                JSONValue.object(["content_type": .string("video/mp4"), "url": file["url"], "bitrate": file["bitrate"]])
            }
            // 视频多长（秒），算各档大小用（媒体下载第 03 张）
            let duration: JSONValue = item["duration"].number.map { .int(Int64(($0 * 1000).rounded())) } ?? .null
            return .object([
                "type": .string(type == "gif" ? "animated_gif" : "video"),
                "original_info": size,
                "media_url_https": item["thumbnail_url"], "expanded_url": .string(tweetURL),
                "video_info": .object(["duration_millis": duration, "variants": .array(variants.isEmpty ? [
                    .object(["content_type": .string("video/mp4"), "url": .string(item["transcode_url"].string ?? url)]),
                ] : variants)]),
            ])
        }
    }
}
