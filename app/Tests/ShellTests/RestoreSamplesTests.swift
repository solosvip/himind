import Foundation
import Shared
import Testing
@testable import Shell

// 「从备份还原」的消息样例（app/Tests/Samples/WindowMessages.json 的 restore、restoreChecked 和 webToShell 里的 requestRestore、checkRestore、
// startRestore、pauseRestore，第 30 张工单；两台 Mac 的那几个是备份整理第 02 张）：后台写出来的和样例一样；网页发的外框读得懂、转得过去。
extension WindowMessageSamplesTests {
    @Test("从备份还原（第 30 张工单）：后台写出来的还原到哪了、找一找的结果和样例一样；网页发的几条外框读得懂、转得过去") func restore() throws {
        let state = RestoreAPI.Restore(phase: .files, snapshotTime: Date(timeIntervalSince1970: 1_795_053_600), done: 1234, total: 3456,
                                       message: "找不到 /Volumes/T7/himind备份：外接硬盘未连接，连接后将继续下载")
        #expect(try written(state) == json(sample("restore")))
        #expect(try written(RestoreAPI.Restore(phase: .idle)) == json(["phase": "idle", "done": 0, "total": 0, "paused": false]), "没有的不写")
        let macs: [RestoreAPI.Mac] = [  // 两台 Mac 的（备份整理第 02 张）：第二个是升级前备份的，没记是哪台
            .init(library: "1f2e3d4c5b6a7980", name: "MacBook Pro", time: Date(timeIntervalSince1970: 1_795_053_600), files: 3456, bytes: 1_288_490_188),
            .init(library: "", name: nil, time: Date(timeIntervalSince1970: 1_794_967_200), files: 2101, bytes: 734_003_200),
        ]
        let checked = RestoreAPI.Checked(ok: true, time: Date(timeIntervalSince1970: 1_795_053_600), files: 3456, bytes: 1_288_490_188, macs: macs)
        #expect(try written(checked) == json(sample("restoreChecked")))
        #expect(BridgeMessage.parse(try sample("webToShell", "requestRestore")) == .request(id: 61, method: "GET", path: RestoreAPI.state, body: nil))
        let check = #"{"kind":"folder","path":"/Volumes/T7","backup_password":"correct horse battery"}"#
        #expect(BridgeMessage.parse(try sample("webToShell", "checkRestore")) == .request(id: 62, method: "POST", path: RestoreAPI.check, body: check))
        #expect(BridgeMessage.parse(try sample("webToShell", "startRestore")) == .request(id: 63, method: "POST", path: RestoreAPI.start,
            body: #"{"kind":"sftp","host":"nas.local","port":"22","user":"alice","login":"key","folder":"himind","backup_password":"correct horse battery"}"#))
        #expect(BridgeMessage.parse(try sample("webToShell", "pauseRestore"))
            == .request(id: 64, method: "POST", path: RestoreAPI.pause, body: #"{"paused":true}"#))
        #expect(RestoreAPI.paths.isSubset(of: WindowAPI.forwarded), "防：后台加了路，外框没放行")
    }
}
