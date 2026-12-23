import CoreGraphics
import CoreImage
import CoreImage.CIFilterBuiltins
import Foundation
import ImageIO
import UniformTypeIdentifiers

// 设置「收集」里那个二维码（第 1 段第 25 张工单）：照快捷指令的 iCloud 链接，用系统自带的二维码生成器画，不另装库。
// 一格放大成 scale×scale 个像素（放大不糊边），四周留 4 格白边（iPhone 相机要这圈白边才认得出），编成 PNG 交给网页当 data: 地址。
// 白底黑格：深浅反过来有的相机认不出，所以深色模式下也不跟着变。
enum ShortcutQR {
    static let scale: CGFloat = 8
    static let quiet: CGFloat = 4

    static func dataURL(_ link: String?) -> String? {
        guard let link, !link.isEmpty, let png = png(link) else { return nil }
        return "data:image/png;base64," + png.base64EncodedString()
    }

    static func png(_ text: String) -> Data? {
        let filter = CIFilter.qrCodeGenerator()
        filter.message = Data(text.utf8)
        filter.correctionLevel = "M"
        guard let code = filter.outputImage else { return nil }
        let grown = code.transformed(by: CGAffineTransform(scaleX: scale, y: scale))
        let margin = quiet * scale
        let canvas = grown.extent.insetBy(dx: -margin, dy: -margin)
        let image = grown.composited(over: CIImage(color: .white).cropped(to: canvas))
        let context = CIContext(options: [.useSoftwareRenderer: true])
        guard let picture = context.createCGImage(image, from: canvas) else { return nil }
        let out = NSMutableData()
        guard let destination = CGImageDestinationCreateWithData(out, UTType.png.identifier as CFString, 1, nil) else { return nil }
        CGImageDestinationAddImage(destination, picture, nil)
        guard CGImageDestinationFinalize(destination) else { return nil }
        return out as Data
    }
}
