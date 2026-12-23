import Foundation
import Shared
import Testing
@testable import Shell

// 关掉下载时连单独下载的一起删的消息样例（app/Tests/Samples/WindowMessages.json 的 localMediaWithSingles 和 webToShell 里的
// removeLocalMediaWithSingles，下载与导出第 05 张）：后台量出来的带上单独下载的几个、多大，和样例一样；网页叫后台一起删，外框转得过去。
// 和 WindowMessageSamplesTests 同一组，单放一个文件（那个文件快 500 行了）。
extension WindowMessageSamplesTests {
    @Test("关掉下载、删已下载的（下载与导出第 05 张）：量出来的带单独下载的和样例一样；连单独下载的一起删，外框读得懂、转得过去") func singleDownloads() throws {
        let local = BackfillAPI.Local(bytes: 1_739_000_000, files: 5120, singles: .init(bytes: 48_000_000, files: 6))
        #expect(try written(local) == json(sample("localMediaWithSingles")))
        let body = #"{"images":["x"],"videos":["x"],"singles":true}"#
        let remove = BridgeMessage.parse(try sample("webToShell", "removeLocalMediaWithSingles"))
        #expect(remove == .request(id: 153, method: "POST", path: BackfillAPI.remove, body: body))
    }
}
