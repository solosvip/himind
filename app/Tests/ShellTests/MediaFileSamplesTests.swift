import Foundation
import Shared
import Testing
@testable import Shell

// 单独下载、单独删除的消息样例（app/Tests/Samples/WindowMessages.json 的 mediaState、mediaRemoved 和 webToShell 里的三条，下载与导出第 03 张）：
// 后台写出来的「这几条现在怎样」「删掉了几个」和样例一样；网页发的问状态、下载、删除，外框读得懂、转得过去，后台读得出是哪几条、哪个文件。
// 和 WindowMessageSamplesTests 同一组，单放一个文件（那个文件快 500 行了）。
extension WindowMessageSamplesTests {
    @Test("单独下载和删除（下载与导出第 03 张）：后台写出来的和样例一样；网页发的三条外框转得过去、后台读得懂") func mediaFiles() throws {
        let state = MediaAPI.State(images: .init(done: 3, waiting: 0, failed: 1, remote: 2, gone: 0),
                                   videos: .init(done: 0, waiting: 1, failed: 0, remote: 1, gone: 1, exportOnly: 2), converter: true, reason: "无法连接网络")
        #expect(try written(state) == json(sample("mediaState")))
        #expect(try written(Undoable(MediaAPI.Removed(files: 3, bytes: 4_404_019), undo: 12)) == json(sample("mediaRemoved")))
        let expiring = Undoable(MediaAPI.Removed(files: 1, bytes: 1_468_006, expires: true), undo: 13)
        #expect(try written(expiring) == json(sample("mediaRemovedExpiring")), "Instagram 的：原地址几天就失效（Instagram这条线第 04 张）")
        let wanted: [String: MediaAPI.Target] = [
            "requestMediaState": .init(ids: [7, 8]), "downloadMedia": .init(ids: [7]), "removeMedia": .init(ids: [7], file: "2.jpg"),
        ]
        for (name, target) in wanted {
            let message = try sample("webToShell", name)
            guard case .request(_, _, let path, let body)? = BridgeMessage.parse(message) else { Issue.record("外框读不懂 \(name)"); continue }
            // 防：后台加了路，外框没放行（网页一点就是「外框不转这条路」）
            #expect(WindowAPI.forwarded.contains(path) && MediaAPI.paths.contains(path), "\(name)")
            #expect(try WindowAPI.decoder.decode(MediaAPI.Target.self, from: Data((body ?? "").utf8)) == target, "\(name)")
        }
    }
}
