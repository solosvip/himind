import Foundation
import Shared

/// 哔哩哔哩的收件适配器（哔哩哔哩这条线第 02 张）：视频一个 BV 号一条（不管几集），插件说 video；动态、专栏（opus 页）一条一条按 opus 编号认，说 note。
/// 作者编号用 UP 主的 mid，名字用昵称（文件夹 收藏/哔哩哔哩/@昵称/）。番剧、课程、直播不收。重新抓取照这一回的换掉。
/// 视频封面、图文的第一张图（列表卡片用，图床不许别处直接引用）不管设置都下，图文别的图照「下载媒体」下（第 05 张）。
/// 视频也照它下（第 06 张，怎么下在 BiliVideoFile）：只登记存的时候在看的那一集，换一集再存就多登记一集，以前的留着。
/// 视频文字（第 08 张）：登录着存的带着在看的那一集的字幕，没有的和抖音一样转写。
/// 转发的动态（第 11 张）连原动态一起存成一条，编号、作者都是转发的那一条的。
/// 评论（第 09 张）存网页上已经显示出来的，这一回一条都没带来的留着上一回的（BiliComments）。
struct BiliAdapter: SourceAdapter {
    /// 登记了哪几集：和 raw 并排放在 .原始数据.json 里
    static let filedKey = "parts"

    func capture(_ request: CollectRequest) throws(Rejection) -> Capture {
        if ["/bangumi/", "/cheese/", "live.bilibili.com"].contains(where: request.pageURL.contains) {
            throw .badRequest("番剧、课程和直播暂不支持保存")
        }
        let file: JSONValue = .object([
            "version": .int(1),
            "source": .string(Source.bili.id),
            "id": .string(request.rootId),
            "page_url": .string(request.pageURL),
            "captured_at": .string(request.capturedAt),
            "raw": request.raw,
        ])
        let contents: @Sendable (JSONValue, Date, TimeZone, Annotations) throws -> Contents = { raw, saved, timeZone, annotations in
            try self.contents(raw, saved: saved, timeZone: timeZone, annotations: annotations)
        }
        switch request.kind {
        case .video:
            let video = try BiliVideo(request.raw)
            guard request.rootId == video.id else { throw .badRequest("收件请求的编号和哔哩哔哩视频的编号对不上") }
            return Capture(source: .bili, sourceId: video.id, action: request.action, url: video.url, authorId: video.authorId,
                           authorHandle: video.authorName, published: video.published, lead: video.title, leadFallback: "视频",
                           memberIds: [video.id],
                           rawData: { BiliComments.keeping(Self.filing(video, in: file, after: $0), after: $0) }, contents: contents)
        case .note:
            let opus = try BiliOpus(request.raw)
            guard request.rootId == opus.id else { throw .badRequest("收件请求的编号和哔哩哔哩图文的编号对不上") }
            return Capture(source: .bili, sourceId: opus.id, action: request.action, url: opus.url, authorId: opus.authorId,
                           authorHandle: opus.authorName, published: opus.published, lead: opus.lead,
                           leadFallback: "图文", memberIds: [opus.id] + [opus.column].compactMap { $0 },
                           rawData: { BiliComments.keeping(file, after: $0) }, contents: contents)
        default:
            throw .badRequest("哔哩哔哩的收件请求只能是视频或图文")
        }
    }

    func contents(_ raw: JSONValue, saved: Date, timeZone: TimeZone, annotations: Annotations) throws -> Contents {
        let comments = BiliComments(raw["raw"][BiliComments.key])
        if raw["raw"]["videoData"].isObject {
            let video = try BiliVideo(raw["raw"], filed: raw[Self.filedKey])
            return BiliContents.render(video, saved: saved, timeZone: timeZone, transcripts: annotations.transcripts, comments: comments)
        }
        return BiliContents.render(try BiliOpus(raw["raw"]), saved: saved, timeZone: timeZone, comments: comments)
    }

    /// 这一回存的那一集，并上以前登记过的几集
    private static func filing(_ video: BiliVideo, in file: JSONValue, after existing: [JSONValue]) -> JSONValue {
        guard case .object(var fields) = file else { return file }
        let before = existing.flatMap { one in (try? BiliVideo(one["raw"], filed: one[filedKey]))?.filed ?? [] }
        let now = video.page.map { [$0] } ?? (before.isEmpty ? video.filed : [])
        fields[filedKey] = .array(Set(before + now).sorted().map { .int(Int64($0)) })
        return .object(fields)
    }

    func authorURL(id: String, handle: String) -> String { "https://space.bilibili.com/" + id }

    /// 能转文字的：登记了的那几集，一集一个，认的是不会变的那个地址
    func speechVideos(in raw: JSONValue) -> [SpeechVideo] {
        guard let video = try? BiliVideo(raw["raw"], filed: raw[Self.filedKey]) else { return [] }
        let post = TranscriptTidier.Post(author: video.authorName, text: video.description, title: video.title, place: .bili)
        return video.filed.map { SpeechVideo(url: BiliPart(id: video.id, page: $0).address, post: post) }
    }

    /// 这一回带来的字幕；没带来的（真没有、没登录、没读到、封面上存的）不交，以前存着的照留
    func captions(in raw: JSONValue) -> [VideoCaptions] {
        guard let video = try? BiliVideo(raw["raw"]), let captions = video.captions, captions.state == .have else { return [] }
        return [VideoCaptions(video: BiliPart(id: video.id, page: captions.page).address, segments: captions.segments, model: captions.model)]
    }

