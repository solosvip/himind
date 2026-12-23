// AppKit 的替身：Linux 上没有窗口、访达和别的 Mac 程序。打开文件、打开窗口一律「没成」，屏幕一块也没有。
@_exported import CoreGraphics
@_exported import Foundation
import ImageIO

@MainActor public protocol NSApplicationDelegate: AnyObject {}

@MainActor
public final class NSApplication {
    public enum ActivationPolicy: Sendable { case regular, accessory, prohibited }
    public static let shared = NSApplication()
    public weak var delegate: (any NSApplicationDelegate)?
    @discardableResult public func setActivationPolicy(_ policy: ActivationPolicy) -> Bool { false }
    public func run() { CFRunLoopRun() }
}

public final class NSRunningApplication: Sendable {
    public let executableURL: URL? = nil
    public let isTerminated = true
    @discardableResult public func activate() -> Bool { false }
    public static func runningApplications(withBundleIdentifier id: String) -> [NSRunningApplication] { [] }
}

public final class NSWorkspace: Sendable {
    public final class OpenConfiguration: @unchecked Sendable {
        public var activates = false, createsNewApplicationInstance = false
        public init() {}
    }
    public typealias Opened = @Sendable (NSRunningApplication?, (any Error)?) -> Void
    public static let shared = NSWorkspace()
    public func urlForApplication(withBundleIdentifier id: String) -> URL? { nil }
    public func urlForApplication(toOpen url: URL) -> URL? { nil }
    public func open(_ urls: [URL], withApplicationAt app: URL, configuration: OpenConfiguration, completionHandler: Opened? = nil) {
        completionHandler?(nil, NotOnLinux("用别的程序打开文件"))
    }
    public func openApplication(at url: URL, configuration: OpenConfiguration, completionHandler: Opened? = nil) {
        completionHandler?(nil, NotOnLinux("打开窗口"))
    }
}

/// 一张图存成 PNG、看有多大：真做（ImageIO 的替身）
public final class NSBitmapImageRep {
    public enum FileType: Sendable { case png }
    public struct PropertyKey: Hashable, Sendable {}
    private let image: CGImage
    public init(cgImage: CGImage) { image = cgImage }
    public init?(data: Data) {
        guard let source = CGImageSourceCreateWithData(data, nil), let image = CGImageSourceCreateImageAtIndex(source, 0, nil) else { return nil }
        self.image = image
    }
    public var pixelsWide: Int { image.width }
    public var pixelsHigh: Int { image.height }
    public var cgImage: CGImage? { image }
    public func representation(using type: FileType, properties: [PropertyKey: Any]) -> Data? {
        let data = NSMutableData()
        guard let destination = CGImageDestinationCreateWithData(data, "public.png", 1, nil) else { return nil }
        CGImageDestinationAddImage(destination, image, nil)
        return CGImageDestinationFinalize(destination) ? data as Data : nil
    }
}
