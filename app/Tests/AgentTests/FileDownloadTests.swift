import Foundation
import Testing
@testable import Agent

/// 模型、运行环境都是一个个文件下的（FileDownload），下完一个收一回尾
@Suite struct FileDownloadTests {
    @Test("一批小文件紧挨着下，下完一个收一回尾：都下得成，中途不崩（防：Linux 上收尾时去数还有哪些没下完，和正在划掉的撞上，整个程序就没了）")
    func manySmallFiles() async throws {
        let body = Data("一小段".utf8)
        let server = try HTTPServer(port: 0, maxBodyBytes: 1024) { _ in Response(status: 200, body: body) }
        server.start()
        defer { server.stop() }
        let source = try #require(URL(string: "http://127.0.0.1:\(server.port)/f"))
        let folder = TestTemp.root.appending(path: "himind-files-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: folder) }
        let download = FileDownload(network: .ephemeral, retryAfter: .zero)
        try await withThrowingTaskGroup(of: Void.self) { group in
            for lane in 0..<16 {
                group.addTask {
                    for index in 0..<200 {
                        let file = folder.appending(path: "\(lane)-\(index)")
                        try await download.file(from: source, to: file, sha256: nil, size: Int64(body.count), progress: { _ in })
                    }
                }
            }
            try await group.waitForAll()
        }
        #expect(try FileManager.default.contentsOfDirectory(atPath: folder.path).count == 16 * 200)
    }
}
