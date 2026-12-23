import Foundation

/// 读电脑上的文字类文件（MD、纯文本）共用的：认编码、太长了只取前面（电脑上的文件，第 03、04 张）
enum LocalText {
    /// 最多读前这么多：两百万字在任何一种编码里都装得下，几个 G 的日志拖进来也不会整个读进内存
    static let maxBytes = 8 << 20
    /// 最多留这么多字（两百万字够一部很长的小说）：再长，窗口排不动，按意思搜要算上几个钟头
    static let maxCharacters = 2_000_000
    static let tooLong = "文件过长，仅收录前约 200 万字，其余内容无法搜索。可通过「用默认程序打开」查看原文件全文。"
    static let unreadable = "无法识别文件中的文字，其内容无法搜索。"

    /// 读进来认出编码；shortened 是文件后面还有没读的。认不出（不是文字文件）是 nil
    static func read(_ file: URL) throws -> (text: String, shortened: Bool)? {
        let all = try Data(contentsOf: file, options: .mappedIfSafe)
        var data = all.prefix(maxBytes)
        let shortened = data.count < all.count
        // 截在换行上，别把一个字劈成两半
        if shortened, let newline = data.lastIndex(of: 0x0A) { data = data[...newline] }
        return decode(data, spare: shortened ? 3 : 0).map { ($0, shortened) }
    }

    /// 超过 maxCharacters 的只留前面（尽量在换行处断开）
    static func limited(_ text: String) -> (text: String, cut: Bool) {
        guard text.utf8.count > maxCharacters, let end = text.index(text.startIndex, offsetBy: maxCharacters, limitedBy: text.endIndex),
              end < text.endIndex else { return (text, false) }
        var head = text[..<end]
        if let newline = head.lastIndex(of: "\n"), head.distance(from: newline, to: head.endIndex) < 10_000 { head = head[..<newline] }
        return (String(head).trimmingCharacters(in: .whitespacesAndNewlines), true)
    }

    /// 认编码：带 BOM 的照 BOM；有零字节的是 UTF-16（或者根本不是文字）；再试 UTF-8，不是就 GB18030（GBK 在它里面）。
    /// spare：截过的，末尾最多几个字节可能是半个字
    private static func decode(_ data: Data, spare: Int) -> String? {
        func first(_ data: Data, _ encodings: [String.Encoding]) -> String? {
            for encoding in encodings {
                for drop in 0...spare {
                    if let text = String(data: data.dropLast(drop), encoding: encoding) { return text }
                }
            }
            return nil
        }
        if data.starts(with: [0xEF, 0xBB, 0xBF]) { return first(data.dropFirst(3), [.utf8]) }
        if data.starts(with: [0xFF, 0xFE]) { return first(data.dropFirst(2), [.utf16LittleEndian]) }
        if data.starts(with: [0xFE, 0xFF]) { return first(data.dropFirst(2), [.utf16BigEndian]) }
        // 没带 BOM 的 UTF-16 带着不少零字节；只有个把零的（日志里混进去的）照下面的读
        let sample = Array(data.prefix(4096))
        let zeros = sample.count { $0 == 0 }
        if zeros > 0, zeros * 200 >= sample.count {
            // 哪边是高位：看换行、空格的零落在哪边（光看零不行，「一」的低位字节就是零）。一个换行空格都没有的才看零
            var little = 0, big = 0
            let blank: Set<UInt8> = [9, 10, 13, 32]
            for index in stride(from: 0, to: sample.count - 1, by: 2) {
                if sample[index + 1] == 0, blank.contains(sample[index]) { little += 1 }
                if sample[index] == 0, blank.contains(sample[index + 1]) { big += 1 }
            }
            if little == big {
                for (index, byte) in sample.enumerated() where byte == 0 { if index % 2 == 1 { little += 1 } else { big += 1 } }
            }
            guard little != big else { return nil }
            let text = first(data, [little > big ? .utf16LittleEndian : .utf16BigEndian])
            // 解出来还带空字的是别的二进制文件
            return text.flatMap { $0.contains("\0") ? nil : $0 }
        }
        let chinese = String.Encoding(rawValue: CFStringConvertEncodingToNSStringEncoding(CFStringEncoding(CFStringEncodings.GB_18030_2000.rawValue)))
        return first(data, [.utf8, chinese])
    }
}
