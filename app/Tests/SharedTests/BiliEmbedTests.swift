import Foundation
import Shared
import Testing

// 在 himind 窗口里放没下载的哔哩哔哩视频（哔哩哔哩这条线第 07 张）：外框只许嵌官方播放器那一页
@Suite struct BiliEmbedTests {
    @Test("播放器的地址写着哪条视频、第几集；外框认得出它，从某一秒开始的也认") func address() throws {
        let address = BiliEmbed.address(video: "BV1Fake00002", page: 3)
        #expect(address == "https://player.bilibili.com/player.html?bvid=BV1Fake00002&p=3&autoplay=1&danmaku=0")
        for text in [address, address + "&t=65"] { #expect(BiliEmbed.allowsFrame(try #require(URL(string: text))), "\(text)") }
    }

    @Test("别的一律不开：哔哩哔哩别的页面、别的网站、不是 https 的（防：窗口里嵌进随便哪个网页）") func others() throws {
        let refused = ["https://www.bilibili.com/video/BV1Fake00002", "https://player.bilibili.com/",
                       "http://player.bilibili.com/player.html?bvid=BV1Fake00002",
                       "https://player.bilibili.com.example.com/player.html", "https://player.bilibili.com:8443/player.html", "himind://app/player.html"]
        for text in refused { #expect(!BiliEmbed.allowsFrame(try #require(URL(string: text))), "\(text)") }
    }
}
