import Darwin
import Foundation
import Testing
@testable import Shell

/// 问后台没等到回话时，后台不回和请求没发出去要分得开（待定 207）
@Suite struct PulseSentTests {
    @Test("请求发出去了、后台不回话：算卡住")
    func stuck() async {
        let port = SilentPort(backlog: 16)
        defer { port.shut() }
        #expect(await AgentClient(port: port.number).pulse(patience: 1) == .noAnswer, "防：真卡住了窗口不叫它重来")
    }

    @Test("请求一直没发出去（连不进去）：这一回不算数")
    func unsent() async {
        let port = SilentPort(backlog: 1)
        defer { port.shut() }
        port.fill(12)
        #expect(await AgentClient(port: port.number).pulse(patience: 1) == .unsure, "防：电脑一忙，把好好的后台重启")
    }

    @Test("回话已经到了、窗口没来得及读完就到了时限：算回话了（2026-12-23 00:12）")
    func answeredLate() async {
        let port = SilentPort(backlog: 16)
        defer { port.shut() }
        // 只回一个开头，说后面还有 100 个字节，一直不给：窗口收到了回话、这一问照样报超时
        port.answer("HTTP/1.1 200 OK\r\nContent-Type: application/json\r\nContent-Length: 100\r\n\r\n{")
        #expect(await AgentClient(port: port.number).pulse(patience: 1) == .alive(pid: nil), "防：后台回了话还说它没响应，把它重启")
    }
}

/// 本机一个只开着、从不接话的端口
private final class SilentPort {
    let number: UInt16
    private var sockets: [Int32]

    init(backlog: Int32) {
        let server = socket(AF_INET, SOCK_STREAM, 0)
        sockets = [server]
        var address = Self.address(0)
        var size = socklen_t(MemoryLayout<sockaddr_in>.size)
        withUnsafeMutablePointer(to: &address) { pointer in
            pointer.withMemoryRebound(to: sockaddr.self, capacity: 1) {
                _ = bind(server, $0, size)
                _ = listen(server, backlog)
                _ = getsockname(server, $0, &size)
            }
        }
        number = UInt16(bigEndian: address.sin_port)
    }

    func shut() { for one in sockets { close(one) } }

    /// 接一个连接，回一句 text 就晾着（连接由进程退出时收）
    func answer(_ text: String) {
        let server = sockets[0]
        Thread.detachNewThread {
            let one = accept(server, nil, nil)
            guard one >= 0 else { return }
            var asked = [UInt8](repeating: 0, count: 4096)
            _ = read(one, &asked, asked.count)
            _ = Array(text.utf8).withUnsafeBytes { write(one, $0.baseAddress, $0.count) }
        }
    }

    /// 把排队的位子占满，后来的连不进去
    func fill(_ count: Int) {
        for _ in 0..<count {
            let one = socket(AF_INET, SOCK_STREAM, 0)
            _ = fcntl(one, F_SETFL, O_NONBLOCK)
            var address = Self.address(number)
            withUnsafePointer(to: &address) { pointer in
                pointer.withMemoryRebound(to: sockaddr.self, capacity: 1) { _ = connect(one, $0, socklen_t(MemoryLayout<sockaddr_in>.size)) }
            }
            sockets.append(one)
        }
    }

    private static func address(_ port: UInt16) -> sockaddr_in {
        var address = sockaddr_in()
        address.sin_family = sa_family_t(AF_INET)
        address.sin_addr.s_addr = inet_addr("127.0.0.1")
        address.sin_port = port.bigEndian
        return address
    }
}
