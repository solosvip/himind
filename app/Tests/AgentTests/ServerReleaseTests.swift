import Foundation
import Shared
import Testing
@testable import Agent

@Suite struct ServerReleaseTests {
    @Test("停掉的本地服务马上放得掉（防：超时闹钟攥着它，停掉的后台连着十来个联网会话都放不掉，开着的号越攒越多）")
    func stoppedServerReleased() async throws {
        weak var left: HTTPServer?
        do {
            // idle 写得比检查的耐心长得多：要靠闹钟到点才放得掉的话，这里一定等不到
            let server = try HTTPServer(port: 0, maxBodyBytes: 1024, idle: 600) { _ in .json(.object(["ok": .bool(true)])) }
            left = server
            server.start()
            let reply = try await RawHTTP.exchange(port: server.port, Data("GET / HTTP/1.1\r\nHost: 127.0.0.1\r\n\r\n".utf8))
            #expect(!reply.isEmpty)
            server.stop()
        }
        for _ in Patience() {
            guard left != nil else { break }
            try await Task.sleep(for: .milliseconds(10))
        }
        #expect(left == nil, "\(Patience.ranOut)：停掉的服务还被抓着")
    }
}
