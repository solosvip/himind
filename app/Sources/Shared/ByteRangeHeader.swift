import Foundation

/// 按段要（Range: bytes=…）怎么读、怎么答，外框（AppScheme）和后台（回原文件的那条路）共用（媒体下载第 03 张：视频几十上百 MB，后台只读要的那段）。
/// 只认一段（bytes=a-b、bytes=a-、bytes=-n）；多段的、读不懂的当没写（回整份）。
public enum ByteRangeHeader {
    /// 照 Range 该怎么答
    public enum Answer: Equatable, Sendable {
        /// 没写、读不懂、多段的：回整份（200）
        case whole
        /// 要的那段整个在文件外面：回 416
        case outside
        /// 回这一段（206），两头都算上
        case part(start: Int, end: Int)
    }

    /// header 是 nil 就是没写；largest 是一次最多回多少字节（「从这里到结尾」时截短，播放器会接着要）
    public static func answer(_ header: String?, total: Int, largest: Int = .max) -> Answer {
        guard let header, let (start, end) = bounds(header, total: total) else { return .whole }
        guard start < total, start <= end else { return .outside }
        // 不写 start + largest - 1：largest 是 .max 时会溢出
        return .part(start: start, end: end - start >= largest ? start + largest - 1 : end)
    }

    /// 要的是第几个字节到第几个（都算上；结尾超出的截到最后一个）。读不懂、多段的是 nil；开头在文件外面的照样回，由调用的回 416
    public static func bounds(_ header: String, total: Int) -> (start: Int, end: Int)? {
        let text = header.trimmingCharacters(in: .whitespaces)
        guard text.lowercased().hasPrefix("bytes="), !text.contains(",") else { return nil }
        let parts = text.dropFirst("bytes=".count).split(separator: "-", maxSplits: 1, omittingEmptySubsequences: false)
        guard parts.count == 2 else { return nil }
        let first = parts[0].trimmingCharacters(in: .whitespaces), second = parts[1].trimmingCharacters(in: .whitespaces)
        if first.isEmpty {
            // 最后 n 个字节
            guard let count = Int(second), count > 0 else { return nil }
            return (max(0, total - count), total - 1)
        }
        guard let start = Int(first), start >= 0 else { return nil }
        if second.isEmpty { return (start, total - 1) }
        guard let end = Int(second), end >= 0 else { return nil }
        return (start, min(end, total - 1))
    }
}
