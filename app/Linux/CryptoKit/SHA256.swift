// CryptoKit 的替身：只有 SHA-256，真算（系统的 OpenSSL）
import CLinux
import Foundation

public struct SHA256Digest: Sequence, Hashable, Sendable, CustomStringConvertible {
    let bytes: [UInt8]
    public func makeIterator() -> IndexingIterator<[UInt8]> { bytes.makeIterator() }
    public var description: String { "SHA256 digest: " + bytes.map { String(format: "%02x", $0) }.joined() }
}

public struct SHA256 {
    private final class State {
        let raw = hm_sha256_new()
        deinit { hm_sha256_free(raw) }
    }
    private let state = State()

    public init() {}

    public mutating func update(data: Data) {
        data.withUnsafeBytes { hm_sha256_add(state.raw, $0.baseAddress, $0.count) }
    }

    public func finalize() -> SHA256Digest {
        var out = [UInt8](repeating: 0, count: 32)
        hm_sha256_end(state.raw, &out)
        return SHA256Digest(bytes: out)
    }

    public static func hash(data: Data) -> SHA256Digest {
        var one = SHA256()
        one.update(data: data)
        return one.finalize()
    }
}
