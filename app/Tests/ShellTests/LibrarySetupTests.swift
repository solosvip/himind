import Foundation
import Shared
import Testing
@testable import Shell

// 第一次打开 himind 问资料库放哪（第 1 段第 36 张）：网页说 ready 时叫它出第一屏，给「文稿」里那个；
// 「更换位置」弹面板，选到网盘同步的文件夹说是哪家网盘；「开始使用」只认给网页看过的位置，记下以后才叫后台开起来，
// 定好以后不再问。都在临时的「家目录」里做，面板换成直接回一个文件夹。
@MainActor
@Suite struct LibrarySetupTests {
    final class Recorder {
        var replies: [[String: Any]] = []
        var started = 0
        var picked: URL?
        var body: [String: Any]? { replies.last?["body"] as? [String: Any] }
    }

    func setup(_ home: URL, _ recorder: Recorder) -> (Bridge, LibrarySetup) {
        let setup = LibrarySetup(home: home, synced: { _ in false }, pick: { recorder.picked }, chosen: { recorder.started += 1 })
        let bridge = Bridge(client: AgentClient(port: 1, configuration: .ephemeral)) { recorder.replies.append($0) }
        bridge.setup = setup
        return (bridge, setup)
    }

    private func waitFor(_ done: () -> Bool) async throws {
        for _ in Patience() { guard !done() else { break }; try await Task.sleep(for: .milliseconds(10)) }
        try #require(done(), "\(Patience.ranOut)")
    }

    func home() throws -> URL {
        let home = FileManager.default.temporaryDirectory.appending(path: "himind-setup-\(UUID().uuidString)", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: home.appending(path: "Documents"), withIntermediateDirectories: true)
        return home
    }

    @Test("消息：library 只认 pick 和 use（use 要带完整路径）") func parses() {
        #expect(BridgeMessage.parse(["type": "library", "id": 2, "action": "pick"]) == .library(id: 2, action: .pick))
        #expect(BridgeMessage.parse(["type": "library", "id": 2, "action": "use", "path": "/a/himind资料库"]) == .library(id: 2, action: .use("/a/himind资料库")))
        for bad: [String: Any] in [["action": "use"], ["action": "use", "path": "a/b"], ["action": "move"], ["action": "pick", "id": "2"], [:]] {
            #expect(BridgeMessage.parse(["type": "library", "id": 2].merging(bad) { $1 }) == nil, "\(bad)")
        }
    }

    @Test("网页说 ready：先叫它出第一屏，给「文稿 › himind资料库」；不是第一次打开不发") func asksOnReady() throws {
        let home = try home()
        defer { try? FileManager.default.removeItem(at: home) }
        let recorder = Recorder()
        let (bridge, _) = setup(home, recorder)
        bridge.receive(.ready)
        #expect(recorder.replies.compactMap { $0["type"] as? String } == ["setup", "active"], "setup 排在 active 前面：网页听到 active 时已经知道要出第一屏（防：主界面先闪一下）")
        let setup = try #require(recorder.replies.first { $0["type"] as? String == "setup" })
        let library = try #require(setup["library"] as? [String: Any])
        #expect(library["path"] as? String == home.appending(path: "Documents/himind资料库").path(percentEncoded: false).replacingOccurrences(of: "/$", with: "", options: .regularExpression))
        #expect(library["shown"] as? String == "文稿 › himind资料库")
        #expect(library["cloud"] is NSNull)
        #expect(recorder.started == 0, "没定之前不叫后台开起来")

        let plain = Recorder()
        let other = Bridge(client: AgentClient(port: 1, configuration: .ephemeral)) { plain.replies.append($0) }
        other.receive(.ready)
        #expect(!plain.replies.contains { $0["type"] as? String == "setup" })
    }

