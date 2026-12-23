// CoreImage 的替身：Linux 上画不出、也认不出二维码，用到它们的检查留在 Mac 上。
// 应用里写着 import CoreImage.CIFilterBuiltins，Swift 的模块分不出小模块，所以 CoreImage 那个文件夹是空壳，名字都在这里。
@_exported import CoreGraphics
import Foundation

public struct CIColor: Sendable { public static let white = CIColor() }

public final class CIImage: Sendable {
    public let extent = CGRect.zero
    public init(color: CIColor) {}
    public init?(data: Data) { return nil }
    public func transformed(by turn: CGAffineTransform) -> CIImage { self }
    public func composited(over other: CIImage) -> CIImage { self }
    public func cropped(to rect: CGRect) -> CIImage { self }
}

public final class CIFilter {
    public var message = Data()
    public var correctionLevel = "M"
    public var outputImage: CIImage? { nil }
    public static func qrCodeGenerator() -> CIFilter { CIFilter() }
}

public struct CIContextOption: Hashable, Sendable {
    let name: String
    public static let useSoftwareRenderer = CIContextOption(name: "useSoftwareRenderer")
}

public final class CIContext {
    public init(options: [CIContextOption: Any]?) {}
    public func createCGImage(_ image: CIImage, from rect: CGRect) -> CGImage? { nil }
}

open class CIFeature {}
public final class CIQRCodeFeature: CIFeature { public let messageString: String? = nil }
public let CIDetectorTypeQRCode = "CIDetectorTypeQRCode"
public let CIDetectorAccuracy = "CIDetectorAccuracy"
public let CIDetectorAccuracyHigh = "CIDetectorAccuracyHigh"
public final class CIDetector {
    public init?(ofType type: String, context: CIContext?, options: [String: Any]?) { return nil }
    public func features(in image: CIImage) -> [CIFeature] { [] }
}
