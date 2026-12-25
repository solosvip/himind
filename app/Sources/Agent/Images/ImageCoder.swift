import AVFoundation
import CoreGraphics
import Foundation
import ImageIO
import libwebp

// 图片转 WebP（规格「收件与处理流水线」，做法见 .scratch/推特这条线/issues/05）：系统读得懂的图（JPEG、PNG、WebP……）
// 先用系统读成像素，再用官方的 libwebp 编成 WebP。只存像素，照片里的拍摄信息（含位置）不带过去。
enum ImageCoder {
    struct Failure: Error, CustomStringConvertible {
        let description: String
    }

    /// 列表里的图最宽是推文那一栏（DESIGN.md 令牌 reading-w：600），缩略图按两倍
    static let thumbnailWidth = 1200
    /// 列表里竖图最高 9:16，再高就上下各裁一点（DESIGN.md「推文配图」）：缩略图照这样裁，长截图不占一大块
    static let thumbnailTallest = 16.0 / 9.0
    /// 缩略图只在列表里看，质量不跟设置走
    static let thumbnailQuality = 80
    /// WebP 一边最长 16383；总点数再设个上限：读成像素一个点 4 个字节，再大内存一下子涨太多（X 的图最大 4096×4096）
    static let largestSide = 16383
    static let mostPixels = 32_000_000

    struct Encoded {
        let file: Data
        let thumbnail: Data?
    }

    /// 原尺寸转成 WebP；thumbnail 时顺便出一张缩略图（同一份像素，不用再读一遍）。moves：会动的存成会动的（ImageCoder+Moving），缩略图取第一帧
    static func webp(_ data: Data, quality: Int, thumbnail: Bool, moves: Bool = false) throws(Failure) -> Encoded {
        let image = try decode(data)
        let small = thumbnail ? try encode(scaledForList(image), quality: thumbnailQuality) : nil
        if moves, let moving = try moving(data, quality: quality) { return Encoded(file: moving, thumbnail: small) }
        return Encoded(file: try encode(image, quality: quality), thumbnail: small)
    }

    /// 从已经存好的图（那张 WebP）重做缩略图
    static func thumbnail(ofImage data: Data) throws(Failure) -> Data {
        try encode(scaledForList(decode(data)), quality: thumbnailQuality)
    }

    /// 缩到最多这么宽，留得清楚一点（以后换上时照设置再转一回）
    static func fitted(_ data: Data, width: Int) throws(Failure) -> Data { try encode(scaled(decode(data), width: width), quality: 92) }

    /// 动图、拖进来的视频的缩略图：取一帧。动图取第一帧；视频（cover）取第 1 秒那一帧（开头常常是黑的），不到 2 秒的取正中间
    static func thumbnail(ofClip file: URL, cover: Bool = false) async throws(Failure) -> Data {
        let asset = AVURLAsset(url: file)
        let generator = AVAssetImageGenerator(asset: asset)
        generator.appliesPreferredTrackTransform = true
        var at = CMTime.zero
        if cover {
            let length = (try? await asset.load(.duration).seconds) ?? 0
            at = CMTime(seconds: length.isFinite ? min(1, max(0, length / 2)) : 0, preferredTimescale: 600)
            generator.requestedTimeToleranceBefore = CMTime(seconds: 0.25, preferredTimescale: 600)
            generator.requestedTimeToleranceAfter = CMTime(seconds: 0.25, preferredTimescale: 600)
        }
        let image: CGImage
        do { image = try await generator.image(at: at).image } catch {
            throw Failure(description: cover ? "视频 \(file.lastPathComponent) 无法截取封面" : "动图 \(file.lastPathComponent) 无法读取第一帧")
        }
        return try encode(scaledForList(image), quality: thumbnailQuality)
    }