    @Test("换一个位置：选的文件夹里放 himind资料库；选到 iCloud 云盘里说是 iCloud 云盘；点了取消回 null；网页重新加载接着给最后看到的") func picks() async throws {
        let home = try home()
        defer { try? FileManager.default.removeItem(at: home) }
        let recorder = Recorder()
        let (bridge, _) = setup(home, recorder)
        recorder.picked = home.appending(path: "资料", directoryHint: .isDirectory)
        bridge.receive(.library(id: 1, action: .pick))
        try await waitFor { recorder.replies.count == 1 }
        #expect(recorder.replies[0]["id"] as? Int == 1 && recorder.replies[0]["status"] as? Int == 200)
        #expect(recorder.body?["path"] as? String == home.appending(path: "资料/himind资料库").path(percentEncoded: false))
        #expect(recorder.body?["shown"] as? String == "资料 › himind资料库")
        #expect(recorder.body?["cloud"] is NSNull)

        recorder.picked = home.appending(path: "Library/Mobile Documents/com~apple~CloudDocs", directoryHint: .isDirectory)
        bridge.receive(.library(id: 2, action: .pick))
        try await waitFor { recorder.replies.count == 2 }
        #expect(recorder.body?["cloud"] as? String == "iCloud 云盘")

        recorder.picked = nil
        bridge.receive(.library(id: 3, action: .pick))
        try await waitFor { recorder.replies.count == 3 }
        #expect(recorder.replies[2]["body"] is NSNull, "点了取消")
        #expect(recorder.started == 0)

        // 选到一半网页重新加载：接着给最后看到的那个（防：退回「文稿」、劝阻也不见了）
        bridge.reset()
        let before = recorder.replies.count
        bridge.receive(.ready)
        let again = try #require(recorder.replies.dropFirst(before).first { $0["type"] as? String == "setup" }?["library"] as? [String: Any])
        #expect(again["cloud"] as? String == "iCloud 云盘" && again["shown"] as? String == "iCloud 云盘 › himind资料库")
    }

    @Test("开始使用：只认给网页看过的位置；记下位置以后才叫后台开起来，只叫一次；定好以后不再问、不再照办") func uses() async throws {
        let home = try home()
        defer { try? FileManager.default.removeItem(at: home) }
        let recorder = Recorder()
        let (bridge, setup) = setup(home, recorder)
        // 防：网页给一个没看过的路径，让外框把资料库记到别处
        bridge.receive(.library(id: 1, action: .use("/Users/别人/himind资料库")))
        try await waitFor { recorder.replies.count == 1 }
        #expect(recorder.replies[0]["status"] as? Int == 400)
        #expect(LibraryLocation.saved(home: home) == nil && recorder.started == 0)

        recorder.picked = home.appending(path: "资料", directoryHint: .isDirectory)
        bridge.receive(.library(id: 2, action: .pick))
        try await waitFor { recorder.replies.count == 2 }
        let picked = try #require(recorder.body?["path"] as? String)
        bridge.receive(.library(id: 3, action: .use(picked)))
        try await waitFor { recorder.replies.count == 3 }
        #expect(recorder.replies[2]["status"] as? Int == 200 && recorder.body?["path"] as? String == picked)
        #expect(LibraryLocation.saved(home: home)?.path(percentEncoded: false).hasPrefix(picked) == true)
        #expect(try String(contentsOf: home.appending(path: LibraryLocation.record), encoding: .utf8) == "~/资料/himind资料库\n")
        #expect(recorder.started == 1 && setup.done)

        // 定好以后：网页重新加载也不再出第一屏，再点也不照办
        bridge.reset()
        let before = recorder.replies.count
        bridge.receive(.ready)
        #expect(!recorder.replies.dropFirst(before).contains { $0["type"] as? String == "setup" })
        bridge.receive(.library(id: 4, action: .use(picked)))
        bridge.receive(.library(id: 5, action: .pick))
        try await waitFor { recorder.replies.filter { $0["type"] as? String == "response" }.count == 5 }
        #expect(recorder.replies.suffix(2).allSatisfy { $0["status"] as? Int == 409 })
        #expect(recorder.started == 1)
    }
}
