import Foundation
import Network
import Shared
import Testing
@testable import Agent

// 共享给本机其他程序的那个服务收发的规矩（docs/adr/0018，本地模型共享第 02 张）：外来的请求在模型的队里可能排很久，
// 收全以后一直等回话、不到点就掐；对方等不及断开了，还在排的那一件跟着取消，不再交给模型算。本地接口照原来的规矩不变。
@Suite struct SharingServerRulesTests {
    @Test("收全以后排得再久也等着回话；本地接口照旧到点就断开（防：外来的排在 himind 的活后面超过半分钟，被服务自己掐了）")
    func waitsForSlowAnswer() async throws {
        // idle 是连上以后多久还没收全就断开：留三秒。0.3 秒、1 秒都短过，电脑挤的时候请求还没收全就到点，服务照规矩断开，
        // 回话是空的（待定第 188 张）；回话要等过 idle 才回，才看得出收全以后不掐。四个请求一起发，一共只等一回
        let slow: HTTPServer.Handler = { _ in
            try? await Task.sleep(for: .seconds(4))
            return .json(.object(["ok": .bool(true)]))
        }
        let shared = try HTTPServer(port: 0, maxBodyBytes: 1024, rules: SharingServer.rules, idle: 3, handler: slow)
        let local = try HTTPServer(port: 0, maxBodyBytes: 1024, idle: 3, handler: slow)
        shared.start()
        local.start()
        defer { shared.stop(); local.stop() }
        let (sharing, own) = (shared.port, local.port)
        // 翻译那两个接口例外：长文分几回问模型，过了 idle 也要回得出来（网页这条线第 06 张：原来超过 30 秒就被后台自己掐了）
        let translating = TranslateAPI.paths.map { path in Task { try await RawHTTP.exchange(port: own, Self.request(path: path), wait: 15) } }
        async let waited = RawHTTP.exchange(port: sharing, Self.request(), wait: 15)
        async let cut = RawHTTP.exchange(port: own, Self.request(), wait: 15)
        let reply = try TestAgent.reply(try await waited)
        #expect(reply.status == 200, "等过 idle 也照样回")
        let nothing = try await cut
        #expect(nothing.isEmpty, "本地接口照旧：到点没回完就断开")
        for (path, asked) in zip(TranslateAPI.paths, translating) {
            let translated = try TestAgent.reply(try await asked.value)
            #expect(translated.status == 200, "\(path) 过了 idle 照样回")
        }
    }

    @Test("交出去以后对方断开了：还在做的那一件被取消；回话写出去以后读到头不算（防：别的程序不要了，排着的照样占着模型算）")
    func cancelsOnHangUp() async throws {
        let seen = Seen()
        let server = try HTTPServer(port: 0, maxBodyBytes: 1024, rules: SharingServer.rules, idle: 5) { _ in
            await seen.mark(.started)
            do {
                try await Task.sleep(for: .seconds(5))
                await seen.mark(.finished)
            } catch {
                await seen.mark(.cancelled)
            }
            return .json(.object(["ok": .bool(true)]))
        }
        server.start()
        defer { server.stop() }
        let connection = NWConnection(host: "127.0.0.1", port: NWEndpoint.Port(rawValue: server.port)!, using: .tcp)
        connection.start(queue: .global())
        connection.send(content: Self.request(), completion: .contentProcessed { _ in })
        try await Self.until { await seen.has(.started) }
        connection.cancel()
        try await Self.until { await seen.has(.cancelled) }
        #expect(await !seen.has(.finished))

        // 平常的一回：回完自己断开，不当成对方断开（交出去的那一件已经做完）
        let quick = try HTTPServer(port: 0, maxBodyBytes: 1024, rules: SharingServer.rules) { _ in .json(.object(["ok": .bool(true)])) }
        quick.start()
        defer { quick.stop() }
        #expect(try TestAgent.reply(try await RawHTTP.exchange(port: quick.port, Self.request())).status == 200)
    }

    @Test("头一到就拒的照 OpenAI 的样子写错：带 Origin 的、Host 不是本机的、正文太大的")
    func earlyRefusals() async throws {
        let server = try HTTPServer(port: 0, maxBodyBytes: 1024, rules: SharingServer.rules) { _ in .json(.object(["ok": .bool(true)])) }
        server.start()
        defer { server.stop() }
        let web = try TestAgent.reply(try await RawHTTP.exchange(port: server.port, Self.request(extra: "Origin: https://example.com\r\n")))
        #expect(web.status == 403 && web.body["error"]["message"].string?.contains("网页") == true, "\(web.body)")
        let rebound = try TestAgent.reply(try await RawHTTP.exchange(port: server.port, Self.request(host: "evil.example")))
        #expect(rebound.status == 403 && rebound.body["error"]["type"].string != nil, "\(rebound.body)")
        let big = try TestAgent.reply(try await RawHTTP.exchange(port: server.port, Self.request(length: 4096)))
        #expect(big.status == 413 && big.body["error"]["message"].string != nil, "\(big.body)")
    }

    @Test("正文上限分开算：交音频的最多 512 MB，别的还是 32 MB（防：为收音频放大上限，算向量也能塞进几百 MB）")
    func bodyLimits() async throws {
        let server = try HTTPServer(port: 0, maxBodyBytes: SharingServer.maxAudioBytes, rules: SharingServer.rules) { _ in .json(.object([:])) }
        server.start()
        defer { server.stop() }
        let text = try TestAgent.reply(try await RawHTTP.exchange(port: server.port, Self.request(length: SharingServer.maxBodyBytes + 1)))
        #expect(text.status == 413 && text.body["error"]["message"].string?.contains("32 MB") == true, "\(text.body)")
        let audio = Self.request(path: SharingServer.audioPath, length: SharingServer.maxAudioBytes + 1)
        let long = try TestAgent.reply(try await RawHTTP.exchange(port: server.port, audio))
        #expect(long.status == 413 && long.body["error"]["message"].string?.contains("音频一回最多 512 MB") == true, "\(long.body)")
    }

    private static func request(path: String = "/v1/embeddings", host: String = "127.0.0.1", extra: String = "", length: Int = 2) -> Data {
        Data("POST \(path) HTTP/1.1\r\nHost: \(host)\r\n\(extra)Content-Length: \(length)\r\n\r\n{}".utf8)
    }

    private static func until(_ condition: @Sendable () async -> Bool) async throws {
        for _ in Patience() {
            if await condition() { return }
            try await Task.sleep(for: .milliseconds(50))
        }
        Issue.record("\(Patience.ranOut)")
    }

    private actor Seen {
        enum Step { case started, finished, cancelled }
        private var steps: Set<Step> = []
        func mark(_ step: Step) { steps.insert(step) }
        func has(_ step: Step) -> Bool { steps.contains(step) }
    }
}
