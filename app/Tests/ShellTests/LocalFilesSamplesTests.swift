import Foundation
import Shared
import Testing
@testable import Shell

// 电脑上的文件那几条消息（第 01 张）：外框发给网页的和样例一样，网页发的读得懂（app/Tests/Samples/WindowMessages.json，网页那边照同一份核对）。
@Suite struct LocalFilesSamplesTests {
    private func sample(_ keys: String...) throws -> Any {
        let file = URL(filePath: #filePath).deletingLastPathComponent().appending(path: "../Samples/WindowMessages.json").standardizedFileURL
        return try keys.reduce(try JSONSerialization.jsonObject(with: Data(contentsOf: file))) { value, key in
            try #require((value as? [String: Any])?[key], "样例里没有 \(key)")
        }
    }

    private func json(_ value: Any) throws -> String {
        String(decoding: try JSONSerialization.data(withJSONObject: value, options: [.sortedKeys, .fragmentsAllowed]), as: UTF8.self)
    }

    @Test("取消添加读得懂")
    func cancel() throws {
        #expect(BridgeMessage.parse(try sample("webToShell", "cancelAdding")) == .cancelAdding)
    }

    @MainActor @Test("拷到哪了、收完了，发的和样例一样")
    func outgoing() throws {
        #expect(try json(BridgeMessage.adding(done: 1, total: 3, progress: 0.42, name: "旅行 vlog.mov")) == json(sample("shellToWeb", "adding")))
        var summary = LocalImport.Summary()
        summary.added = [.init(id: 41, source: "video", name: "旅行 vlog.mov")]
        summary.existed = [.init(id: 12, source: "video", name: "片头.mp4")]
        summary.failed = [("很大的录屏.mp4", "磁盘空间不足")]
        summary.unsupported = ["素材包.zip"]
        summary.hints = ["不支持旧版 .doc 格式，请用 Word 另存为 .docx 后重新添加"]
        summary.accepts = ["视频"]
        #expect(try json(BridgeMessage.added(summary)) == json(sample("shellToWeb", "added")))
    }

    @Test("能收哪几种：后台照样例回的读得懂")
    func kinds() throws {
        let kinds = try JSONDecoder().decode(LocalFilesAPI.Kinds.self, from: JSONSerialization.data(withJSONObject: try sample("localKinds")))
        #expect(kinds.kinds == [.init(source: "video", label: "视频", name: "视频", extensions: ["avi", "m4v", "mkv", "mov", "mp4", "webm"])])
        #expect(kinds.hints == ["doc": "不支持旧版 .doc 格式，请用 Word 另存为 .docx 后重新添加"])
    }
}
