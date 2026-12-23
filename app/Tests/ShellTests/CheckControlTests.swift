import Foundation
import Synchronization
import Testing
@testable import Shell

// 检查版的口子（第 1 段第 05 张工单）：只有检查版认；领到的式子交给网页算，结果按编号交回去。
// 检查脚本开的小服务换成进程里的假的（FakeMailbox），不开端口。
@MainActor
@Suite struct CheckControlTests {
    @Test("只有检查版 himind 认这个口子") func onlyCheckBuild() {
        #expect(CheckControl.allowed(bundleID: "com.suxingxing.himind.check"))
        // 防：用户在用的 himind、没装进应用的外框也能被本机别的程序遥控
        #expect(!CheckControl.allowed(bundleID: "com.suxingxing.himind"))
        #expect(!CheckControl.allowed(bundleID: nil))
    }

    @Test("领到式子交给网页算，结果按编号交回去") func answersJobs() async throws {
        let mailbox = FakeMailbox()
        mailbox.queue(#"{"id":3,"expression":"document.title"}"#)
        var asked: [String] = []
        let control = CheckControl(port: mailbox.port, configuration: mailbox.configuration) { asked.append($0); return #""himind""# }
        await control.serveOne()
        #expect(asked == ["document.title"])
        let posted = try #require(mailbox.posted.first)
        #expect(posted["id"] as? Int == 3)
        #expect(posted["json"] as? String == #""himind""#)
    }

    @Test("算出错交回错在哪；算出 undefined 交回 null") func answersFailures() async throws {
        let mailbox = FakeMailbox()
        mailbox.queue(#"{"id":1,"expression":"oops()"}"#)
        mailbox.queue(#"{"id":2,"expression":"undefined"}"#)
        var calls = 0
        let control = CheckControl(port: mailbox.port, configuration: mailbox.configuration) { _ in
            calls += 1
            if calls == 1 { throw WebController.ScriptFailure(description: "ReferenceError: oops") }
            return nil
        }
        await control.serveOne()
        await control.serveOne()
        #expect(mailbox.posted.count == 2)
        #expect(mailbox.posted.first?["error"] as? String == "ReferenceError: oops")
        #expect(mailbox.posted.last?["json"] is NSNull)
    }

    @Test("交来「关掉网页进程」那一句：不在网页里算，叫外框杀掉网页进程，交回 true（待定第 144 张）") func killsWeb() async throws {
        let mailbox = FakeMailbox()
        mailbox.queue(#"{"id":5,"expression":"\#(CheckControl.killWeb)"}"#)
        var killed = 0, evaluated = 0
        let control = CheckControl(port: mailbox.port, configuration: mailbox.configuration, killWeb: { killed += 1 }) { _ in evaluated += 1; return nil }
        await control.serveOne()
        #expect(killed == 1 && evaluated == 0)
        let posted = try #require(mailbox.posted.first)
        #expect(posted["id"] as? Int == 5 && posted["json"] as? String == "true")
    }

    @Test("这一阵没活就不算、不交") func idleDoesNothing() async {
        let mailbox = FakeMailbox()
        var calls = 0
        let control = CheckControl(port: mailbox.port, configuration: mailbox.configuration) { _ in calls += 1; return nil }
        await control.serveOne()
        #expect(calls == 0 && mailbox.posted.isEmpty)
    }
}

/// 假的检查口：GET /next 依次给排好的式子，没有了回 204；POST /result 收下交回来的结果
final class FakeMailbox: Sendable {
    private static let nextPort = Atomic<Int>(42000)
    let port: UInt16
    private let state = Mutex<(jobs: [Data], posted: [Data])>(([], []))

    init() {
        port = UInt16(Self.nextPort.add(1, ordering: .relaxed).newValue)
        FakeMailboxProtocol.boxes.withLock { $0[Int(port)] = self }
    }

    var configuration: URLSessionConfiguration {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [FakeMailboxProtocol.self]
        return configuration
    }

    func queue(_ job: String) { state.withLock { $0.jobs.append(Data(job.utf8)) } }

    var posted: [[String: Any]] {
        state.withLock { $0.posted }.compactMap { (try? JSONSerialization.jsonObject(with: $0)) as? [String: Any] }
    }

    func answer(_ request: URLRequest, body: Data) -> (Int, Data) {
        state.withLock { state in
            switch request.url?.path {
            case "/next": return state.jobs.isEmpty ? (204, Data()) : (200, state.jobs.removeFirst())
            case "/result":
                state.posted.append(body)
                return (200, Data("{}".utf8))
            default: return (404, Data())
            }
        }
    }
}

final class FakeMailboxProtocol: URLProtocol, @unchecked Sendable {
    static let boxes = Mutex<[Int: FakeMailbox]>([:])

    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }

    override func startLoading() {
        guard let url = request.url, let box = Self.boxes.withLock({ $0[url.port ?? 0] }) else {
            return client?.urlProtocol(self, didFailWithError: URLError(.cannotConnectToHost)) ?? ()
        }
        let (status, body) = box.answer(request, body: Self.body(of: request))
        let response = HTTPURLResponse(url: url, statusCode: status, httpVersion: "HTTP/1.1", headerFields: nil)!
        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: body)
        client?.urlProtocolDidFinishLoading(self)
    }

    override func stopLoading() {}

    /// URLSession 把 POST 的内容换成了流，这里读回来
    private static func body(of request: URLRequest) -> Data {
        if let body = request.httpBody { return body }
        guard let stream = request.httpBodyStream else { return Data() }
        stream.open()
        defer { stream.close() }
        var data = Data()
        var buffer = [UInt8](repeating: 0, count: 4096)
        while stream.hasBytesAvailable {
            let count = stream.read(&buffer, maxLength: buffer.count)
            if count <= 0 { break }
            data.append(buffer, count: count)
        }
        return data
    }
}
