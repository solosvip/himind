import Foundation
import Shared
import Testing
@testable import Shell

// 抖音（抖音这条线第 02 张）的消息样例：列表那一条带时长（网页照它当视频卡片画）、视频详情（简介、能放的地址、画面比例；
// 视频叫什么、下没下，第 03 张：「⋯」和右键里单独下载、删除已下载的照它写；转文字转到哪了，第 07 张：详情里的「文字稿」照它画）。
// 和 WindowMessageSamplesTests 同一组、同一份样例，单放一个文件（那个文件 500 行了）。
extension WindowMessageSamplesTests {
    @Test("抖音那一条带时长、封面是配图头一样；视频详情带简介、能放的地址、画面比例、视频叫什么和下没下、视频文字，后台写出来的和样例一样；网页问的外框转得过去")
    func douyin() throws {
        var item = WindowAPI.Item(id: 15, source: "douyin", url: "https://www.douyin.com/video/7700000000000000001", authorHandle: "虚构的博主",
                                  lead: "虚构的山里露营", savedAt: Date(timeIntervalSince1970: 1_797_469_200),
                                  publishedAt: Date(timeIntervalSince1970: 1_797_336_000), authorId: "MS4wLjABAAAAfakeAuthor0000000000000000000000001",
                                  media: [.init(kind: .video, width: 1618, height: 2160, thumb: "himind://files/thumb/15/1.webp?v=3")],
                                  stats: .init(replies: 2_637, reposts: 55, likes: 34_000, views: nil))
        item.duration = "12:29"
        #expect(try written(item) == json(sample("douyinItem")))
        let media = MediaDetail.Video(id: 15, summary: "第一次带猫去露营，*它* 比我还兴奋。\n第二行 #露营 #带猫出门",
                                      play: "https://www.douyin.com/aweme/v1/play/?video_id=v0200fg10000fake0000000000000001",
                                      ratio: .init(width: 1080, height: 1920), file: "2.mp4", state: .remote,
                                      transcript: .init(state: .done, progress: 1, segments: [.init(start: 0, end: 3.5, text: "今天带猫去山里露营。"),
                                                                                              .init(start: 3.5, end: 8, text: "它比我还兴奋。")]))
        #expect(try written(media) == json(sample("douyinMedia")))
        let bare = MediaDetail.Video(id: 15, summary: "", play: "https://example.com/v", ratio: nil)
        let short = try JSONSerialization.jsonObject(with: Data(#"{"id":15,"kind":"video","play":"https://example.com/v"}"#.utf8))
        #expect(try written(bare) == json(short), "防：没有的写成空字、null")
        #expect(BridgeMessage.parse(try sample("webToShell", "requestMedia")) == .request(id: 933, method: "GET", path: "/v1/items/media?id=15", body: nil))
        #expect(WindowAPI.forwarded.contains(MediaDetail.path))
    }
}
