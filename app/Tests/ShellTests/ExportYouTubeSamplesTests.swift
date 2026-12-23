import Foundation
import Shared
import Testing
@testable import Shell

// 导出 YouTube 视频的消息样例（YouTube这条线第 09、10 张，app/Tests/Samples/WindowMessages.json 的 exportStep、exportConvertStep
// 和 webToShell 的 startExportTools、startExportLines）：
// 后台写出来的「现下到几成」和样例一样；网页答应了先下工具再开始的那条，外框转得过去、后台读得出 tools。
// 和 WindowMessageSamplesTests 同一组，单放一个文件（那个文件快 500 行了）。
extension WindowMessageSamplesTests {
    @Test("导出 YouTube 视频（YouTube这条线第 09 张）：后台写出来的下到几成和样例一样；答应先下工具的那条外框转得过去、后台读得懂") func exportYouTube() throws {
        let state = ExportAPI.State(phase: .running, format: .media, folder: "/Users/someone/导出 收藏", total: 1,
                                    step: .init(what: .video, progress: 0.35))
        #expect(try written(state) == json(sample("exportStep")))
        let start = BridgeMessage.parse(try sample("webToShell", "startExportTools"))
        guard case .request(_, "POST", ExportAPI.start, let body?)? = start else { Issue.record("外框读不懂 startExportTools"); return }
        #expect(try WindowAPI.decoder.decode(ExportAPI.Request.self, from: Data(body.utf8))
            == ExportAPI.Request(ids: [7], format: .media, folder: "/Users/someone/导出 收藏", tools: true))
    }

    @Test("导出 YouTube 视频挑几 p（YouTube这条线第 10 张）：后台写出来的转到几成和样例一样；挑了 2160p 的那条外框转得过去、后台读得出 lines")
    func exportYouTubeLines() throws {
        let state = ExportAPI.State(phase: .running, format: .media, folder: "/Users/someone/导出 收藏", total: 1,
                                    step: .init(what: .convert, progress: 0.6))
        #expect(try written(state) == json(sample("exportConvertStep")))
        let start = BridgeMessage.parse(try sample("webToShell", "startExportLines"))
        guard case .request(_, "POST", ExportAPI.start, let body?)? = start else { Issue.record("外框读不懂 startExportLines"); return }
        #expect(try WindowAPI.decoder.decode(ExportAPI.Request.self, from: Data(body.utf8))
            == ExportAPI.Request(ids: [7], format: .media, folder: "/Users/someone/导出 收藏", lines: 2160))
    }
}
