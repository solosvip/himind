import Foundation
import Testing
@testable import Agent

// 大文件接着下的那一份（FileDownload）单独查：下载源不给时试几回就收场。整条下载从接口走一遍在 LocalModelTests。
@Suite struct FileDownloadTests {
    private final class Asked: @unchecked Sendable {
        private let lock = NSLock()
        private var times = 0
        var count: Int { lock.withLock { times } }
        func one() { lock.withLock { times += 1 } }
    }

    @Test("下载源回 404 还带着几句话：试满 6 次就报错，那几句不写进文件（防：当成有进展，一秒问一千来次停不下来，待定第 231 张）")
    func refusedWithWords() async throws {
        let asked = Asked()
        let server = try HTTPServer(port: 0, maxBodyBytes: 1024) { _ in
            asked.one()
            // 真停不下来时别让这条检查也跟着转：问到第 20 次改给文件，下面照次数红
            return asked.count < 20 ? Response(status: 404, body: Data("没有这个文件，这是编的一句话".utf8)) : Response(status: 200, body: Data("够了".utf8))
        }
        server.start()
        let folder = TestTemp.root.appending(path: "himind-refused-\(UUID().uuidString)"), file = folder.appending(path: "model.bin")
        defer {
            server.stop()
            try? FileManager.default.removeItem(at: folder)
        }
        let download = FileDownload(network: Downloads.offlineNetwork, retryAfter: .zero)
        let url = try #require(URL(string: "http://127.0.0.1:\(server.port)/model.bin"))
        await #expect(throws: FileDownload.Failure.self) { try await download.file(from: url, to: file, sha256: nil, size: 5000, progress: { _ in }) }
        #expect(asked.count == 6)
        #expect(FileDownload.size(file.appendingPathExtension("part")) == 0)
    }
}
