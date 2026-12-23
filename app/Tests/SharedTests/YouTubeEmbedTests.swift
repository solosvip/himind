import Foundation
import Shared
import Testing

// 在 himind 窗口里放 YouTube（YouTube这条线第 05 张）：外框只许嵌后台那个端口上的中转页和 YouTube 官方的播放器
@Suite struct YouTubeEmbedTests {
    @Test("中转页的地址照后台的端口写；外框认得出它")
    func address() throws {
        let address = YouTubeEmbed.address(port: 17861, video: "fakeVid0001")
        #expect(address == "http://127.0.0.1:17861/v1/youtube/play?v=fakeVid0001")
        #expect(YouTubeEmbed.allowsFrame(try #require(URL(string: address)), agentPort: 17861))
    }

    @Test("别的框一律不开：别的端口、别的路径、别的网站、不是 https 的 YouTube（防：窗口里嵌进随便哪个网页）")
    func others() throws {
        let refused = ["http://127.0.0.1:17862/v1/youtube/play?v=fakeVid0001", "http://127.0.0.1:17861/v1/items", "http://localhost:17861/v1/youtube/play",
                       "https://example.com/embed/x", "http://www.youtube.com/embed/fakeVid0001", "https://youtube.com.example.com/embed/x",
                       "himind://app/index.html"]
        for text in refused {
            #expect(!YouTubeEmbed.allowsFrame(try #require(URL(string: text)), agentPort: 17861), "\(text)")
        }
    }

    @Test("中转页里官方播放器的框开得了（带不带 Cookie 的两个网址）")
    func player() throws {
        for text in ["https://www.youtube.com/embed/fakeVid0001?origin=http%3A%2F%2F127.0.0.1%3A17861", "https://www.youtube-nocookie.com/embed/fakeVid0001"] {
            #expect(YouTubeEmbed.allowsFrame(try #require(URL(string: text)), agentPort: 17861), "\(text)")
        }
    }

    @Test("视频编号：11 位字母、数字、- 和 _")
    func videoId() {
        #expect(YouTubeEmbed.isVideoId("fakeVid0001") && YouTubeEmbed.isVideoId("a-b_c-d_e-f"))
        #expect(!YouTubeEmbed.isVideoId("fakeVid000") && !YouTubeEmbed.isVideoId("fakeVid00011") && !YouTubeEmbed.isVideoId("fakeVid000\"")
                && !YouTubeEmbed.isVideoId("fakeVid000é"))
    }
}
