import Foundation
import Shared

/// 一条收藏里能转文字的一个视频（视频转文字第 07 张）：各来源的适配器照原始数据列出来（SourceAdapter.speechVideos），
/// 资料库照它排队、找声音、交给整理的模型看上下文，不用认得各来源的字段。
struct SpeechVideo: Sendable, Equatable {
    /// 内容.md 里记的地址：认这个视频（.视频文字.json、下载记录、排着的队都按它）
    let url: String
    /// 这条自己的视频（不是评论里的）：选了「下载完视频马上转」只自动转这些（网上的服务按次收费，评论里的不自动转）
    var own = true
    /// 没下时只为转文字临时拿哪一档（最小的就听得清）；nil 就拿 url
    var smallest: String?
    /// 视频不算要下载的文件的（YouTube，Source.playsOnline）窗口拿什么当文件名说是哪个视频（YouTube 用视频编号）；别的来源照 视频/ 里的文件名，不写
    var name: String?
    /// 视频在的那段字（作者、正文、标题）：整理时交给模型认人名和专有名词（第 06 张）
    let post: TranscriptTidier.Post
}

/// 一条收藏自带的视频文字（YouTube、哔哩哔哩的字幕，YouTube这条线第 03 张）：video 是 内容.md 里记的那个视频的地址，model 写进「谁转的」（详情里照写；一定带着「字幕」两个字，Transcripts.captioned 照它认）
struct VideoCaptions: Sendable, Equatable {
    let video: String
    let segments: [ItemDetail.TranscriptSegment]
    let model: String
}
