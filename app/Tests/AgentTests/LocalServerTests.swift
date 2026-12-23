import Foundation
import Testing
@testable import Agent

// 本地接口的门：只收插件和本机程序的、太大的不收、写错的说清楚哪里错（浏览器插件/通用/协议.js 的约定）。
@Suite struct LocalServerTests {
    typealias T = FakeTweets
    let save = T.collect(root: "100", [T.tweet("100")])

    @Test("网页发来的拒收，什么都不写") func rejectsWebPages() async throws {
        let agent = try await TestAgent.start()
        defer { agent.stop() }
        // 防：用户开着的任何网页都能往本机后台塞东西
        let reply = try await agent.post("/v1/collect", save, origin: "https://x.com")
        #expect(reply.status == 403)
        #expect(reply.body["status"].string == "rejected")
        #expect(reply.headers["access-control-allow-origin"] == nil)
        #expect(try agent.items().isEmpty)
        #expect(try await agent.send("OPTIONS", "/v1/collect", origin: "https://evil.example").status == 403)
    }

    @Test("只收发给本机名字的请求") func rejectsOtherHostNames() async throws {
        let agent = try await TestAgent.start()
        defer { agent.stop() }
        // 防：别的网站把域名临时指到 127.0.0.1（DNS 重绑定），它的网页不带 Origin 就读走收藏
        for host in ["Host: evil.example:\(agent.agent.port)\r\n", "Host: 127.0.0.1.evil.example\r\n", ""] {
            let head = Data("GET /v1/items HTTP/1.1\r\n\(host)\r\n".utf8)
            #expect(String(decoding: try await RawHTTP.exchange(port: agent.agent.port, head), as: UTF8.self).hasPrefix("HTTP/1.1 403"), "\(host)")
        }
        for host in ["127.0.0.1:\(agent.agent.port)", "localhost:\(agent.agent.port)", "127.0.0.1"] {
            let head = Data("GET /v1/items HTTP/1.1\r\nHost: \(host)\r\n\r\n".utf8)
            #expect(String(decoding: try await RawHTTP.exchange(port: agent.agent.port, head), as: UTF8.self).hasPrefix("HTTP/1.1 200"), "\(host)")
        }
    }

    @Test("插件的预检放行，回话带上允许插件读的头") func pluginPreflight() async throws {
        let agent = try await TestAgent.start()
        defer { agent.stop() }
        let preflight = try await agent.send("OPTIONS", "/v1/collect")
        #expect(preflight.status == 204)
        #expect(preflight.headers["access-control-allow-origin"] == TestAgent.pluginOrigin)
        #expect(preflight.headers["access-control-allow-headers"] == "Content-Type")
        let reply = try await agent.post("/v1/collect", save)
        #expect(reply.headers["access-control-allow-origin"] == TestAgent.pluginOrigin)
    }

    @Test("本机程序不带 Origin 也收") func localProgramsWithoutOrigin() async throws {
        let agent = try await TestAgent.start()
        defer { agent.stop() }
        let reply = try await agent.post("/v1/collect", save, origin: nil)
        #expect(reply.body["status"].string == "accepted")
        #expect(reply.headers["access-control-allow-origin"] == nil)
    }

    @Test("没有正文的请求马上回话") func answersRequestsWithoutBody() async throws {
        let agent = try await TestAgent.start()
        defer { agent.stop() }
        // 防：GET 不写正文长度时后台一直等正文，问的人（比如检查脚本等后台开起来）就卡住
        var head = Data("GET / HTTP/1.1\r\nHost: 127.0.0.1\r\n\r\n".utf8)
        let raw = try await RawHTTP.exchange(port: agent.agent.port, head)
        #expect(String(decoding: raw, as: UTF8.self).hasPrefix("HTTP/1.1 404"))
        // POST 不写长度的拒收，不等
        head = Data("POST /v1/collect HTTP/1.1\r\nHost: 127.0.0.1\r\n\r\n".utf8)
        #expect(String(decoding: try await RawHTTP.exchange(port: agent.agent.port, head), as: UTF8.self).hasPrefix("HTTP/1.1 411"))
    }

