import Foundation
import ImageIO
import UniformTypeIdentifiers

// 用户自己拖进来的原图（电脑上的文件第 02 张）：和从网上下的图不一样，原图不转 WebP、不压缩，只另存一张图墙用的小图。
// 原图可能很大（手机的 48MP 照片超过下载来的图那套转换的上限），读的时候直接缩着解，不整张解开
extension ImageCoder {
    /// 列表里、图片墙上格子小时用的小图：一列 280，按两倍屏再多留一点
    static let wallWidth = 640
    /// 图片墙一行只放得下一两张时用的大一档（图片页第 01 张）：一格最宽约 960，按两倍屏
    static let wallLargeWidth = 1920
    /// 长截图的小图最高这么多（WebP 一边最长 16383）：比例不变、不裁，只是这种图会糊一点，点开看的是原图
    static let wallTallest = 8192

    static func source(_ file: URL) throws(Failure) -> CGImageSource {
        guard let source = CGImageSourceCreateWithURL(file as CFURL, nil), CGImageSourceGetCount(source) > 0 else {
            throw Failure(description: "图片打不开，文件可能是坏的")
        }
        return source
    }

    /// 已经在手里的一张图，转正以后的宽高
    static func uprightSize(of data: Data) throws(Failure) -> (width: Int, height: Int) {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil), CGImageSourceGetCount(source) > 0 else {
            throw Failure(description: "内容不是图片")
        }
        return try uprightSize(source)
    }

    /// 转正以后的宽高
    static func uprightSize(_ source: CGImageSource) throws(Failure) -> (width: Int, height: Int) {
        guard let properties = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any],
              let width = properties[kCGImagePropertyPixelWidth] as? Int, let height = properties[kCGImagePropertyPixelHeight] as? Int,
              width > 0, height > 0 else {
            throw Failure(description: "图片打不开，文件可能是坏的")
        }
        // 5～8 是转了 90 度或 270 度的
        let orientation = properties[kCGImagePropertyOrientation] as? Int ?? 1
        return orientation >= 5 ? (height, width) : (width, height)
    }

    /// 缩到最长边不超过 longest、照记着的方向转正的一张
    static func shrunk(_ source: CGImageSource, longest: Int) throws(Failure) -> CGImage {
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: longest,
        ]
        guard let image = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary) else {
            throw Failure(description: "图片打不开，文件可能是坏的")
        }
        return image
    }

    /// 交给向量模型看的一份 JPEG（模型自己还会缩到约 131 万像素）
    static func modelCopy(of file: URL, to target: URL) throws(Failure) { try modelCopy(shrunk(source(file), longest: 1600), to: target) }

    static func modelCopy(_ image: CGImage, to target: URL) throws(Failure) {
        guard let destination = CGImageDestinationCreateWithURL(target as CFURL, UTType.jpeg.identifier as CFString, 1, nil) else {
            throw Failure(description: "无法写临时图片")
        }
        CGImageDestinationAddImage(destination, image, [kCGImageDestinationLossyCompressionQuality: 0.9] as CFDictionary)
        guard CGImageDestinationFinalize(destination) else { throw Failure(description: "无法写临时图片") }
    }

    /// 图墙的小图：整张缩小、不裁，不放大
    static func wallThumbnail(of file: URL, width: Int = wallWidth) throws(Failure) -> Data {
        let source = try source(file)
        let size = try uprightSize(source)
        let scale = min(1, Double(width) / Double(size.width), Double(wallTallest) / Double(size.height))
        let longest = max(1, Int((Double(max(size.width, size.height)) * scale).rounded()))
        return try encode(try shrunk(source, longest: longest), quality: thumbnailQuality)
    }
}
