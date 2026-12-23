import AppKit
import Foundation
import WebKit

/// 没有像样封面的网页，列表那一张用存好的原版拍第一屏（网页这条线第 10 张）。
/// 它在资料库里记成一件要下载的图，地址是 scheme 开头的：下载队伍拿到这种地址不上网、照原版拍（MediaFetcher），
/// 缩略图、备份、删掉已下载的、重试都和别的图一样。什么时候拍、没拍成怎么办在 CoverShots
enum CoverShot {
    /// 后面跟着拍不成时退回用的图（正文第一张）的地址，没有就空着
    static let scheme = "himind-shot:"
    static let size = CGSize(width: 1280, height: 672)
    /// 网页载不完最多等这么久，载到哪拍到哪
    private static let patience: Duration = .seconds(10)
    /// 画面里不是底色的不到百分之几，当封面和没有一样
    private static let least = 0.5

    enum Shot: Sendable {
        /// PNG，size 那么大
        case picture(Data)
        /// 画面没画出来（电脑太忙、屏幕睡着）：没回话，或者整张一个颜色。过会儿再拍
        case missed
        /// 画出来了，几乎什么都没有：这个原版拍不出封面
        case blank
    }

    typealias Take = @Sendable (_ original: URL) async -> Shot

    static func address(fallback: String?) -> String { scheme + (fallback ?? "") }

    static func isShot(_ address: String) -> Bool { address.hasPrefix(scheme) }

    /// 拍不成时退回用的图；没有是 nil
    static func fallback(in address: String) -> String? {
        let rest = address.dropFirst(scheme.count)
        return rest.isEmpty ? nil : String(rest)
    }

    /// 不跑网页的程序；不联网靠原版自带的规定（PagePack.policy，跳转的标记拆的时候去掉了）
    @MainActor
    static func take(_ original: URL) async -> Shot {
        let page = HiddenPage { $0.defaultWebpagePreferences.allowsContentJavaScript = false }
        defer { page.close() }
        page.view.loadFileURL(original, allowingReadAccessTo: original.deletingLastPathComponent())
        let began = ContinuousClock.now
        while page.view.isLoading, ContinuousClock.now - began < patience { try? await Task.sleep(for: .milliseconds(50)) }
        // 载完以后字和图还要画一下
        try? await Task.sleep(for: .milliseconds(300))
        guard let shot = await page.shot(CGRect(origin: .zero, size: size)), let picture = draw(shot), let frame = LiveFrame(picture),
              frame.drawn > 0, let data = NSBitmapImageRep(cgImage: picture).representation(using: .png, properties: [:]) else { return .missed }
        return frame.drawn < least ? .blank : .picture(data)
    }

    /// 屏幕是两倍的拍出来是两倍大：统一缩到 size
    private static func draw(_ image: CGImage) -> CGImage? {
        guard let context = CGContext(data: nil, width: Int(size.width), height: Int(size.height), bitsPerComponent: 8, bytesPerRow: 0,
                                      space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue) else { return nil }
        context.interpolationQuality = .high
        context.draw(image, in: CGRect(origin: .zero, size: size))
        return context.makeImage()
    }
}
