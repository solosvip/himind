import Foundation

/// 认出来的一行：第几段里的、在整张图上从上往下从哪到哪（像素）
struct SeenLine: Equatable, Sendable {
    var text: String
    var paragraph: Int
    var top: Double
    var bottom: Double
}

// 认图里的字，和用哪种认法无关的两件事（知识库第 02 张）：长图怎么切成一段段、认出来的行怎么拼回一段段字。
enum PictureText {
    /// 一段多高；宽过 widest 的先缩小
    static let sliceHeight = 3000
    static let widest = 2000

    /// 认了从 start 起、height 高的这一段：收哪几行、下一段从哪起（nil 是认完了）。
    /// 碰着下边缘的行可能只认到半截：从它那一段的开头接着切；那一段太长（从这一段的头三分之一就开始了），从那一行自己的上边接着切
    static func cut(_ lines: [SeenLine], start: Int, height: Int, total: Int) -> (keep: [SeenLine], next: Int?) {
        let end = start + height
        guard end < total else { return (lines, nil) }
        let edge = Double(end - 40)
        // 下边缘这一截是空的：这一段认到的都收，从这里接着切
        guard let touching = lines.filter({ $0.bottom > edge }).min(by: { $0.top < $1.top }) else { return (lines, Int(edge)) }
        let floor = Double(start + height / 3)
        let paragraph = lines.filter { $0.paragraph == touching.paragraph }.map(\.top).min() ?? touching.top
        let at = paragraph > floor ? paragraph : touching.top
        guard at > floor else { return (lines, end) }
        return (lines.filter { $0.bottom <= at + 4 }, Int(at) - 4)
    }

    /// 一段一行；一段里的几行接起来，两头都是西文的中间空一格。一个词在连字符那儿断到下一行的（dew-／covered）不空
    static func join(_ lines: [SeenLine]) -> String {
        var out: [String] = [], last: Int?
        for line in lines {
            if line.paragraph == last, let held = out.last {
                let broken = held.contains(/[A-Za-z]-$/) && line.text.first?.isLowercase == true
                let spaced = held.last?.isASCII == true && line.text.first?.isASCII == true && !broken
                out[out.count - 1] = held + (spaced ? " " : "") + line.text
            } else {
                out.append(line.text)
            }
            last = line.paragraph
        }
        return out.joined(separator: "\n")
    }
}
