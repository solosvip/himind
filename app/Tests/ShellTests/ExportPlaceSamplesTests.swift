import Foundation
import Shared
import Testing
@testable import Shell

// 导出放哪、导出一个视频的消息样例（app/Tests/Samples/WindowMessages.json 的 placed 和 webToShell 里的 placeExport、saveInto、saveExportPlace、
// startExportVideo，下载与导出第 04 张）：网页问放哪、导出一张图带文件夹、改设置、导出一个视频的一档，外框读得懂、转得过去；外框回的放哪和样例一样。
// 和 WindowMessageSamplesTests 同一组，单放一个文件（那个文件快 500 行了）。
extension WindowMessageSamplesTests {
    @Test("导出放哪（下载与导出）：网页发的问放哪、导出到那里、改设置外框读得懂、转得过去") func placeMessages() throws {
        let folder = "/Users/someone/导出 收藏"
        #expect(BridgeMessage.parse(try sample("webToShell", "placeExport")) == .place(id: 90, how: .init(purpose: .items, ask: true, folder: folder)))
        let image = try #require(ListImage(url: URL(string: "himind://files/item/7/1.webp?v=2026-11-10T010000000Z")!))
        #expect(BridgeMessage.parse(try sample("webToShell", "saveInto"))
                == .save(id: 151, image: image, format: .webp, name: "@amu_tools 2026-10-22 1", folder: folder))
        let place = BridgeMessage.parse(try sample("webToShell", "saveExportPlace"))
        #expect(place == .request(id: 150, method: "PUT", path: SettingsAPI.settings, body: #"{"export_ask":true,"export_folder":"/Users/someone/导出 收藏"}"#))
        #expect(WindowAPI.forwarded.contains(SettingsAPI.settings), "防：改设置那条路外框不放行")
    }

    @Test("导出一个视频的一档（下载与导出第 04 张）：网页发的外框转得过去，后台读得懂哪个视频、哪一档、导成什么名字") func exportVideo() throws {
        let start = BridgeMessage.parse(try sample("webToShell", "startExportVideo"))
        guard case .request(152, "POST", ExportAPI.start, let body?) = start else { Issue.record("读不懂：\(String(describing: start))"); return }
        let video = ExportAPI.Video(file: "2.mp4", lines: 1080, name: "@amu_tools 2026-10-22")
        #expect(try WindowAPI.decoder.decode(ExportAPI.Request.self, from: Data(body.utf8))
                == ExportAPI.Request(ids: [7], format: .video, folder: "/Users/someone/导出 收藏", video: video))
    }

    @Test("导出放哪（下载与导出）：设置里的文件夹找不到、退回「下载」时外框回的和样例一样") func placed() async throws {
        let home = FileManager.default.temporaryDirectory.appending(path: "himind-placed-\(UUID().uuidString)", directoryHint: .isDirectory)
        defer { try? FileManager.default.removeItem(at: home) }
        var replies: [[String: Any]] = []
        let bridge = Bridge(client: AgentClient(port: 1, configuration: .ephemeral), saver: ImageSaver(folder: home)) { replies.append($0) }
        bridge.receive(.place(id: 1, how: .init(purpose: .files, ask: false, folder: "/Volumes/拔掉的盘/导出")))
        for _ in Patience() { guard replies.isEmpty else { break }; try await Task.sleep(for: .milliseconds(10)) }
        var body = try #require(replies.first?["body"] as? [String: Any])
        #expect(body["path"] as? String == Bridge.folderPath(home))
        body["path"] = "/Users/me/Downloads"
        #expect(NSDictionary(dictionary: body) == NSDictionary(dictionary: try sample("placed") as? [String: Any] ?? [:]))
    }
}
