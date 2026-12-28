import CoreGraphics
import Foundation
import ImageIO

/// 图自己带的整圈白边（提示词第 02 张）：AI 出的图、截图常在四周留一圈白，在墙上和别的图挨着，看着像缺了一块。
/// 只认四边都有、走到头突然就是画面的；白底上摆一样东西的，东西的边是一点点露出来的，不动它。
enum WhiteMargin {
    /// 裁掉以后剩下的那一块，照转正以后的原图数
    struct Crop: Sendable, Equatable {
        var x: Int, y: Int, width: Int, height: Int

        init(x: Int, y: Int, width: Int, height: Int) { (self.x, self.y, self.width, self.height) = (x, y, width, height) }

        /// 库里存成「左,上,宽,高」
        var text: String { [x, y, width, height].map(String.init).joined(separator: ",") }
        init?(_ text: String) {
            let parts = text.split(separator: ",").compactMap { Int($0) }
            guard parts.count == 4, parts[0] >= 0, parts[1] >= 0, parts[2] > 0, parts[3] > 0 else { return nil }
            self.init(x: parts[0], y: parts[1], width: parts[2], height: parts[3])
        }
    }

    /// 缩到这么大来看；比这亮的点算白；一条线上这么多点是白的，这条线算白边
    private static let looked = 1200, bright = 238, full = 0.98
    /// 白边最窄 2 个点，最宽占这一边的 12%；走到头以后 3 个点以内，要有这么多点不是白的
    private static let narrowest = 2, widest = 0.12, near = 3, sudden = 0.6

    static func crop(of file: URL) throws(ImageCoder.Failure) -> Crop? {
        let source = try ImageCoder.source(file), size = try ImageCoder.uprightSize(source)
        let image = try ImageCoder.shrunk(source, longest: looked)
        guard let inside = inside(try Shades(image)) else { return nil }
        // 缩小时边上那一点混着白，往里多收一个
        let across = Double(size.width) / Double(image.width), down = Double(size.height) / Double(image.height)
        let left = Int((Double(inside.left + 1) * across).rounded(.up)), top = Int((Double(inside.top + 1) * down).rounded(.up))
        let right = Int((Double(inside.right - 1) * across).rounded(.down)), bottom = Int((Double(inside.bottom - 1) * down).rounded(.down))
        guard right > left, bottom > top else { return nil }
        return Crop(x: left, y: top, width: right - left, height: bottom - top)
    }

    /// 四条边各走到哪里是画面；有一边没有白边、走得太远、或者画面是慢慢露出来的，整张不裁
    private static func inside(_ shades: Shades) -> (left: Int, top: Int, right: Int, bottom: Int)? {
        let width = shades.width, height = shades.height
        func depth(_ size: Int, _ line: (Int) -> Double) -> Int? {
            let most = Int(Double(size) * widest)
            return (0..<max(0, most)).first { line($0) < full }.flatMap { $0 >= narrowest ? $0 : nil }
        }
        guard let top = depth(height, { shades.white(row: $0, 0..<width) }), let left = depth(width, { shades.white(column: $0, 0..<height) }),
              let under = depth(height, { shades.white(row: height - 1 - $0, 0..<width) }),
              let after = depth(width, { shades.white(column: width - 1 - $0, 0..<height) }) else { return nil }
        let right = width - after, bottom = height - under
        func starts(_ line: (Int) -> Double) -> Bool { (0..<near).contains { 1 - line($0) >= sudden } }
        guard starts({ shades.white(row: top + $0, left..<right) }), starts({ shades.white(row: bottom - 1 - $0, left..<right) }),
              starts({ shades.white(column: left + $0, top..<bottom) }), starts({ shades.white(column: right - 1 - $0, top..<bottom) }) else { return nil }
        return (left, top, right, bottom)
    }

    /// 每个点是不是白的；透明的地方露出来的是纸，也算白
    private struct Shades {
        let width: Int, height: Int
        private let whites: [Bool]

        init(_ image: CGImage) throws(ImageCoder.Failure) {
            (width, height) = (image.width, image.height)
            let pixels = try ImageCoder.pixels(of: image, width: image.width, height: image.height)
            whites = pixels.withUnsafeBufferPointer { bytes in
                (0..<image.width * image.height).map { index in
                    let at = index * 4, alpha = Int(bytes[at + 3])
                    let light = (Int(bytes[at]) * 299 + Int(bytes[at + 1]) * 587 + Int(bytes[at + 2]) * 114) / 1000
                    return light * alpha / 255 + 255 - alpha > bright
                }
            }
        }

        /// 这一行、这一列在 span 里有几成是白的
        func white(row: Int, _ span: Range<Int>) -> Double { share(span) { whites[row * width + $0] } }
        func white(column: Int, _ span: Range<Int>) -> Double { share(span) { whites[$0 * width + column] } }
        private func share(_ span: Range<Int>, _ white: (Int) -> Bool) -> Double { Double(span.count(where: white)) / Double(max(1, span.count)) }
    }
}
