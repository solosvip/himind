import CoreGraphics
import Foundation
import ImageIO
import UniformTypeIdentifiers

// 看大图里的「存图片」（第 1 段第 20 张工单，规格用户故事 43）：把资料库里那张原图存进「下载」，原尺寸。
// 资料库里的图都是 WebP：存 WebP 原样拷一份（不重新压，一点不损失、尺寸不变）；存 PNG 用系统读成像素再写成 PNG（到处都能打开）。
// 动图在资料库里是 MP4（X 的动图本来就是循环播的短视频）：原样拷一份 MP4（待定第 42 张）。
// 名字是网页给的（「@账号 发布日期 第几张」），去掉文件名里不能有的字；重名的照访达的样子加「 2」「 3」，不盖掉原来的。
struct ImageSaver {
    enum Format: String, Sendable {
        case webp, png, mp4

        /// 资料库里的这个文件能不能存成这种：图片（.webp）存成 WebP、PNG，动图（.mp4）只存 MP4
        func fits(_ file: String) -> Bool {
            file.hasSuffix(".mp4") ? self == .mp4 : file.hasSuffix(".webp") && self != .mp4
        }
    }

    struct Failure: Error, CustomStringConvertible, Equatable {
        let description: String
    }

    /// 存到哪个文件夹：平时是「下载」，检查版是检查给的临时文件夹（ShellOptions 的 --saved）
    let folder: URL

    /// 名字最多几个字（不算扩展名）
    static let longestName = 120

    /// 用户的「下载」文件夹
    static var downloads: URL {
        FileManager.default.urls(for: .downloadsDirectory, in: .userDomainMask).first
            ?? FileManager.default.homeDirectoryForCurrentUser.appending(path: "Downloads", directoryHint: .isDirectory)
    }

    /// 存好了回存成的那个文件
    func save(_ data: Data, as format: Format, name: String) throws(Failure) -> URL {
        let body: Data
        switch format {
        case .webp:
            guard Self.isWebP(data) else { throw Failure(description: "此图片不是 WebP 格式") }
            body = data
        case .png:
            body = try Self.png(data)
        case .mp4:
            guard Self.isMP4(data) else { throw Failure(description: "此动图不是 MP4 格式") }
            body = data
        }
        do {
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        } catch {
            throw Self.failure(error)
        }
        return try place(name, ending: format.rawValue) { try body.write(to: $0, options: [.withoutOverwriting]) }
    }

    /// 电脑上拖进来的图片存「原文件」：照原样拷一份，扩展名跟着原件
    func keep(_ original: URL, name: String) throws(Failure) -> URL {
        guard FileManager.default.fileExists(atPath: original.path) else { throw Failure(description: "本机文件已丢失") }
        do {
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        } catch {
            throw Self.failure(error)
        }
        // 先拷成临时名字再改名（和 ExportWriter.copy 一样）：中途硬盘满了、拔了，不在正式名字上留半个文件
        let draft = folder.appending(path: ".himind-导出-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: draft) }
        do {
            try FileManager.default.copyItem(at: original, to: draft)
        } catch {
            throw Self.failure(error)
        }
        return try place(name, ending: original.pathExtension) { try FileManager.default.moveItem(at: draft, to: $0) }
    }

    /// 一个个试：已经有了就换下一个名字（不盖掉的那一下写成了才算数，不会两次存成同一个）
    private func place(_ name: String, ending: String, write: (URL) throws -> Void) throws(Failure) -> URL {
        let base = Self.clean(name)
        for n in 1...1000 {
            let numbered = n == 1 ? base : "\(base) \(n)"
            let file = folder.appending(path: ending.isEmpty ? numbered : "\(numbered).\(ending)")
            do {
                try write(file)
                return file
            } catch CocoaError.fileWriteFileExists {
                continue
            } catch {
                throw Self.failure(error)
            }
        }
        throw Failure(description: "「\(base)」同名文件过多，无法保存")
    }

    /// 文件名里不能有的字换掉：/ 和 : 换成 -，控制字符去掉，开头的点去掉（不变成隐藏文件），太长截掉；什么都不剩叫「图片」
    static func clean(_ name: String) -> String {
        let replaced = name.map { $0 == "/" || $0 == ":" ? "-" : $0 }.filter { !$0.unicodeScalars.contains { CharacterSet.controlCharacters.contains($0) } }
        let trimmed = String(String(replaced).trimmingCharacters(in: .whitespaces).drop { $0 == "." }).trimmingCharacters(in: .whitespaces)
        return trimmed.isEmpty ? "图片" : String(trimmed.prefix(longestName)).trimmingCharacters(in: .whitespaces)
    }

    /// 开头是 RIFF……WEBP
    static func isWebP(_ data: Data) -> Bool {
        data.count >= 12 && data.prefix(4) == Data("RIFF".utf8) && data.dropFirst(8).prefix(4) == Data("WEBP".utf8)
    }

    /// 第 5～8 个字节是 ftyp（MP4 开头那一块）
    static func isMP4(_ data: Data) -> Bool {
        data.count >= 12 && data.dropFirst(4).prefix(4) == Data("ftyp".utf8)
    }

    /// 系统读得懂的图（WebP、JPEG……）写成 PNG，原尺寸
    static func png(_ data: Data) throws(Failure) -> Data {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil), let image = upright(source) else {
            throw Failure(description: "无法读取此图片")
        }
        let out = NSMutableData()
        guard let destination = CGImageDestinationCreateWithData(out, UTType.png.identifier as CFString, 1, nil) else {
            throw Failure(description: "无法转换为 PNG")
        }
        CGImageDestinationAddImage(destination, image, nil)
        guard CGImageDestinationFinalize(destination) else { throw Failure(description: "无法转换为 PNG") }
        return out as Data
    }

    /// 照片里记着「要转着看」的（拖进来的手机照片），按转好的样子取：PNG 不认那个记号
    private static func upright(_ source: CGImageSource) -> CGImage? {
        let properties = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any]
        guard (properties?[kCGImagePropertyOrientation] as? Int ?? 1) != 1 else { return CGImageSourceCreateImageAtIndex(source, 0, nil) }
        let options: [CFString: Any] = [kCGImageSourceCreateThumbnailFromImageAlways: true, kCGImageSourceCreateThumbnailWithTransform: true]
        return CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary)
    }

    /// 没有权限（系统设置里没让 himind 用「下载」文件夹）时说清楚去哪里开
    private static func failure(_ error: any Error) -> Failure {
        let code = (error as NSError).code
        if code == CocoaError.fileWriteNoPermission.rawValue || code == CocoaError.fileReadNoPermission.rawValue {
            return Failure(description: "himind 没有「下载」文件夹的访问权限，请在系统设置 › 隐私与安全性 › 文件和文件夹中允许")
        }
        if code == CocoaError.fileWriteOutOfSpace.rawValue { return Failure(description: "磁盘空间不足") }
        return Failure(description: "无法写入：\(error.localizedDescription)")
    }
}
