// Compression 的替身：只解 zlib 那种（没有头的 deflate），检查里造 .docx 要压的那一下也在这里
import CLinux
import Foundation
import LinuxGaps

public struct compression_algorithm: Sendable { let id: Int }
public let COMPRESSION_ZLIB = compression_algorithm(id: 0x205)

/// 回写了多少字节；坏了、放不下回 0
public func compression_decode_buffer(_ out: UnsafeMutablePointer<UInt8>, _ room: Int, _ data: UnsafePointer<UInt8>, _ size: Int,
                                      _ scratch: UnsafeMutableRawPointer?, _ algorithm: compression_algorithm) -> Int {
    max(0, Int(hm_inflate(data, Int32(size), out, Int32(room))))
}