    @Test("正文长度写错的拒收，后台不倒") func rejectsBadContentLength() async throws {
        let agent = try await TestAgent.start()
        defer { agent.stop() }
        // 防：本机任何程序发一个长度写成 -1 的请求，后台就崩了
        for length in ["-1", "abc"] {
            let head = Data("GET / HTTP/1.1\r\nHost: 127.0.0.1\r\nContent-Length: \(length)\r\n\r\n".utf8)
            #expect(String(decoding: try await RawHTTP.exchange(port: agent.agent.port, head), as: UTF8.self).hasPrefix("HTTP/1.1 400"))
        }
        #expect(try await agent.post("/v1/collect", save).status == 200)  // 还活着
    }

    @Test("超过上限的头一到就拒收") func rejectsOversizedBodies() async throws {
        let agent = try await TestAgent.start()
        defer { agent.stop() }
        // 只发头、说正文有 16MB 多一个字节：不等正文，直接拒收
        let reply = try await agent.send("POST", "/v1/collect", contentLength: PluginProtocol.maxBodyBytes + 1)
        #expect(reply.status == 413)
        #expect(reply.body["error"].string?.contains("过大") == true)
        #expect(reply.headers["access-control-allow-origin"] == TestAgent.pluginOrigin)  // 插件读得到原因
    }

    @Test("写错的请求拒收，说明哪里不对，什么都不写") func rejectsMalformedRequests() async throws {
        let agent = try await TestAgent.start()
        defer { agent.stop() }
        func rejected(_ body: JSONValue) async throws -> String? {
            let reply = try await agent.post("/v1/collect", body)
            #expect(reply.status == 400)
            return reply.body["error"].string
        }
        func changed(_ key: String, _ value: JSONValue) -> JSONValue { save.setting([key], value) }
        let bad = try await agent.send("POST", "/v1/collect", body: Data("{不是 JSON".utf8))
        #expect(bad.status == 400)
        #expect(try await rejected(changed("version", .int(PluginProtocol.version + 1)))?.contains("版本") == true)
        // 第 1 版只有 X：别的来源照第 1 版的样子发来，是插件和 himind 没对上
        #expect(try await rejected(T.collectV1(root: "100", [T.tweet("100")]).setting(["source"], .string("weibo")))?.contains("版本") == true)
        #expect(try await rejected(changed("source", .string("weibo")))?.contains("weibo") == true)
        #expect(try await rejected(changed("action", .string("delete")))?.contains("保存还是重新抓取") == true)
        #expect(try await rejected(changed("root", .object(["kind": .string("tweet"), "id": .string("abc")])))?.contains("编号") == true)
        #expect(try await rejected(changed("root", .object(["id": .string("100")])))?.contains("哪种内容") == true)
        #expect(try await rejected(save.setting(["root", "kind"], .string("photo")))?.contains("哪种内容") == true)
        #expect(try await rejected(save.setting(["root", "kind"], .string("article")))?.contains("只能是推文") == true)
        #expect(try await rejected(save.setting(["raw", "tweets"], .array([])))?.contains("原始数据") == true)
        #expect(try await rejected(changed("raw", .null))?.contains("原始数据") == true)
        #expect(try await rejected(T.collect(root: "100", [T.tweet("101")]))?.contains("100") == true)
        #expect(try await agent.post("/v1/nothing", save).status == 404)
        #expect(try agent.items().isEmpty)
        #expect(try agent.folders(author: "@tester").isEmpty)
    }

    @Test("端口已经有人在听时报错，不悄悄换一个") func portTaken() async throws {
        let agent = try await TestAgent.start()
        defer { agent.stop() }
        let other = TestTemp.root.appending(path: "himind-agent-test-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: other) }
        #expect(throws: AgentService.PortTaken.self) {
            _ = try AgentService.start(library: other, port: agent.agent.port)
        }
    }

    @Test("后台刚停，马上就能在同一个端口再开") func restartsOnSamePortRightAway() async throws {
        // 防：刚回过话的连接在系统里还留半分钟，这时重启（升级、崩溃后被拉起）听不了端口，半分钟收不到东西
        let first = try await TestAgent.start()
        _ = try await first.post("/v1/collect", save)
        first.stop(keepLibrary: true)
        let other = TestTemp.root.appending(path: "himind-agent-test-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: other); try? FileManager.default.removeItem(at: first.library) }
        let second = try AgentService.start(library: other, port: first.agent.port)
        defer { second.stop() }
        #expect(second.port == first.agent.port)
    }
}
