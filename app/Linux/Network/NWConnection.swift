// Network 的替身：连一个 TCP 端口、发、收，真连（系统的 socket）。himind 敲端口（PortProbe）和检查里最简单的 HTTP 客户端用它。
import Foundation
import Glibc

public enum NWError: Error, Equatable, Sendable { case posix(POSIXErrorCode) }

public enum NWEndpoint {
    public struct Host: ExpressibleByStringLiteral, Sendable {
        let name: String
        public init(_ name: String) { self.name = name }
        public init(stringLiteral name: String) { self.name = name }
    }

    public struct Port: Sendable {
        public let rawValue: UInt16
        public init?(rawValue: UInt16) { self.rawValue = rawValue }
    }
}

public struct NWParameters: Sendable { public static let tcp = NWParameters() }

public final class NWConnection: @unchecked Sendable {
    public enum State: Sendable { case setup, waiting(NWError), preparing, ready, failed(NWError), cancelled }
    public enum SendCompletion { case contentProcessed(@Sendable (NWError?) -> Void) }
    public final class ContentContext: Sendable {}

    private let host: String, port: UInt16
    /// 连和发排一队，收另排一队：两边都是等着的写法，互相不挡
    private let sending = DispatchQueue(label: "NWConnection 发"), reading = DispatchQueue(label: "NWConnection 收")
    private let opened = DispatchSemaphore(value: 0)
    private let lock = NSLock()
    private var handler: (@Sendable (State) -> Void)?
    private var socket: Int32 = -1
    private var cancelled = false

    public init(host: NWEndpoint.Host, port: NWEndpoint.Port, using parameters: NWParameters) { (self.host, self.port) = (host.name, port.rawValue) }

    /// 收发的活都拿着这个对象，都做完了才走到这里
    deinit { if socket >= 0 { close(socket) } }

    public var stateUpdateHandler: (@Sendable (State) -> Void)? {
        get { lock.withLock { handler } }
        set { lock.withLock { handler = newValue } }
    }

    public func start(queue: DispatchQueue) {
        sending.async { [self] in
            let result = connected()
            let stopped = lock.withLock {
                if case .success(let made) = result { socket = made }
                return cancelled
            }
            if stopped, case .success(let made) = result { shutdown(made, Int32(SHUT_RDWR)) }
            opened.signal()
            switch result {
            case .success: stateUpdateHandler?(.ready)
            case .failure(let error): stateUpdateHandler?(.failed(error))
            }
        }
    }

    public func cancel() {
        let open = lock.withLock {
            cancelled = true
            return socket
        }
        if open >= 0 { shutdown(open, Int32(SHUT_RDWR)) }
    }

    public func send(content: Data?, completion: SendCompletion) {
        guard case .contentProcessed(let done) = completion else { return }
        sending.async { [self] in
            let bytes = [UInt8](content ?? Data())
            var sent = 0
            while sent < bytes.count {
                let count = bytes.withUnsafeBytes { Glibc.send(current, $0.baseAddress! + sent, bytes.count - sent, Int32(MSG_NOSIGNAL)) }
                if count <= 0 { return done(Self.error()) }
                sent += count
            }
            done(nil)
        }
    }

    public func receive(minimumIncompleteLength: Int, maximumLength: Int,
                        completion: @escaping @Sendable (Data?, ContentContext?, Bool, NWError?) -> Void) {
        reading.async { [self] in
            opened.wait()   // 连上了（或者没连上）才往下
            opened.signal()
            var bytes = [UInt8](repeating: 0, count: min(maximumLength, 1 << 16))
            let count = recv(current, &bytes, bytes.count, 0)
            if count > 0 { return completion(Data(bytes[..<count]), nil, false, nil) }
            completion(nil, nil, count == 0, count == 0 ? nil : Self.error())
        }
    }

    private var current: Int32 { lock.withLock { socket } }

    private static func error() -> NWError { .posix(POSIXErrorCode(rawValue: errno) ?? .EIO) }

    private func connected() -> Result<Int32, NWError> {
        var hints = addrinfo(), found: UnsafeMutablePointer<addrinfo>?
        hints.ai_socktype = Int32(Glibc.SOCK_STREAM.rawValue)
        guard getaddrinfo(host, String(port), &hints, &found) == 0 else { return .failure(.posix(.EHOSTUNREACH)) }
        defer { freeaddrinfo(found) }
        var last = NWError.posix(.EHOSTUNREACH), next = found
        while let one = next?.pointee {
            let made = Glibc.socket(one.ai_family, one.ai_socktype, one.ai_protocol)
            if made >= 0 {
                if connect(made, one.ai_addr, one.ai_addrlen) == 0 { return .success(made) }
                last = Self.error()
                close(made)
            }
            next = one.ai_next
        }
        return .failure(last)
    }
}