    /// 读成像素，照片里记着的方向转正。先只看尺寸，太大的不读
    static func decode(_ data: Data) throws(Failure) -> CGImage {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil), CGImageSourceGetCount(source) > 0,
              let properties = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any],
              let width = properties[kCGImagePropertyPixelWidth] as? Int, let height = properties[kCGImagePropertyPixelHeight] as? Int else {
            throw Failure(description: "下载的内容不是图片")
        }
        guard width <= largestSide, height <= largestSide, width * height <= mostPixels else {
            throw Failure(description: "图片尺寸过大（\(width)×\(height)），无法保存")
        }
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: max(width, height),  // 原尺寸，只借它把方向转正
        ]
        guard let image = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary) else {
            throw Failure(description: "无法读取图片")
        }
        return image
    }

    /// 比列表两倍宽还宽的缩到那么宽，高按比例；比 9:16 还高的上下各裁一点，留中间。不够宽也不太高的原样
    private static func scaledForList(_ image: CGImage) throws(Failure) -> CGImage { try scaled(image, width: thumbnailWidth) }

    private static func scaled(_ image: CGImage, width most: Int) throws(Failure) -> CGImage {
        let width = min(image.width, most)
        let height = max(1, Int((Double(image.height) * Double(width) / Double(image.width)).rounded()))
        let kept = min(height, Int((Double(width) * thumbnailTallest).rounded()))
        guard width != image.width || kept != height else { return image }
        guard let context = rgbaContext(width: width, height: kept, data: nil) else { throw Failure(description: "无法生成缩略图") }
        context.interpolationQuality = .high
        context.draw(image, in: CGRect(x: 0, y: -Double(height - kept) / 2, width: Double(width), height: Double(height)))
        guard let scaled = context.makeImage() else { throw Failure(description: "无法生成缩略图") }
        return scaled
    }

    /// 用 libwebp 编成有损 WebP（不做无损：照片转无损大 2～4 倍又不更清楚）
    static func encode(_ image: CGImage, quality: Int) throws(Failure) -> Data {
        let width = image.width, height = image.height
        var output: UnsafeMutablePointer<UInt8>?
        let size = WebPEncodeRGBA(try pixels(of: image, width: width, height: height), Int32(width), Int32(height), Int32(width * 4), Float(quality), &output)
        guard size > 0, let output else { throw Failure(description: "转换为 WebP 失败（图片 \(width)×\(height)）") }
        defer { WebPFree(output) }
        return Data(bytes: output, count: size)
    }

    /// 画成这么大，读成 WebP 要的像素
    static func pixels(of image: CGImage, width: Int, height: Int) throws(Failure) -> [UInt8] {
        var pixels = [UInt8](repeating: 0, count: width * 4 * height)
        let drawn = pixels.withUnsafeMutableBytes { buffer in
            guard let context = rgbaContext(width: width, height: height, data: buffer.baseAddress) else { return false }
            context.interpolationQuality = .high
            context.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
            return true
        }
        guard drawn else { throw Failure(description: "无法读取图片") }
        if hasAlpha(image) { unpremultiply(&pixels) }
        return pixels
    }

    /// 每个点 4 个字节：红绿蓝和透明度，颜色按 sRGB（WebP 默认就是 sRGB，别的色彩空间在这里换过来）
    private static func rgbaContext(width: Int, height: Int, data: UnsafeMutableRawPointer?) -> CGContext? {
        CGContext(data: data, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width * 4,
                  space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
    }

    private static func hasAlpha(_ image: CGImage) -> Bool {
        ![.none, .noneSkipFirst, .noneSkipLast].contains(image.alphaInfo)
    }

    /// 系统画出来的像素是乘过透明度的，WebP 要没乘过的：半透明的点把颜色除回去
    private static func unpremultiply(_ pixels: inout [UInt8]) {
        for index in Swift.stride(from: 0, to: pixels.count, by: 4) {
            let alpha = Int(pixels[index + 3])
            guard alpha > 0, alpha < 255 else { continue }
            for channel in 0..<3 { pixels[index + channel] = UInt8(min(255, (Int(pixels[index + channel]) * 255 + alpha / 2) / alpha)) }
        }
    }
}
