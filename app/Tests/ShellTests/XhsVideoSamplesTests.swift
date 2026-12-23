import Foundation
import Shared
import Testing
@testable import Shell

// 小红书的视频笔记（小红书这条线第 06 张；视频转到哪了，第 08 张）的消息样例。和 WindowMessageSamplesTests 同一组、同一份样例，单放一个文件（那个文件 500 行了）。
extension WindowMessageSamplesTests {
    @Test("小红书的视频笔记（第 06 张）：列表那一条当视频画、带时长；详情带视频（放哪、多大、叫什么、下没下、转文字转到哪了），后台写出来的和样例一样")
    func xhsVideo() throws {
        let cover = "https://sns-img-qc.xhscdn.com/notes_pre_post/1040g0000000000000000009"
        var item = WindowAPI.Item(id: 14, source: "xhs", url: "https://www.xiaohongshu.com/explore/6a0000000000000000000002", authorHandle: "虚构的博主",
                                  lead: "虚构的视频笔记", savedAt: Date(timeIntervalSince1970: 1_797_382_800),
                                  publishedAt: Date(timeIntervalSince1970: 1_797_336_000), authorId: "5f0000000000000000000001",
                                  media: [.init(kind: .video, width: 720, height: 1280, thumb: cover)],
                                  stats: .init(replies: 2, reposts: nil, likes: 34_000, views: nil))
        item.noteCount = 1
        item.duration = "0:15"
        #expect(try written(item) == json(sample("xhsVideoItem")))
        let video = NoteAPI.Video(src: "https://sns-bak-v1.xhscdn.com/stream/fake/hevc-720.mp4", width: 720, height: 1280, file: "2.mp4", state: .remote,
                                  transcript: .init(state: .running, progress: 0.5))
        let note = NoteAPI.Reply(id: 14, text: "傍晚六点的那十五秒。", images: [.init(src: cover, width: 720, height: 1280, file: "1.webp", state: .remote)],
                                 video: video)
        #expect(try written(note) == json(sample("xhsVideoNote")))
    }
}
