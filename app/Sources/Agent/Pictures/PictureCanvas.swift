import CoreGraphics
import Foundation
import ImageIO

/// 一张要认字的图：照拍的时候的朝向摆正；太长的切成几块，一块块认
struct PictureCanvas: @unchecked Sendable {
    struct Unreadable: Error {}

    /// 一边最多多长：再宽的先缩小（系统那一套一边最多收 8192）
    static let widest = 8000

    /// 画好以后不再改
    let image: CGImage

    init(_ file: URL) throws {
        guard let source = CGImageSourceCreateWithURL(file as CFURL, nil),
              let properties = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any],
              let width = properties[kCGImagePropertyPixelWidth] as? Int,
              let height = properties[kCGImagePropertyPixelHeight] as? Int else { throw Unreadable() }
        let turned = (properties[kCGImagePropertyOrientation] as? Int ?? 1) >= 5
        let scale = min(1, Double(Self.widest) / Double(max(turned ? height : width, 1)))
        let options: [CFString: Any] = [kCGImageSourceCreateThumbnailFromImageAlways: true, kCGImageSourceCreateThumbnailWithTransform: true,
                                        kCGImageSourceThumbnailMaxPixelSize: Int(Double(max(width, height)) * scale)]
        guard let image = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary) else { throw Unreadable() }
        self.image = image
    }

    init(image: CGImage) { self.image = image }

    /// 从上到下切成几块，每块最多 tallest 高；不高的就是它自己
    func pieces(tallest: Int) -> [CGImage] {
        guard image.height > tallest else { return [image] }
        let edges = [0] + PictureText.cuts(rough(), tallest: tallest) + [image.height]
        return zip(edges, edges.dropFirst()).compactMap { top, bottom in
            image.cropping(to: CGRect(x: 0, y: top, width: image.width, height: bottom - top))
        }
    }

    /// 每一行有多花：相邻两点差多少，加起来。宽的先压窄，够看出哪一行是空的
    private func rough() -> [Int] {
        let wide = min(image.width, 480)
        guard let bytes = Self.draw(image, wide: wide, tall: image.height, gray: true) else { return [] }
        return (0..<image.height).map { row in
            let line = bytes[(row * wide)..<((row + 1) * wide)]
            return zip(line, line.dropFirst()).reduce(0) { $0 + abs(Int($1.0) - Int($1.1)) }
        }
    }

    /// 画成裸像素：gray 是一点一个字节的灰度，不然一点四个字节（红绿蓝加一个不用的）
    static func draw(_ image: CGImage, wide: Int, tall: Int, gray: Bool = false) -> [UInt8]? {
        let depth = gray ? 1 : 4
        var bytes = [UInt8](repeating: 0, count: wide * tall * depth)
        let drawn = bytes.withUnsafeMutableBytes { raw -> Bool in
            guard let context = CGContext(data: raw.baseAddress, width: wide, height: tall, bitsPerComponent: 8, bytesPerRow: wide * depth,
                                          space: gray ? CGColorSpaceCreateDeviceGray() : CGColorSpaceCreateDeviceRGB(),
                                          bitmapInfo: gray ? CGImageAlphaInfo.none.rawValue : CGImageAlphaInfo.noneSkipLast.rawValue) else { return false }
            // 透明的地方当白纸
            if !gray {
                context.setFillColor(CGColor(red: 1, green: 1, blue: 1, alpha: 1))
                context.fill(CGRect(x: 0, y: 0, width: wide, height: tall))
            }
            context.interpolationQuality = .medium
            context.draw(image, in: CGRect(x: 0, y: 0, width: wide, height: tall))
            return true
        }
        return drawn ? bytes : nil
    }
}
