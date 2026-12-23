// CoreGraphics 的替身：一张图和在图上画（填色、擦掉、把另一张图画进去），真画。
// 和 Mac 上一样：图里每像素四个字节，颜色先乘好透明度；画的时候原点在左下角。
import CLinux
@_exported import Foundation
@_exported import LinuxGaps

public enum CGImageAlphaInfo: UInt32, Sendable {
    case none, premultipliedLast, premultipliedFirst, last, first, noneSkipLast, noneSkipFirst, alphaOnly
}

public enum CGInterpolationQuality: Sendable { case `default`, none, low, medium, high }

public struct CGColorSpace: Sendable {
    public static let sRGB: CFString = "kCGColorSpaceSRGB"
    let channels: Int
    init(channels: Int) { self.channels = channels }
    public init?(name: CFString) { channels = 4 }
}
public func CGColorSpaceCreateDeviceRGB() -> CGColorSpace { CGColorSpace(channels: 4) }
public func CGColorSpaceCreateDeviceGray() -> CGColorSpace { CGColorSpace(channels: 1) }

public struct CGColor: Sendable {
    let parts: [Double]
    public init(gray: Double, alpha: Double) { parts = [gray, gray, gray, alpha] }
    public init(red: Double, green: Double, blue: Double, alpha: Double) { parts = [red, green, blue, alpha] }
}

public final class CGImage: @unchecked Sendable {
    public let width: Int
    public let height: Int
    public let alphaInfo: CGImageAlphaInfo
    /// 从左上角一行行往下，颜色乘好了透明度
    public let pixels: [UInt8]

    public init(width: Int, height: Int, alphaInfo: CGImageAlphaInfo, pixels: [UInt8]) {
        (self.width, self.height, self.alphaInfo, self.pixels) = (width, height, alphaInfo, pixels)
    }

    /// rect 的原点在左上角（和 Mac 上一样）
    public func cropping(to rect: CGRect) -> CGImage? {
        let left = max(0, Int(rect.minX)), top = max(0, Int(rect.minY)), right = min(width, Int(rect.maxX)), bottom = min(height, Int(rect.maxY))
        guard right > left, bottom > top else { return nil }
        let rows = (top..<bottom).flatMap { pixels[(($0 * width + left) * 4)..<(($0 * width + right) * 4)] }
        return CGImage(width: right - left, height: bottom - top, alphaInfo: alphaInfo, pixels: rows)
    }
}

public final class CGContext {
    public let width: Int
    public let height: Int
    public var interpolationQuality = CGInterpolationQuality.default
    private let stride: Int
    private let channels: Int
    private let alpha: CGImageAlphaInfo
    private let memory: UnsafeMutablePointer<UInt8>
    private let mine: Bool
    private var color: [UInt8] = [0, 0, 0, 255]

    public init?(data: UnsafeMutableRawPointer?, width: Int, height: Int, bitsPerComponent: Int, bytesPerRow: Int, space: CGColorSpace, bitmapInfo: UInt32) {
        guard width > 0, height > 0, bitsPerComponent == 8, let alpha = CGImageAlphaInfo(rawValue: bitmapInfo) else { return nil }
        (self.width, self.height, self.alpha, channels) = (width, height, alpha, space.channels)
        stride = bytesPerRow > 0 ? bytesPerRow : width * space.channels
        mine = data == nil
        if let data {
            memory = data.assumingMemoryBound(to: UInt8.self)
        } else {
            memory = .allocate(capacity: stride * height)
            memory.initialize(repeating: 0, count: stride * height)
        }
    }

    deinit { if mine { memory.deallocate() } }

    public func setFillColor(red: Double, green: Double, blue: Double, alpha: Double) {
        color = [red, green, blue].map { UInt8((min(max($0, 0), 1) * alpha * 255).rounded()) } + [UInt8((alpha * 255).rounded())]
    }

    public func setFillColor(_ color: CGColor) { setFillColor(red: color.parts[0], green: color.parts[1], blue: color.parts[2], alpha: color.parts[3]) }

    public func fill(_ rect: CGRect) { paint(rect, color, replace: false) }

    public func clear(_ rect: CGRect) { paint(rect, [0, 0, 0, 0], replace: true) }

    private func paint(_ rect: CGRect, _ color: [UInt8], replace: Bool) {
        hm_fill(memory, Int32(width), Int32(height), stride, Int32(channels), Double(rect.minX), Double(height) - Double(rect.maxY),
                Double(rect.width), Double(rect.height), color, replace ? 1 : 0)
    }

    public func draw(_ image: CGImage, in rect: CGRect) {
        hm_draw(image.pixels, Int32(image.width), Int32(image.height), memory, Int32(width), Int32(height), stride, Int32(channels),
                Double(rect.minX), Double(height) - Double(rect.maxY), Double(rect.width), Double(rect.height))
    }

    public func makeImage() -> CGImage? {
        guard channels == 4 else { return nil }
        var pixels = [UInt8](repeating: 0, count: width * height * 4)
        pixels.withUnsafeMutableBytes { all in
            for row in 0..<height { all.baseAddress!.advanced(by: row * width * 4).copyMemory(from: memory + row * stride, byteCount: width * 4) }
        }
        if alpha == .noneSkipLast { for at in Swift.stride(from: 3, to: pixels.count, by: 4) { pixels[at] = 255 } }
        return CGImage(width: width, height: height, alphaInfo: alpha, pixels: pixels)
    }
}

public struct CGAffineTransform: Sendable {
    public var a = 1.0, b = 0.0, c = 0.0, d = 1.0, tx = 0.0, ty = 0.0
    public init() {}
    public init(scaleX: Double, y: Double) { (a, d) = (scaleX, y) }
    public static let identity = CGAffineTransform()
}

extension CGSize {
    public func applying(_ turn: CGAffineTransform) -> CGSize {
        CGSize(width: Double(width) * turn.a + Double(height) * turn.c, height: Double(width) * turn.b + Double(height) * turn.d)
    }
}
