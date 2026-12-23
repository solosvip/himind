// 系统函数里只有 Mac 有、或者两边写法不一样的几个：名字照 Mac 的，应用代码不用分两种写。
import Foundation
import Glibc

/// Glibc 里它是个枚举，socket() 要的是数
public let SOCK_STREAM: Int32 = 1

/// 同一个意思，管道上用的：Linux 不认这个号，靠下面那句不理会 SIGPIPE
public let F_SETNOSIGPIPE: Int32 = {
    signal(SIGPIPE, SIG_IGN)
    return -1
}()

/// 克隆一份：Linux 的硬盘格式没有，照抄一份，内容一样、不共用
public func clonefile(_ from: String, _ to: String, _ flags: UInt32) -> Int32 {
    (try? FileManager.default.copyItem(atPath: from, toPath: to)) == nil ? -1 : 0
}

/// Linux 没有这个连接选项：头一回用到时改成整个进程不理会 SIGPIPE，效果一样（对方先断开时不把整个进程杀掉）
public let SO_NOSIGPIPE: Int32 = {
    signal(SIGPIPE, SIG_IGN)
    return SO_KEEPALIVE
}()

extension sockaddr_in {
    /// Linux 的地址里没有这一格，写了不管
    public var sin_len: UInt8 {
        get { UInt8(MemoryLayout<sockaddr_in>.size) }
        set {}
    }
}

extension stat {
    public var st_mtimespec: timespec { st_mtim }
    public var st_ctimespec: timespec { st_ctim }
}

/// 一个进程的直接子进程有哪些，回有几个
public func proc_listchildpids(_ parent: pid_t, _ buffer: UnsafeMutableRawPointer?, _ size: Int32) -> Int32 {
    let threads = (try? FileManager.default.contentsOfDirectory(atPath: "/proc/\(parent)/task")) ?? []
    let children = threads.flatMap { thread in
        ((try? String(contentsOfFile: "/proc/\(parent)/task/\(thread)/children", encoding: .utf8)) ?? "").split(separator: " ").compactMap { pid_t($0) }
    }
    let room = Int(size) / MemoryLayout<pid_t>.size
    if let buffer { for (at, child) in children.prefix(room).enumerated() { buffer.storeBytes(of: child, toByteOffset: at * 4, as: pid_t.self) } }
    return Int32(min(children.count, room))
}

public func clock_gettime_nsec_np(_ clock: clockid_t) -> UInt64 {
    var now = timespec()
    clock_gettime(clock, &now)
    return UInt64(now.tv_sec) * 1_000_000_000 + UInt64(now.tv_nsec)
}

/// 问文件在硬盘上哪个位置（看两个文件是不是共用一份）：Linux 上问不出来，fcntl 不认这个号，应用就当成没共用
public struct log2phys {
    public var l2p_flags: UInt32 = 0
    public var l2p_contigbytes: Int64 = 0
    public var l2p_devoffset: Int64 = 0
    public init() {}
}
public let F_LOG2PHYS_EXT: Int32 = -1
