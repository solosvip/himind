// app/Linux/ 里的都只给在 Linux 上跑检查用，himind.app 里不编进去（Package.swift 只在 Linux 上加上它们）。
// 做法（2026-12-23）：苹果框架在 Linux 上用同名的替身模块顶上，应用代码照旧写 import CryptoKit、import ImageIO，一个字不用改。
// 能真干活的真干活（哈希、图片、压缩、网络连接、SQLite）；做不到的（视频、网页、PDF、提醒事项、通知）老实报「做不到」，
// 用到它们的检查留在 Mac 上跑。
//
// 这个模块补的是「不用另外 import、但 Linux 上的 Foundation 没有」的那些。
import CLinux
import Dispatch
import Foundation

public typealias CFString = String
public typealias CFData = Data
public typealias CFMutableData = NSMutableData
public typealias CFURL = URL
public typealias CFDictionary = [String: Any]
public typealias CFTypeRef = Any
public typealias OSStatus = Int32

public final class CFAllocator: Sendable {}
public let kCFAllocatorDefault: CFAllocator? = nil

/// 这台机器做不到的（没有苹果的那个框架）
public struct NotOnLinux: LocalizedError, CustomStringConvertible {
    let what: String
    public init(_ what: String) { self.what = what }
    public var description: String { "Linux 上做不到：\(what)" }
    public var errorDescription: String? { description }
}

/// Linux 上没有要提前放掉的对象，直接做
public func autoreleasepool<Failure: Error, Result>(invoking body: () throws(Failure) -> Result) throws(Failure) -> Result { try body() }

/// 主线程一直转下去（后台 main.swift 的最后一步）
public func CFRunLoopRun() { dispatchMain() }

extension URLResourceKey {
    public static let mayShareFileContentKey = URLResourceKey(rawValue: "NSURLMayShareFileContentKey")
    public static let volumeAvailableCapacityForImportantUsageKey = URLResourceKey(rawValue: "NSURLVolumeAvailableCapacityForImportantUsageKey")
}

extension URLResourceValues {
    /// ext4 没有克隆
    public var mayShareFileContent: Bool? { nil }
    /// 这里不知道问的是哪个文件夹：给根目录那块盘的（检查用的机器只有一块盘）
    public var volumeAvailableCapacityForImportantUsage: Int64? {
        (try? FileManager.default.attributesOfFileSystem(forPath: "/")[.systemFreeSize] as? NSNumber)?.int64Value
    }
}

extension FileManager {
    /// Linux 桌面的废纸篓
    public func trashItem(at url: URL, resultingItemURL: UnsafeMutablePointer<NSURL?>?) throws {
        let trash = homeDirectoryForCurrentUser.appending(path: ".local/share/Trash/files")
        try createDirectory(at: trash, withIntermediateDirectories: true)
        try moveItem(at: url, to: trash.appending(path: "\(UUID().uuidString)-\(url.lastPathComponent)"))
    }
}

extension NSData {
    public enum CompressionAlgorithm: Int, Sendable { case lzfse, lz4, lzma, zlib }

    /// 只有 zlib 那种（没有头的 deflate，和 Mac 上的一样）：检查里造 .docx 用
    public func compressed(using algorithm: CompressionAlgorithm) throws -> NSData {
        guard algorithm == .zlib else { throw NotOnLinux("这种压缩") }
        var made = 0
        guard let packed = hm_deflate([UInt8](self as Data), Int32(length), &made) else { throw NotOnLinux("压缩没成") }
        defer { hm_free(packed) }
        return NSData(bytes: packed, length: made)
    }
}
