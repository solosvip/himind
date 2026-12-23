import Foundation
import Shared

/// YouTube 的收件适配器（YouTube这条线第 03 张）：一个视频是一条收藏，按视频编号认（视频页、Shorts 存的是同一条）。
/// 作者编号用频道编号（UC 开头那串，频道改名、改 @handle 都不变），名字用 @handle（文件夹 收藏/YouTube/@handle/），没有 handle 的用频道名。
/// 评论是页面上已经显示的（插件不另去要），频道主回的标出来。字幕存进视频文字（captions），没拿到字幕的照样收（详情里写没有字幕）。
/// 重新抓取照这一回的换掉（评论、播放数、字幕以最新的为准）。
struct YouTubeAdapter: SourceAdapter {
    func capture(_ request: CollectRequest) throws(Rejection) -> Capture {
        guard request.kind == .video else { throw .badRequest("YouTube 的收件请求只能是视频") }
        let video = try YouTubeVideo(request.raw)
        guard request.rootId == video.id else { throw .badRequest("收件请求的编号和 YouTube 视频的编号对不上") }
        let file: JSONValue = .object([
            "version": .int(1),
            "source": .string(Source.youtube.id),
            "id": .string(video.id),
            "page_url": .string(request.pageURL),
            "captured_at": .string(request.capturedAt),
            "raw": request.raw,
        ])
        return Capture(source: .youtube, sourceId: video.id, action: request.action, url: video.url,
                       authorId: video.channelId, authorHandle: video.handle.isEmpty ? YouTubeContents.channelName(video) : video.handle,
                       published: video.published, lead: video.title, leadFallback: "视频", memberIds: [video.id],
                       // 重新抓取照这次的换掉：新显示出来的评论、字幕、播放数以最新的为准
                       rawData: { _ in file },
                       contents: { raw, saved, timeZone, annotations in
                           YouTubeContents.render(try YouTubeVideo(raw["raw"]), saved: saved, timeZone: timeZone, annotations: annotations)
                       })
    }

    func contents(_ raw: JSONValue, saved: Date, timeZone: TimeZone, annotations: Annotations) throws -> Contents {
        YouTubeContents.render(try YouTubeVideo(raw["raw"]), saved: saved, timeZone: timeZone, annotations: annotations)
    }

    /// 能删的评论（第 11 张工单那一套）：照页面先后平铺，频道主写的算作者本人
    func comments(in raw: JSONValue) -> [Source.Comment]? {
        guard let video = try? YouTubeVideo(raw["raw"]) else { return nil }
        func flat(_ comments: [YouTubeVideo.Comment]) -> [Source.Comment] {
            comments.flatMap { [Source.Comment(id: $0.id, byAuthor: $0.byOwner)] + flat($0.replies) }
        }
        return flat(video.comments)
    }

    /// 只拿掉这几条自己；回它们的照留（挂不回去的当最外层，YouTubeVideo.tree）
    func removing(_ ids: Set<String>, from raw: JSONValue) -> JSONValue {
        guard !ids.isEmpty, case .object(var file) = raw, case .object(var inner) = file["raw"] ?? .null,
              let comments = inner["comments"]?.array else { return raw }
        inner["comments"] = .array(comments.filter { !ids.contains($0["id"].string ?? "") })
        file["raw"] = .object(inner)
        return .object(file)
    }

    /// 频道页：按频道编号（handle 能改，编号不变）
    func authorURL(id: String, handle: String) -> String { YouTubeVideo.host + "/channel/" + id }

    /// 视频文字只来自字幕，不另转写（Source.captions）；列出视频是给整理、翻译视频文字用：整理时交给模型看标题、简介认人名和专有名词。
    /// 窗口说是哪个视频用视频编号（视频不是 视频/ 里的文件）
    func speechVideos(in raw: JSONValue) -> [SpeechVideo] {
        guard let video = try? YouTubeVideo(raw["raw"]) else { return [] }
        return [SpeechVideo(url: video.url, name: video.id, post: TranscriptTidier.Post(author: YouTubeContents.channelName(video), text: video.description,
                                                                         title: video.title, place: .youtube))]
    }

    /// 视频不下进资料库，导出时用 YouTube 工具现下（YouTube这条线第 09 张）
    func onlineVideo(in raw: JSONValue) -> OnlineVideo? {
        guard let video = try? YouTubeVideo(raw["raw"]) else { return nil }
        return OnlineVideo(page: video.url, embed: YouTubeContents.videoLine, portrait: video.height > video.width)
    }

    /// 详情（YouTubeDetail）：头像按频道编号查（频道和评论里的人）
    func detail(_ raw: JSONValue, saved: Date, lookup: DetailLookup, avatars: ([String]) throws -> [String: String]) throws -> DetailParts? {
        guard let video = try? YouTubeVideo(raw["raw"]) else { return nil }
        func everyone(_ comments: [YouTubeVideo.Comment]) -> [String] { comments.flatMap { [$0.channelId] + everyone($0.replies) } }
        var lookup = lookup
        lookup.avatars = try avatars(Set([video.channelId] + everyone(video.comments)).filter { !$0.isEmpty }.sorted())
        return YouTubeDetail.detail(video, lookup: lookup)
    }

    /// 视频详情（/v1/items/media，YouTube这条线第 05 张）：简介；视频不下，放的地址是空的；嵌着放的地址先写中转页的路径（YouTubeEmbed），
    /// 窗口那组接口（WindowRoutes）补上后台的端口；作者不许在别处放的（embeddable 是 false）不写，窗口放封面、点了在浏览器里放。
    /// 文件写视频编号（整理、翻译视频文字照它认是哪个视频，和 speechVideos 的 name 一样），状态是没下的，窗口不出下载那几项。
    /// 画面比例照插件交来的最清楚那一档，没写是 nil。
    func media(_ raw: JSONValue, id: Int64, lookup: DetailLookup) -> MediaDetail.Video? {
        guard let video = try? YouTubeVideo(raw["raw"]) else { return nil }
        let ratio = video.width > 0 && video.height > 0 ? MediaDetail.Size(width: video.width, height: video.height) : nil
        let embed = video.embeddable ? YouTubeEmbed.path + "?v=" + video.id : nil
        return MediaDetail.Video(id: id, summary: video.description, play: "", embed: embed, ratio: ratio, file: video.id, state: .remote,
                                 transcript: lookup.transcript(of: video.url))
    }

    /// 翻译：标题和简介一回，评论各自一回（YouTubeTranslation）
    func translationUnits(in raw: JSONValue, part: String) throws -> [TranslationUnit] {
        try YouTubeTranslation.units(try YouTubeVideo(raw["raw"]), part: part)
    }

    /// 插件交来的字幕（YouTubeCaptions 并成一句句）；没拿到、一句话也没有的不交
    func captions(in raw: JSONValue) -> [VideoCaptions] {
        guard let video = try? YouTubeVideo(raw["raw"]), let captions = video.captions, !captions.segments.isEmpty else { return [] }
        let kind = captions.auto ? "YouTube 自动字幕" : "YouTube 人工字幕"
        return [VideoCaptions(video: video.url, segments: captions.segments, model: captions.language.isEmpty ? kind : "\(kind)（\(captions.language)）")]
    }
}