    /// 视频详情（/v1/items/media）：简介，和要看的那一集（不说就是最近一回存的）下没下、文字稿。下好的放本机那一份；没下的给官方播放器的地址，
    /// 窗口放封面、点了嵌着它放（第 07 张）；原视频没有了的都不给。带上保存那一刻的几个数。没有文字稿的说一句为什么没带来字幕；多集的带上这一集的网页地址和一共有哪几集
    func media(_ raw: JSONValue, id: Int64, lookup: DetailLookup) -> MediaDetail.Video? {
        guard let video = try? BiliVideo(raw["raw"], filed: raw[Self.filedKey]) else { return nil }
        let known = lookup.part.flatMap { asked in video.parts.first { $0.page == asked } }
        let part = known.map { BiliPart(id: video.id, page: $0.page) } ?? video.current
        let first = video.width > 0 && video.height > 0 ? MediaDetail.Size(width: video.width, height: video.height) : nil
        let transcript = lookup.transcript(of: part.address), files = lookup.files
        // 哔哩哔哩说没有了的是整条视频：别的集也一样，只剩下好了的能放
        let gone = video.filed.contains { files[BiliContents.videoName($0)]?.state == .gone }
        func shown(_ page: Int) -> (file: String, state: ItemDetail.Medium.State, src: String?, error: String?, progress: Int?) {
            let name = BiliContents.videoName(page), known = files[name]
            let state = known?.state == .done ? .done : gone ? .gone : known?.state ?? .remote
            return (name, state, state == .done ? known?.src : nil, state == .failed ? known?.error : nil,
                    state == .pending ? lookup.downloading(BiliPart(id: video.id, page: page)) : nil)
        }
        let now = shown(part.page)
        var reply = MediaDetail.Video(id: id, summary: video.description, play: now.src ?? "", ratio: video.parts.first { $0.page == part.page }?.size ?? first,
                                      file: now.file, state: now.state, error: now.error, transcript: transcript,
                                      uncaptioned: transcript?.state == .done ? nil : video.uncaptioned(part.page),
                                      link: part.page > 1 ? video.url(page: part.page) : nil)
        reply.player = now.state == .gone ? nil : BiliEmbed.address(video: video.id, page: part.page)
        reply.progress = now.progress
        reply.counts = .init(views: video.stat.views, likes: video.stat.likes, coins: video.stat.coins, favorites: video.stat.favorites)
        if video.parts.count > 1 {
            reply.page = part.page
            reply.parts = video.parts.map { one in
                let now = shown(one.page)
                return MediaDetail.Part(page: one.page, title: one.title, file: now.file, seconds: one.seconds, state: now.state, error: now.error,
                                        progress: now.progress)
            }
        }
        return reply
    }

    /// 图文详情（NoteAPI，借小红书那份图上字下）：图下好的给本机那一份、没下的给原地址；评论照存下的，和一共多少条。
    /// 专栏另给照原来先后写的正文（body，第 07 张）：图夹在段落中间，里面写的就是 images 里那几个地址
    func note(_ raw: JSONValue, id: Int64, lookup: DetailLookup) -> NoteAPI.Reply? {
        guard let opus = try? BiliOpus(raw["raw"]) else { return nil }
        let images = opus.images.map { lookup.noteImage(url: $0.url, width: max($0.width, 1), height: max($0.height, 1)) }
        let comments = BiliComments(raw["raw"][BiliComments.key])
        var reply = NoteAPI.Reply(id: id, text: opus.text, images: images, comments: comments.shown(lookup), total: comments.total)
        if opus.column != nil { reply.body = Self.article(opus.pieces, images) }
        reply.original = opus.original.map { Self.original($0, lookup) }
        return reply
    }

    /// 照原来先后写的正文：图写的是 images 里那几个地址
    private static func article(_ pieces: [BiliParagraphs.Piece], _ images: [NoteAPI.Image]) -> String {
        var left = images[...]
        return BiliParagraphs.markdown(pieces) { _ in
            "![图片](\(HTMLToMarkdown.linkTarget(left.popFirst()?.src ?? "")))"
        }.dropFirst().joined(separator: "\n")
    }

    /// 转发的动态里框着的原动态（第 11 张）：图、封面和自己的图一样给，下好的是本机那一份
    private static func original(_ original: BiliOriginal, _ lookup: DetailLookup) -> NoteAPI.Original {
        guard let post = original.post else { return NoteAPI.Original(gone: true) }
        let images = post.images.map { lookup.noteImage(url: $0.url, width: max($0.width, 1), height: max($0.height, 1)) }
        var shown = NoteAPI.Original(name: post.authorName, text: post.text, images: images)
        shown.avatar = post.avatar
        shown.published = post.published.map(CoreDatabase.timestamp)
        shown.url = post.url
        shown.title = post.title.isEmpty ? nil : post.title
        shown.body = post.isColumn ? article(post.pieces, images) : nil
        shown.card = post.card.map { card in
            let size = BiliOriginal.Card.size
            return NoteAPI.Card(title: card.title, url: card.url, cover: card.cover.map { lookup.noteImage(url: $0, width: size.width, height: size.height) },
                                duration: card.duration)
        }
        return shown
    }
}
