import Foundation
import Shared
import Testing
@testable import Shell

// YouTube（YouTube这条线第 05 张）的消息样例：视频详情放的地址是空的（不下），嵌着放的地址是后台的本机中转页（窗口嵌它、里面是官方播放器），
// 文件写视频编号、没下（整理、翻译视频文字照它认是哪个视频），文字稿是存下的字幕、写是哪种字幕。
// 和 WindowMessageSamplesTests 同一组、同一份样例，单放一个文件（那个文件 500 行了）。
extension WindowMessageSamplesTests {
    @Test("YouTube 的视频详情：放的地址写空字（不是不写）、嵌着放的是本机中转页、文件是视频编号、文字稿带是哪种字幕，后台写出来的和样例一样")
    func youtube() throws {
        let media = MediaDetail.Video(id: 16, summary: "How I take notes with *tiny* models.\n\n# Links\nhttps://example.com/notes", play: "",
                                      embed: YouTubeEmbed.address(port: 17861, video: "fakeVid0001"), ratio: .init(width: 1280, height: 720),
                                      file: "fakeVid0001", state: .remote,
                                      transcript: .init(state: .done, progress: 1,
                                                        segments: [.init(start: 0, end: 3.2, text: "Small models are fine for notes.")],
                                                        models: .init(transcribed: "YouTube 人工字幕（en）"), foreign: true))
        #expect(try written(media) == json(sample("youtubeMedia")))
    }
}
