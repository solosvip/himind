import CoreGraphics
import Foundation
import ImageIO
import libwebp

// 会动的图（GIF、会动的 PNG）转成会动的 WebP（GitHub这条线第 18 张）：说明书里的演示多是 GIF，只存第一帧等于没存。
// 一帧帧读、一帧帧编，内存里只有眼下这一帧；放几遍、每帧停多久照原来的。本来就是会动的 WebP 原样留着，再编一遍只会更糊。
extension ImageCoder {
    /// 宽过正文两倍的缩到这么宽：动图一帧帧都要编，照原尺寸又大又慢
    static let movingWidth = 1200
    /// 所有帧加起来最多这么多个点，超过的再缩：几分钟的录屏也能在一分钟上下编完
    static let mostMovingPixels = 1_500_000_000.0

    static func isMoving(_ data: Data) -> Bool { frames(data) != nil }

    /// 不会动的是 nil
    private static func frames(_ data: Data) -> (source: CGImageSource, count: Int)? {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil), case let count = CGImageSourceGetCount(source), count > 1,
              pause(source, 0) != nil else { return nil }
        return (source, count)
    }

    /// 不会动的是 nil
    static func moving(_ data: Data, quality: Int) throws(Failure) -> Data? {
        guard let (source, count) = frames(data), let size = canvas(source) else { return nil }
        if data.starts(with: Array("RIFF".utf8)) { return data }
        let budget = (mostMovingPixels / Double(count) / Double(size.width * size.height)).squareRoot()
        let scale = min(1, Double(movingWidth) / Double(size.width), budget)
        let width = max(1, Int((Double(size.width) * scale).rounded())), height = max(1, Int((Double(size.height) * scale).rounded()))
        guard height <= largestSide else { throw Failure(description: "图片尺寸过大（\(size.width)×\(size.height)），无法保存") }

        var options = WebPAnimEncoderOptions(), config = WebPConfig()
        guard WebPAnimEncoderOptionsInit(&options) != 0, WebPConfigInit(&config) != 0 else { throw unmade(width, height) }
        options.anim_params.loop_count = Int32(clamping: plays(source))
        options.anim_params.bgcolor = 0
        config.quality = Float(quality)
        config.method = 2
        guard let encoder = WebPAnimEncoderNew(Int32(width), Int32(height), &options) else { throw unmade(width, height) }
        defer { WebPAnimEncoderDelete(encoder) }

        var time = 0
        for index in 0..<count {
            let added = try autoreleasepool { () throws(Failure) -> Bool in
                guard let frame = CGImageSourceCreateImageAtIndex(source, index, nil) else { throw Failure(description: "无法读取图片") }
                return add(try pixels(of: frame, width: width, height: height), width, height, at: time, to: encoder, config)
            }
            guard added else { throw unmade(width, height) }
            time += pause(source, index) ?? 100
        }
        var made = WebPData()
        WebPDataInit(&made)
        defer { WebPDataClear(&made) }
        guard WebPAnimEncoderAdd(encoder, nil, Int32(clamping: time), nil) != 0, WebPAnimEncoderAssemble(encoder, &made) != 0,
              let bytes = made.bytes else { throw unmade(width, height) }
        return Data(bytes: bytes, count: made.size)
    }

    private static func add(_ pixels: [UInt8], _ width: Int, _ height: Int, at time: Int, to encoder: OpaquePointer, _ config: WebPConfig) -> Bool {
        var picture = WebPPicture(), config = config
        guard WebPPictureInit(&picture) != 0 else { return false }
        picture.use_argb = 1
        (picture.width, picture.height) = (Int32(width), Int32(height))
        defer { WebPPictureFree(&picture) }
        return WebPPictureImportRGBA(&picture, pixels, Int32(width * 4)) != 0 && WebPAnimEncoderAdd(encoder, &picture, Int32(clamping: time), &config) != 0
    }

    private static func unmade(_ width: Int, _ height: Int) -> Failure { Failure(description: "转换为 WebP 失败（动图 \(width)×\(height)）") }

    private static func canvas(_ source: CGImageSource) -> (width: Int, height: Int)? {
        guard let first = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any],
              let width = first[kCGImagePropertyPixelWidth] as? Int, let height = first[kCGImagePropertyPixelHeight] as? Int else { return nil }
        return (width, height)
    }

    /// 三种会动的格式各自把时间记在哪
    private static var kinds: [(place: CFString, pause: CFString, plays: CFString)] { [
        (kCGImagePropertyGIFDictionary, kCGImagePropertyGIFUnclampedDelayTime, kCGImagePropertyGIFLoopCount),
        (kCGImagePropertyPNGDictionary, kCGImagePropertyAPNGUnclampedDelayTime, kCGImagePropertyAPNGLoopCount),
        (kCGImagePropertyWebPDictionary, kCGImagePropertyWebPUnclampedDelayTime, kCGImagePropertyWebPLoopCount),
    ] }

    /// 这一帧停多少毫秒；没记着的不是动图（图标文件里也有好几张）。写着 10 毫秒以内的照浏览器算 100
    private static func pause(_ source: CGImageSource, _ index: Int) -> Int? {
        let about = CGImageSourceCopyPropertiesAtIndex(source, index, nil) as? [CFString: Any]
        for kind in kinds {
            guard let seconds = (about?[kind.place] as? [CFString: Any])?[kind.pause] as? Double else { continue }
            let wait = Int((seconds * 1000).rounded())
            return wait <= 10 ? 100 : wait
        }
        return nil
    }

    /// 放几遍，0 是一直放
    private static func plays(_ source: CGImageSource) -> Int {
        let about = CGImageSourceCopyProperties(source, nil) as? [CFString: Any]
        return kinds.compactMap { (about?[$0.place] as? [CFString: Any])?[$0.plays] as? Int }.first ?? 0
    }
}
