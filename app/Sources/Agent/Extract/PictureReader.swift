import Foundation

#if canImport(Vision)
import CoreGraphics
import ImageIO
import Vision
#endif

/// 认一张图里的字。没有字是空串；这张图读不开抛错
protocol PictureReading: Sendable {
    func read(_ file: URL) async throws -> String
}

#if canImport(Vision)

// 用系统自带的认（知识库第 02 张）：全在这台 Mac 上，不联网、不花钱。语言写死简体中文、英文；宽图先缩小；长图切开认（PictureText）。
struct PictureReader: PictureReading {
    struct Unreadable: Error {}

    func read(_ file: URL) async throws -> String {
        let image = try Self.load(file)
        var lines: [SeenLine] = [], start = 0, paragraph = 0
        while start < image.height {
            try Task.checkCancellation()
            let height = min(PictureText.sliceHeight, image.height - start)
            guard let slice = image.cropping(to: CGRect(x: 0, y: start, width: image.width, height: height)) else { throw Unreadable() }
            var request = RecognizeDocumentsRequest()
            request.textRecognitionOptions.automaticallyDetectLanguage = false
            request.textRecognitionOptions.recognitionLanguages = [Locale.Language(identifier: "zh-Hans"), Locale.Language(identifier: "en-US")]
            var seen: [SeenLine] = []
            for observation in try await request.perform(on: slice, orientation: nil) {
                for block in observation.document.paragraphs {
                    paragraph += 1
                    for line in block.lines {
                        // 认法给的位置是 0～1、从下往上数
                        let top = 1 - Double(max(line.topLeft.y, line.topRight.y))
                        let bottom = 1 - Double(min(line.bottomLeft.y, line.bottomRight.y))
                        seen.append(SeenLine(text: line.transcript, paragraph: paragraph, top: Double(start) + top * Double(height),
                                             bottom: Double(start) + bottom * Double(height)))
                    }
                }
            }
            let cut = PictureText.cut(seen, start: start, height: height, total: image.height)
            lines += cut.keep
            guard let next = cut.next, next > start else { break }
            start = next
        }
        return PictureText.join(lines)
    }

    /// 读进来：照拍照时的朝向摆正，宽过 widest 的缩小
    static func load(_ file: URL) throws -> CGImage {
        guard let source = CGImageSourceCreateWithURL(file as CFURL, nil),
              let properties = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any],
              let width = properties[kCGImagePropertyPixelWidth] as? Int,
              let height = properties[kCGImagePropertyPixelHeight] as? Int else { throw Unreadable() }
        let turned = (properties[kCGImagePropertyOrientation] as? Int ?? 1) >= 5
        let scale = min(1, Double(PictureText.widest) / Double(max(turned ? height : width, 1)))
        let options: [CFString: Any] = [kCGImageSourceCreateThumbnailFromImageAlways: true, kCGImageSourceCreateThumbnailWithTransform: true,
                                        kCGImageSourceThumbnailMaxPixelSize: Int(Double(max(width, height)) * scale)]
        guard let image = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary) else { throw Unreadable() }
        return image
    }
}

#else

/// 别的系统上没有这一套认法：当图里没有字
struct PictureReader: PictureReading {
    func read(_ file: URL) async throws -> String { "" }
}

#endif
