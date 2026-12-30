import Foundation
import Network
import Shared
import Testing
@testable import Agent

// 本机两个服务收发的规矩（本地接口 17861；共享给本机其他程序的 17862，docs/adr/0018）：请求收全、交出去以后一直等到有回话，
// 只有半天没发完的才到点断开。共享的那个多一条：对方等不及断开了，还在排的那一件跟着取消，不再交给模型算。
@Suite struct SharingServerRulesTests {
    @Test("收全以后做得再久也等着回话，两个服务都一样；没发完的到点断开（防：电脑忙时保存一条要半分钟以上，插件说没连上，其实存好了）")
    func waitsForSlowAnswer() async throws {
        // idle 是连上以后多久还没收全就断开：留三秒。0.3 秒、1 秒都短过，电脑挤的时候请求还没收全就到点，服务照规矩断开，
        // 回话是空的（待定第 188 张）；回话要等过 idle 才回，才看得出收全以后不断。几个请求一起发，一共只等一回
        let slow: HTTPServer.Handler = { _ in
            try? await Task.sleep(for: .seconds(4))
            return .json(.object(["ok": .bool(true)]))
        }
        let shared = try HTTPServer(port: 0, maxBodyBytes: 1024, rules: SharingServer.rules, idle: 3, handler: slow)
        let local = try HTTPServer(port: 0, maxBodyBytes: 1024, idle: 3, handler: slow)
        shared.start()
        local.start()
        defer { shared.stop(); local.stop() }
        try await withThrowingTaskGroup(of: Void.self) { all in
            for (name, port) in [("共享的服务", shared.port), ("本地接口", local.port)] {
                all.addTask {
                    let reply = try TestAgent.reply(try await RawHTTP.exchange(port: port, Self.request(), wait: Patience.seconds))
                    #expect(reply.status == 200, "\(name)：收全了，过了 idle 照样回")
                }
                all.addTask {
                    let nothing = try await RawHTTP.exchange(port: port, Self.request().dropLast(), wait: Patience.seconds)
                    #expect(nothing.isEmpty, "\(name)：差一个字没发完，到点断开")
                }
            }
            try await all.waitForAll()
        }
    }

    @Test("回话写出去了，对方半天一点都不收：断开；收得慢、一直在收的照样给全（防：请求不断等以后，只连不收的一直占着连接和那份回话）")
    func dropsWhoNeverTakes() async throws {
        let size = 48 << 20  // 系统替两头存得下的远没有这么多，对方不收就一定写不完
        let big: HTTPServer.Handler = { _ in Response(status: 200, body: Data(count: size)) }
        let strict = try HTTPServer(port: 0, maxBodyBytes: 1024, idle: 0.5, handler: big)
        let patient = try HTTPServer(port: 0, maxBodyBytes: 1024, idle: 3, handler: big)
        strict.start()
        patient.start()
        defer { strict.stop(); patient.stop() }

        // 收得慢的：每收六兆停一下，加起来停四秒，比 idle 长
        async let slowly = Self.take(port: patient.port, size: size, pauseEvery: 6 << 20, pause: .milliseconds(500))

        // 半天不收的：过了 idle 再去收，只剩系统早先替它存着的那一点。电脑挤的时候请求没赶在 0.5 秒里收全，一个字都不回，那一回不算，再来
        var cut = false
        for _ in Patience() {  // 空等例外：每一圈都连一回，中间停一秒半才收
            let got = try await Self.take(port: strict.port, size: size, firstWait: .milliseconds(1500))
            if got > 0, got < size {
                cut = true
                break
            }
        }
        #expect(cut, "对方不收，过了 idle 没断开：\(Patience.ranOut)")
        #expect(try await slowly > size, "收得慢也要给全")  // 回话的头也算在里面，比正文多一点
    }

    /// 连上、发一个请求，过 firstWait 才开始收，每收够 pauseEvery 停 pause；返回一共收到几个字节
    private static func take(port: UInt16, size: Int, firstWait: Duration = .zero, pauseEvery: Int = .max, pause: Duration = .zero) async throws -> Int {
        let connection = NWConnection(host: "127.0.0.1", port: NWEndpoint.Port(rawValue: port)!, using: .tcp)
        connection.start(queue: .global())
        defer { connection.cancel() }
        connection.send(content: request(), completion: .contentProcessed { _ in })
        try await Task.sleep(for: firstWait)
        var total = 0, sincePause = 0
        while true {
            let (count, done) = await withCheckedContinuation { next in
                connection.receive(minimumIncompleteLength: 1, maximumLength: 1 << 20) { data, _, done, error in
                    next.resume(returning: (data?.count ?? 0, done || error != nil))
                }
            }
            total += count
            sincePause += count
            if done { return total }
            if sincePause >= pauseEvery {
                sincePause = 0
                try await Task.sleep(for: pause)
            }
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
