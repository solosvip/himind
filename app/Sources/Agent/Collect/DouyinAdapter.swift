import Foundation
import Shared

/// 抖音的收件适配器（抖音这条线第 02 张）：一条作品是一条收藏，按作品编号认（直接打开的作品页、精选和推荐里点开的都是同一条）。
/// 作者编号用作者主页要的那个（sec_uid），名字用昵称（文件夹 收藏/抖音/@昵称/）。评论是页面上已经要来的（插件不另去要），作者自己回的标出来。
/// 视频作品插件说 video，图文作品（第 06 张）说 note；读不出视频、封面，图文作品有图读不出的拒收，不存成一条看不了的。
/// 视频照设置「下载媒体」下到资料库（第 03 张），下的就是只带视频编号的那个地址（不借登录、不带来路）；图文作品的图不管设置都下（地址会失效）。
struct DouyinAdapter: SourceAdapter {
    /// 视频从哪取（检查换成本机的假视频服务；正式的一直是抖音的）
    var playHost = DouyinAweme.playHost

    func capture(_ request: CollectRequest) throws(Rejection) -> Capture {
        guard request.kind == .video || request.kind == .note else { throw .badRequest("抖音的收件请求只能是视频或图文作品") }
        let aweme = try DouyinAweme(request.raw, playHost: playHost)
        guard request.rootId == aweme.id else { throw .badRequest("收件请求的编号和抖音作品的编号对不上") }
        guard request.kind == (aweme.isPhotos ? .note : .video) else {
            throw .badRequest(aweme.isPhotos ? "这条是抖音的图文作品，请更新插件后重试" : "这条是抖音的视频，请更新插件后重试")
        }
        _ = try DouyinContents.media(aweme)
        let file: JSONValue = .object([
            "version": .int(1),
            "source": .string(Source.douyin.id),
            "id": .string(aweme.id),
            "page_url": .string(request.pageURL),
            "captured_at": .string(request.capturedAt),
            "raw": request.raw,
        ])
        return Capture(source: .douyin, sourceId: aweme.id, action: request.action, url: aweme.url,
                       authorId: aweme.authorId, authorHandle: aweme.authorName, published: aweme.published,
                       lead: aweme.title.isEmpty ? aweme.text : aweme.title, leadFallback: aweme.isPhotos ? "图文" : "视频", memberIds: [aweme.id],
                       // 重新抓取照这次的换掉：作者改过的、新显示出来的评论以最新的为准
                       rawData: { _ in file },
                       contents: { raw, saved, timeZone, annotations in try self.contents(raw, saved: saved, timeZone: timeZone, annotations: annotations) })
    }

    func contents(_ raw: JSONValue, saved: Date, timeZone: TimeZone, annotations: Annotations) throws -> Contents {
        let aweme = try DouyinAweme(raw["raw"], playHost: playHost)
        return try DouyinContents.render(aweme, saved: saved, timeZone: timeZone, annotations: annotations)
    }

    /// 一条作品一个视频（视频转文字第 07 张）：只有一档，没下时临时拿的就是它；交给整理的模型看标题和简介
    func speechVideos(in raw: JSONValue) -> [SpeechVideo] {
        guard let aweme = try? DouyinAweme(raw["raw"], playHost: playHost), let video = aweme.video else { return [] }
        let post = TranscriptTidier.Post(author: aweme.authorName, text: aweme.summary, title: aweme.title.isEmpty ? nil : aweme.title, place: .douyin)
        return [SpeechVideo(url: video.url, post: post)]
    }

    func authorURL(id: String, handle: String) -> String { DouyinAweme.host + "/user/" + id }

    func saves(in raw: JSONValue) -> Int? { (try? DouyinAweme(raw["raw"], playHost: playHost))?.collects }

    /// 视频详情（/v1/items/media）：简介是文字里标题后面那些；视频下好的放本机那一份，没下的放只带视频编号的地址（不带来路也放得出来）；
    /// 资料库还没记这个文件（刚收下）也放原地址。画面比例照视频自己的宽高，页面没写是 nil（窗口照抖音的竖屏排）。
    /// 视频是哪个文件、下没下（第 03 张）：详情的「⋯」和右键菜单照它写单独下载、删除已下载的
    func media(_ raw: JSONValue, id: Int64, lookup: DetailLookup) -> MediaDetail.Video? {
        guard let aweme = try? DouyinAweme(raw["raw"], playHost: playHost), let video = aweme.video else { return nil }
        let ratio = video.width > 0 && video.height > 0 ? MediaDetail.Size(width: video.width, height: video.height) : nil
        let file = lookup.files[DouyinContents.video]
        return MediaDetail.Video(id: id, summary: aweme.summary, play: file?.src ?? video.url, ratio: ratio,
                                 file: DouyinContents.video, state: file?.state ?? .remote, transcript: lookup.transcript(of: video.url))
    }
}
