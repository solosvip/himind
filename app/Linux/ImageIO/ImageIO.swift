// ImageIO 的替身：读 PNG、JPEG、GIF（第一帧）、WebP，写 PNG、JPEG、WebP，真读真写（stb 和谷歌的 libwebp）。
// 会动的图只读得到第一帧，看着都是不会动的：查动图的检查留在 Mac 上。
// HEIC、AVIF 读写不了，用到它们的检查留在 Mac 上。
import CLinux
@_exported import CoreGraphics
import Foundation
import libwebp

public let kCGImagePropertyPixelWidth: CFString = "PixelWidth"
public let kCGImagePropertyPixelHeight: CFString = "PixelHeight"
public let kCGImagePropertyOrientation: CFString = "Orientation"
public let kCGImageSourceCreateThumbnailFromImageAlways: CFString = "kCGImageSourceCreateThumbnailFromImageAlways"
public let kCGImageSourceCreateThumbnailWithTransform: CFString = "kCGImageSourceCreateThumbnailWithTransform"
public let kCGImageSourceThumbnailMaxPixelSize: CFString = "kCGImageSourceThumbnailMaxPixelSize"
public let kCGImageDestinationLossyCompressionQuality: CFString = "kCGImageDestinationLossyCompressionQuality"

public let kCGImagePropertyGIFDictionary: CFString = "{GIF}"
public let kCGImagePropertyGIFUnclampedDelayTime: CFString = "UnclampedDelayTime"
public let kCGImagePropertyGIFLoopCount: CFString = "LoopCount"
public let kCGImagePropertyPNGDictionary: CFString = "{PNG}"
public let kCGImagePropertyAPNGUnclampedDelayTime: CFString = "UnclampedDelayTime"
public let kCGImagePropertyAPNGLoopCount: CFString = "LoopCount"
public let kCGImagePropertyWebPDictionary: CFString = "{WebP}"
public let kCGImagePropertyWebPUnclampedDelayTime: CFString = "UnclampedDelayTime"
public let kCGImagePropertyWebPLoopCount: CFString = "LoopCount"

public final class CGImageSource: @unchecked Sendable {
    let data: Data
    let size: (width: Int, height: Int)?

    init(_ data: Data) {
        self.data = data
        size = data.withUnsafeBytes { raw in
            let bytes = raw.bindMemory(to: UInt8.self)
            var width: Int32 = 0, height: Int32 = 0
            guard WebPGetInfo(bytes.baseAddress, bytes.count, &width, &height) != 0
                    || hm_image_size(bytes.baseAddress, bytes.count, &width, &height) != 0 else { return nil }
            return (Int(width), Int(height))
        }
    }

    func decoded() -> CGImage? {
        data.withUnsafeBytes { raw in
            let bytes = raw.bindMemory(to: UInt8.self)
            var width: Int32 = 0, height: Int32 = 0, alpha: Int32 = 0
            let found: UnsafeMutablePointer<UInt8>?, free: (UnsafeMutableRawPointer?) -> Void
            if WebPGetInfo(bytes.baseAddress, bytes.count, &width, &height) != 0 {
                var features = WebPBitstreamFeatures()
                WebPGetFeatures(bytes.baseAddress, bytes.count, &features)
                alpha = features.has_alpha
                (found, free) = (WebPDecodeRGBA(bytes.baseAddress, bytes.count, &width, &height), { WebPFree($0) })
            } else {
                (found, free) = (hm_image_decode(bytes.baseAddress, bytes.count, &width, &height, &alpha), { hm_free($0) })
            }
            guard let found else { return nil }
            defer { free(found) }
            let count = Int(width) * Int(height)
            hm_premultiply(found, count)
            return CGImage(width: Int(width), height: Int(height), alphaInfo: alpha != 0 ? .premultipliedLast : .noneSkipLast,
                           pixels: Array(UnsafeBufferPointer(start: found, count: count * 4)))
        }
    }
}

