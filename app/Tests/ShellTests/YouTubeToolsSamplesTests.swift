import Foundation
import Shared
import Testing
@testable import Shell

// YouTube 工具的消息样例（app/Tests/Samples/WindowMessages.json 的 youtubeTools、youtubeToolsDownloading、youtubeToolsKept，
// webToShell 里的 startTranscribeTools、youtubeToolsStatus、youtubeToolsUpdate；YouTube这条线第 08 张）：
// 后台写出来的工具状态和样例一样；网页问状态、点「检查更新」、答应先下工具再转写，外框读得懂、转得过去。
// 和 WindowMessageSamplesTests 同一组，单放一个文件（那个文件快 500 行了）。
extension WindowMessageSamplesTests {
    @Test("YouTube 工具（YouTube这条线第 08 张）：后台写出来的状态和样例一样；网页发的三条外框读得懂、转得过去") func youtubeTools() throws {
        let ready = YouTubeToolsAPI.Status(state: .ready, ytdlp: "2026.12.12", deno: "2.9.9", checkedAt: "2026-12-18T02:30:00Z")
        #expect(try written(ready) == json(sample("youtubeTools")))
        #expect(try written(YouTubeToolsAPI.Status(state: .downloading, progress: 0.42)) == json(sample("youtubeToolsDownloading")))
        var kept = ready
        kept.error = "deno-aarch64-apple-darwin.zip 两次下载均未通过校验，下载源的文件可能已损坏"
        #expect(try written(kept) == json(sample("youtubeToolsKept")))

        #expect(BridgeMessage.parse(try sample("webToShell", "youtubeToolsStatus"))
                == .request(id: 151, method: "GET", path: YouTubeToolsAPI.status, body: nil))
        #expect(BridgeMessage.parse(try sample("webToShell", "youtubeToolsUpdate"))
                == .request(id: 152, method: "POST", path: YouTubeToolsAPI.status, body: #"{"action":"update"}"#))
        let start = BridgeMessage.parse(try sample("webToShell", "startTranscribeTools"))
        #expect(start == .request(id: 150, method: "POST", path: TranscribeAPI.start, body: #"{"id":7,"file":"fakeVid0001","tools":true}"#))
        // 防：后台加了路，外框没放行（网页一点就是「外框不转这条路」）
        #expect(YouTubeToolsAPI.paths.isSubset(of: WindowAPI.forwarded))
    }
}
