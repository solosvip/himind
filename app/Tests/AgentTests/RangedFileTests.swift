import Foundation
import Synchronization
import Testing
@testable import Agent

// 大文件一段一段要（哔哩哔哩这条线第 06 张，RangedFile）。
// 防：一段没接上就拼出坏文件；一台服务器不给就算没下成；不知道多大时拿半截当整份；没下成的原因里带着播放地址。
@Suite struct RangedFileTests {
    static let whole = Data((0..<2500).map { UInt8($0 % 251) })

    /// 照 answer 回的假服务器；收到的 Range 一回一条
    private final class Server: Sendable {
        let asked = Mutex<[String]>([])
        private let server = Mutex<HTTPServer?>(nil)

        init(_ answer: @escaping @Sendable (_ path: String, _ range: String, _ count: Int) -> Response) throws {
            let made = try HTTPServer(port: 0, maxBodyBytes: 1024) { [self] request in
                let range = request.head.headers["range"] ?? ""
                let count = asked.withLock { $0.append("\(request.path) \(range)"); return $0.count }
                return answer(request.path, range, count)
            }
            made.start()
            server.withLock { $0 = made }
        }

        func url(_ path: String) -> URL { URL(string: "http://127.0.0.1:\(server.withLock { $0?.port ?? 0 })\(path)?mid=42")! }
        func stop() { server.withLock { $0?.stop() } }
    }

    private static func fetch(_ urls: [URL], heard: @Sendable (Double) -> Void = { _ in }) async throws -> Data {
        let file = TestTemp.root.appending(path: "himind-ranged-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: file) }
        let session = URLSession(configuration: Downloads.offlineNetwork)
        try await RangedFile(session: session, referer: "https://www.bilibili.com/", piece: 1000).fetch(urls, to: file, heard: heard)
        return try Data(contentsOf: file)
    }

    @Test("一段段要、接起来和原来一样；下完一段报一回下了几成") func pieces() async throws {
        let server = try Server { _, range, _ in FakeBiliServer.part(of: Self.whole, range) }
        defer { server.stop() }
        let heard = Mutex<[Double]>([])
        #expect(try await Self.fetch([server.url("/a")]) { share in heard.withLock { $0.append(share) } } == Self.whole)
        #expect(server.asked.withLock { $0 } == ["/a bytes=0-999", "/a bytes=1000-1999", "/a bytes=2000-2999"])
        #expect(heard.withLock { $0 } == [0.4, 0.8, 1])
    }

    @Test("下到一半这台不给了：换下一台，从断的地方接着要") func switches() async throws {
        let server = try Server { path, range, count in
            path == "/a" && count > 1 ? Response(status: 403) : FakeBiliServer.part(of: Self.whole, range)
        }
        defer { server.stop() }
        #expect(try await Self.fetch([server.url("/a"), server.url("/b")]) == Self.whole)
        #expect(server.asked.withLock { $0 } == ["/a bytes=0-999", "/a bytes=1000-1999", "/b bytes=1000-1999", "/b bytes=2000-2999"])
    }

    @Test("不理会要哪一段、直接回整份的照收") func wholeAnswer() async throws {
        let server = try Server { _, _, _ in Response(status: 200, body: Self.whole) }
        defer { server.stop() }
        #expect(try await Self.fetch([server.url("/a")]) == Self.whole)
    }

    @Test("都不给：说清状态，原因里没有地址；对方忙的过会儿再试，没说多大的不当下完") func fails() async throws {
        let refused = try Server { _, _, _ in Response(status: 403) }, busy = try Server { _, _, _ in Response(status: 500) }
        let vague = try Server { _, _, _ in Response(status: 206, body: Data("半截".utf8)) }
        defer { refused.stop(); busy.stop(); vague.stop() }
        for (server, kind) in [(refused, MediaFetcher.Failure.Kind.failed), (busy, .retryLater), (vague, .failed)] {
            let failure = await #expect(throws: MediaFetcher.Failure.self) { try await Self.fetch([server.url("/a"), server.url("/b")]) }
            let said = failure?.description ?? ""
            #expect(failure?.kind == kind && !said.isEmpty && !said.contains("mid=") && !said.contains("127.0.0.1"), "\(said)")
        }
    }
}
