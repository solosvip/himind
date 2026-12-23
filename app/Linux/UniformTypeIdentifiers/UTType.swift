// UniformTypeIdentifiers 的替身：himind 用得到的几种文件，编号、扩展名、网页上写的类型照 Mac 上的
import Foundation

public struct UTType: Hashable, Sendable {
    public let identifier: String

    private static let known: [(id: String, extensions: [String], mime: String?)] = [
        ("public.jpeg", ["jpeg", "jpg", "jpe"], "image/jpeg"), ("public.png", ["png"], "image/png"),
        ("org.webmproject.webp", ["webp"], "image/webp"), ("com.compuserve.gif", ["gif"], "image/gif"),
        ("public.heic", ["heic"], "image/heic"), ("public.avif", ["avif"], "image/avif"), ("com.microsoft.bmp", ["bmp"], "image/bmp"),
        ("public.tiff", ["tiff", "tif"], "image/tiff"), ("public.svg-image", ["svg"], "image/svg+xml"),
        ("public.mpeg-4", ["mp4"], "video/mp4"), ("com.apple.quicktime-movie", ["mov", "qt"], "video/quicktime"),
        ("com.apple.m4v-video", ["m4v"], "video/x-m4v"), ("org.webmproject.webm", ["webm"], "video/webm"),
        ("org.matroska.mkv", ["mkv"], "video/x-matroska"), ("public.avi", ["avi"], "video/avi"),
        ("com.apple.m4a-audio", ["m4a"], "audio/x-m4a"), ("public.mp3", ["mp3"], "audio/mpeg"), ("com.microsoft.waveform-audio", ["wav"], "audio/vnd.wave"),
        ("com.adobe.pdf", ["pdf"], "application/pdf"), ("net.daringfireball.markdown", ["md", "markdown"], "text/markdown"),
        ("public.plain-text", ["txt", "text"], "text/plain"), ("public.html", ["html", "htm"], "text/html"), ("public.json", ["json"], "application/json"),
        ("public.zip-archive", ["zip"], "application/zip"),
        ("org.openxmlformats.wordprocessingml.document", ["docx"], "application/vnd.openxmlformats-officedocument.wordprocessingml.document"),
    ]

    private init(known id: String) { identifier = id }

    public init?(_ identifier: String) {
        guard Self.known.contains(where: { $0.id == identifier }) else { return nil }
        self.identifier = identifier
    }

    /// 没见过的扩展名也给一个，和 Mac 上一样，只是说不出类型
    public init?(filenameExtension: String) {
        let ext = filenameExtension.lowercased()
        guard !ext.isEmpty else { return nil }
        identifier = Self.known.first { $0.extensions.contains(ext) }?.id ?? "dyn.\(ext)"
    }

    private var row: (id: String, extensions: [String], mime: String?)? { Self.known.first { $0.id == identifier } }
    public var preferredMIMEType: String? { row?.mime }
    public var preferredFilenameExtension: String? { row?.extensions.first }

    public static let jpeg = UTType(known: "public.jpeg")
    public static let png = UTType(known: "public.png")
    public static let webP = UTType(known: "org.webmproject.webp")
    public static let gif = UTType(known: "com.compuserve.gif")
    public static let heic = UTType(known: "public.heic")
    public static let pdf = UTType(known: "com.adobe.pdf")
    public static let mpeg4Movie = UTType(known: "public.mpeg-4")
}
