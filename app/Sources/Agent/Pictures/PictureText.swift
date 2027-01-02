import Foundation

// 认图里的字，和用哪种认法无关的两件事（图片文字第 01 张）：长图从哪儿切开，认出来的字怎么收拾。
enum PictureText {
    /// 一块最多多高：实况文字一边最多收 8192；切得矮一点，小字也清楚
    static let tallest = 3000

    /// 从哪几行切开。rough 是每一行有多花（空的地方是 0 上下）：在后半截里找最宽的一条空，从它中间下刀，
    /// 一行字、一段话不会切成两半；满幅是画、没有空的，从最不花的那一行切
    static func cuts(_ rough: [Int], tallest: Int) -> [Int] {
        var out: [Int] = [], start = 0
        while rough.count - start > tallest {
            let half = rough[(start + tallest / 2)..<(start + tallest)]
            let calm = max((half.min() ?? 0) * 2, 480)
            var best = (at: half.startIndex, length: 0), run = 0
            for row in half.indices {
                run = half[row] <= calm ? run + 1 : 0
                if run > 0, run >= best.length { best = (row - run / 2, run) }
            }
            out.append(best.at)
            start = best.at
        }
        return out
    }

    /// 认出来的收拾两样：图标、花纹常被认成一个孤零零的字，去掉；AI 常被认成 Al（第二个是小写的 L），改回来
    static func tidy(_ text: String) -> String {
        text.split(whereSeparator: \.isNewline).compactMap { line in
            let line = line.replacing(/(^|[^A-Za-z])Al(?![A-Za-z])/) { "\($0.output.1)AI" }.trimmingCharacters(in: .whitespaces)
            let letters = line.filter { $0.isLetter || $0.isNumber }
            return letters.count > 1 || letters.first?.isNumber == true ? line : nil
        }.joined(separator: "\n")
    }
}