public func CGImageSourceCreateWithData(_ data: CFData, _ options: CFDictionary?) -> CGImageSource? { CGImageSource(data) }
public func CGImageSourceCreateWithURL(_ url: CFURL, _ options: CFDictionary?) -> CGImageSource? { (try? Data(contentsOf: url)).map(CGImageSource.init) }
public func CGImageSourceGetCount(_ source: CGImageSource) -> Int { source.size == nil ? 0 : 1 }

public func CGImageSourceCopyProperties(_ source: CGImageSource, _ options: CFDictionary?) -> CFDictionary? { nil }

public func CGImageSourceCopyPropertiesAtIndex(_ source: CGImageSource, _ index: Int, _ options: CFDictionary?) -> CFDictionary? {
    source.size.map { [kCGImagePropertyPixelWidth: $0.width, kCGImagePropertyPixelHeight: $0.height] }
}

public func CGImageSourceCreateImageAtIndex(_ source: CGImageSource, _ index: Int, _ options: CFDictionary?) -> CGImage? { source.decoded() }

public func CGImageSourceCreateThumbnailAtIndex(_ source: CGImageSource, _ index: Int, _ options: CFDictionary?) -> CGImage? {
    guard let whole = source.decoded() else { return nil }
    let longest = options?[kCGImageSourceThumbnailMaxPixelSize] as? Int ?? .max
    let scale = Double(longest) / Double(max(whole.width, whole.height))
    guard scale < 1 else { return whole }
    let width = max(1, Int((Double(whole.width) * scale).rounded())), height = max(1, Int((Double(whole.height) * scale).rounded()))
    let context = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpaceCreateDeviceRGB(),
                            bitmapInfo: whole.alphaInfo.rawValue)
    context?.draw(whole, in: CGRect(x: 0, y: 0, width: width, height: height))
    return context?.makeImage()
}

public final class CGImageDestination {
    let type: String
    let finish: (Data) -> Bool
    var image: CGImage?
    var quality = 0.8
    init(type: String, finish: @escaping (Data) -> Bool) { (self.type, self.finish) = (type, finish) }
}

private let writable: Set<String> = ["public.png", "public.jpeg", "org.webmproject.webp"]

public func CGImageDestinationCreateWithData(_ data: CFMutableData, _ type: CFString, _ count: Int, _ options: CFDictionary?) -> CGImageDestination? {
    writable.contains(type) ? CGImageDestination(type: type) { data.append($0); return true } : nil
}

public func CGImageDestinationCreateWithURL(_ url: CFURL, _ type: CFString, _ count: Int, _ options: CFDictionary?) -> CGImageDestination? {
    writable.contains(type) ? CGImageDestination(type: type) { (try? $0.write(to: url)) != nil } : nil
}

public func CGImageDestinationAddImage(_ destination: CGImageDestination, _ image: CGImage, _ properties: CFDictionary?) {
    destination.image = image
    if let quality = properties?[kCGImageDestinationLossyCompressionQuality] as? Double { destination.quality = quality }
}

public func CGImageDestinationFinalize(_ destination: CGImageDestination) -> Bool {
    guard let image = destination.image else { return false }
    var pixels = image.pixels
    hm_unpremultiply(&pixels, image.width * image.height)
    let width = Int32(image.width), height = Int32(image.height)
    var size = 0
    var made: UnsafeMutablePointer<UInt8>?
    switch destination.type {
    case "public.png": made = hm_png_encode(pixels, width, height, &size)
    case "public.jpeg": made = hm_jpeg_encode(pixels, width, height, Int32(destination.quality * 100), &size)
    default:
        size = Int(WebPEncodeRGBA(pixels, width, height, width * 4, Float(destination.quality * 100), &made))
        defer { WebPFree(made) }
        return made.map { size > 0 && destination.finish(Data(bytes: $0, count: size)) } ?? false
    }
    defer { hm_free(made) }
    return made.map { size > 0 && destination.finish(Data(bytes: $0, count: size)) } ?? false
}
