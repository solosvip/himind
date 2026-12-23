import Darwin
import Foundation

/// 把用户拖进来的一个文件拷进暂存处（电脑上的文件，第 01 张）。原来那个只读着打开，一个字不动。
/// 同一块盘上的直接克隆（几乎不多占地方、一下就好）；别的盘上的一块一块拷，报拷到哪、能停。
/// 没拷完（点了取消、盘满、读不出来）把拷了一半的删掉。
enum FileCopier {
    enum Failure: Error, CustomStringConvertible, Equatable {
        case cancelled, full, unreadable, failed(String)

        var description: String {
            switch self {
            case .cancelled: "已取消"
            case .full: "磁盘空间不足"
            case .unreadable: "无法读取此文件"
            case .failed(let why): why
            }
        }
    }

    static let chunk = 4 << 20

    /// 拷好回大小。destination 不能已经有东西。progress 是 0…1。
    /// clone 和 available 给检查换：假装不在同一块盘、假装盘快满了
    static func copy(_ source: URL, to destination: URL, clone: (URL, URL) -> Bool = FileCopier.clone,
                     available: (URL) -> Int64? = FileCopier.available,
                     isCancelled: () -> Bool = { false }, progress: (Double) -> Void = { _ in }) throws(Failure) -> Int64 {
        // 拖进来的是替身、符号链接：拷它指着的那个文件
        let real = source.resolvingSymlinksInPath()
        guard let size = size(of: real) else { throw .unreadable }
        if isCancelled() { throw .cancelled }
        if clone(real, destination) {
            chflags(destination.path(percentEncoded: false), 0)  // 原来那个锁着的话，拷出来的这份不锁（不然后台挪不动）
            progress(1)
            return size
        }
        if let free = available(destination.deletingLastPathComponent()), free < size + Int64(chunk) { throw .full }
        let input = open(real.path(percentEncoded: false), O_RDONLY)
        guard input >= 0 else { throw .unreadable }
        defer { close(input) }
        let output = open(destination.path(percentEncoded: false), O_WRONLY | O_CREAT | O_EXCL, 0o644)
        guard output >= 0 else { throw failure(errno) }
        var done = false
        defer {
            close(output)
            if !done { unlink(destination.path(percentEncoded: false)) }
        }
        var buffer = [UInt8](repeating: 0, count: chunk)
        var copied: Int64 = 0
        while true {
            if isCancelled() { throw .cancelled }
            let count = buffer.withUnsafeMutableBytes { read(input, $0.baseAddress, chunk) }
            if count == 0 { break }
            guard count > 0 else { throw .unreadable }
            var written = 0
            while written < count {
                let step = buffer.withUnsafeBytes { write(output, $0.baseAddress! + written, count - written) }
                guard step > 0 else { throw failure(errno) }
                written += step
            }
            copied += Int64(count)
            progress(size > 0 ? min(1, Double(copied) / Double(size)) : 1)
        }
        // 拷的时候原文件变了（还在下载、别的程序在写）：不收半份
        guard copied == self.size(of: real) else { throw .failed("文件正在写入，请在写入完成后重新添加") }
        done = true
        return copied
    }

    static func clone(_ source: URL, _ destination: URL) -> Bool {
        clonefile(source.path(percentEncoded: false), destination.path(percentEncoded: false), 0) == 0
    }

    /// 这块盘还能放多少。有的盘（移动硬盘常见的格式）问「能腾出多少」回 0，那就问现在空着多少
    static func available(_ folder: URL) -> Int64? {
        let values = try? folder.resourceValues(forKeys: [.volumeAvailableCapacityForImportantUsageKey, .volumeAvailableCapacityKey])
        if let free = values?.volumeAvailableCapacityForImportantUsage, free > 0 { return free }
        return values?.volumeAvailableCapacity.map(Int64.init)
    }

    private static func size(of file: URL) -> Int64? {
        var info = stat()
        guard stat(file.path(percentEncoded: false), &info) == 0, info.st_mode & S_IFMT == S_IFREG else { return nil }
        return Int64(info.st_size)
    }

    private static func failure(_ code: Int32) -> Failure {
        code == ENOSPC || code == EDQUOT ? .full : .failed("无法写入资料库（\(String(cString: strerror(code)))）")
    }
}
