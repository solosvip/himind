import Foundation
import Shared
import Testing
@testable import Shell

// 哔哩哔哩的视频下到本机（哔哩哔哩这条线第 06 张）两边对着的样例（app/Tests/Samples/WindowMessages.json）：没下成的详情带着原因、
// 要先下工具的那句话、答应了带 tools 再来一回的下载和补下载。网页那边是 mediaProtocol、mediaFilesProtocol、backfillProtocol、youtubeToolsProtocol 的测试。
extension WindowMessageSamplesTests {
    @Test("哔哩哔哩的视频（哔哩哔哩这条线第 06 张）：没下成的详情写着原因，和样例一样；要先下工具的那句话网页照它认（防：两边改得不一样，网页说成 YouTube 工具）")
    func biliVideo() throws {
        let media = MediaDetail.Video(
            id: 17, summary: "从认识刨子开始", play: "", ratio: .init(width: 1920, height: 1080), file: "2.mp4", state: .failed, error: "需要大会员才能观看"
        )
        #expect(try written(media) == json(sample("biliMedia")))
        #expect(try WindowAPI.decoder.decode(MediaDetail.Video.self, from: WindowAPI.encoder.encode(media)) == media)
        #expect(try sample("biliToolsNeed") as? String == YouTubeToolsAPI.needForBili)
    }

    @Test("答应了先下视频下载工具：下载、补下载带上 tools 再来一回，外框转得过去") func biliTools() throws {
        #expect(BridgeMessage.parse(try sample("webToShell", "downloadBiliTools"))
            == .request(id: 989, method: "POST", path: MediaAPI.download, body: #"{"ids":[7],"file":"1.mp4","tools":true}"#))
        #expect(BridgeMessage.parse(try sample("webToShell", "startBackfillTools"))
            == .request(id: 990, method: "POST", path: BackfillAPI.start, body: #"{"images":[],"videos":["bili"],"tools":true}"#))
    }
}
