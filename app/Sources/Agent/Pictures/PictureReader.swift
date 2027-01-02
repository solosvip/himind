import Foundation

#if canImport(VisionKit)
import VisionKit
#endif

/// 认一张图里的字。没有字是空串；这张图读不开抛错
protocol PictureReading: Sendable {
    func read(_ file: URL) async throws -> String
}

// 用 Mac 自带的认：「实况文字」那一套（在访达、照片里能直接选中图里的字，用的就是它），全在这台 Mac 上，不联网、不花钱。
// 2027-01-02 拿 26 张真图（一万三千字）考过：字对了 96.6%，比原来用的那一套（按表格、段落认的）多 3 分，也没有整行漏掉的；折成几行的它自己接回一段。
struct MacPictureReader: PictureReading {
    struct Unsupported: Error {}

    func read(_ file: URL) async throws -> String { try await read(try PictureCanvas(file)) }

    func read(_ canvas: PictureCanvas) async throws -> String {
        #if canImport(VisionKit)
        guard ImageAnalyzer.isSupported else { throw Unsupported() }
        var said: [String] = []
        for piece in canvas.pieces(tallest: PictureText.tallest) {
            try Task.checkCancellation()
            var asked = ImageAnalyzer.Configuration([.text])
            asked.locales = ["zh-Hans", "en-US"]
            said.append(try await ImageAnalyzer().analyze(piece, orientation: .up, configuration: asked).transcript)
        }
        return PictureText.tidy(said.joined(separator: "\n"))
        #else
        // 别的系统上没有这一套：当图里没有字
        return ""
        #endif
    }
}
