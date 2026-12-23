import CoreGraphics
import CryptoKit
import Foundation
import ImageIO
import Testing
import UniformTypeIdentifiers
@testable import Agent

// 图片的读法和图墙的小图（电脑上的文件第 02 张）。图全用代码现造，不用任何人的照片
@Suite struct ImageReaderTests {
    /// 造一张图：左上角一块红，其余蓝（看得出转没转正）；orientation 是照片里记的方向（1～8）
    static func make(_ width: Int, _ height: Int, _ type: UTType, orientation: Int? = nil, in folder: URL) throws -> URL {
        let context = try #require(CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
                                             space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
        context.setFillColor(red: 0, green: 0, blue: 1, alpha: 1)
        context.fill(CGRect(x: 0, y: 0, width: width, height: height))
        context.setFillColor(red: 1, green: 0, blue: 0, alpha: 1)
        context.fill(CGRect(x: 0, y: height / 2, width: width / 2, height: height / 2))  // CoreGraphics 原点在左下，这块在左上
        let image = try #require(context.makeImage())
        let file = folder.appending(path: "一张.\(type.preferredFilenameExtension ?? "png")")
        if type == .webP {
            try ImageCoder.encode(image, quality: 90).write(to: file)
            return file
        }
        let destination = try #require(CGImageDestinationCreateWithURL(file as CFURL, type.identifier as CFString, 1, nil))
        let properties = orientation.map { [kCGImagePropertyOrientation: $0] as CFDictionary }
        CGImageDestinationAddImage(destination, image, properties)
        #expect(CGImageDestinationFinalize(destination))
        return file
    }

    static func folder() throws -> URL {
        let folder = TestTemp.root.appending(path: "himind-image-reader-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        return folder
    }

    /// 读出来的像素里某一点的颜色
    static func pixel(_ data: Data, x: Int, y: Int) throws -> (red: Int, blue: Int) {
        let source = try #require(CGImageSourceCreateWithData(data as CFData, nil))
        let image = try #require(CGImageSourceCreateImageAtIndex(source, 0, nil))
        var pixels = [UInt8](repeating: 0, count: image.width * image.height * 4)
        pixels.withUnsafeMutableBytes { buffer in
            let context = CGContext(data: buffer.baseAddress, width: image.width, height: image.height, bitsPerComponent: 8,
                                    bytesPerRow: image.width * 4, space: CGColorSpace(name: CGColorSpace.sRGB)!,
                                    bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
            context?.draw(image, in: CGRect(x: 0, y: 0, width: image.width, height: image.height))
        }
        let at = (y * image.width + x) * 4
        return (Int(pixels[at]), Int(pixels[at + 2]))
    }

    static func digest(_ file: URL) throws -> String {
        SHA256.hash(data: try Data(contentsOf: file)).description
    }

    static func size(_ data: Data) throws -> (Int, Int) {
        let source = try #require(CGImageSourceCreateWithData(data as CFData, nil))
        let properties = try #require(CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any])
        return (try #require(properties[kCGImagePropertyPixelWidth] as? Int), try #require(properties[kCGImagePropertyPixelHeight] as? Int))
    }

    @Test("JPG、PNG、WebP 读得出宽高，原图一个字节不改", arguments: [UTType.jpeg, .png, .webP])
    func sizes(type: UTType) async throws { try await reads(type) }

    #if os(macOS)
    // 只在 Mac 上：Linux 上造不出这三种图
    @Test("GIF、HEIC、AVIF 读得出宽高，原图一个字节不改", arguments: [UTType.gif, .heic, UTType("public.avif")!])
    func appleSizes(type: UTType) async throws { try await reads(type) }
    #endif

    private func reads(_ type: UTType) async throws {
        let folder = try Self.folder()
        defer { try? FileManager.default.removeItem(at: folder) }
        let file = try Self.make(320, 200, type, in: folder)
        let before = try Self.digest(file)
        let reading = try await ImageReader().read(file)
        #expect(reading.width == 320 && reading.height == 200)
        #expect(reading.trouble == nil && reading.sections.isEmpty)
        #expect(ImageReader().extensions.contains(file.pathExtension == "jpeg" ? "jpg" : file.pathExtension))
        #expect(try Self.digest(file) == before)
    }

    #if os(macOS)
    // 只在 Mac 上：照片里记的方向要靠系统的图片框架写进去、转回来
    @Test("照片里记着竖着拍的：宽高按转正以后报，小图也是正的", arguments: [UTType.jpeg, .heic])
    func turned(type: UTType) async throws {
        let folder = try Self.folder()
        defer { try? FileManager.default.removeItem(at: folder) }
        let file = try Self.make(400, 300, type, orientation: 6, in: folder)  // 6：要顺时针转 90 度
        let reading = try await ImageReader().read(file)
        #expect(reading.width == 300 && reading.height == 400)
        let thumb = try ImageCoder.wallThumbnail(of: file)
        #expect(try Self.size(thumb) == (300, 400))
        // 原来左上的红块转到右上
        #expect(try Self.pixel(thumb, x: 260, y: 40).red > 200)
        #expect(try Self.pixel(thumb, x: 40, y: 40).blue > 200)
    }
    #endif

    @Test("小图整张缩小、不裁：很大的照片也出得来，长截图只限高")
    func wall() throws {
        let folder = try Self.folder()
        defer { try? FileManager.default.removeItem(at: folder) }
        // 3500 万点，超过下载来的图那套转换的上限（用户手机的 48MP 照片也是这样的）
        #expect(try Self.size(ImageCoder.wallThumbnail(of: Self.make(7000, 5000, .jpeg, in: folder))) == (640, 457))
        #expect(try Self.size(ImageCoder.wallThumbnail(of: Self.make(300, 100, .png, in: folder))) == (300, 100), "小图不放大")
        // 900×20000 的长截图：高收到 8192，比例不变（列表那套缩略图会上下裁掉，图墙不裁）
        #expect(try Self.size(ImageCoder.wallThumbnail(of: Self.make(900, 20000, .png, in: folder))) == (369, 8192))
    }

    #if os(macOS)
    // 只在 Mac 上：Linux 上没有 HEIC、AVIF 的编码
    @Test("按画面搜：HEIC、AVIF 换成转正的 JPEG 交给模型，算完删掉；JPG 照原样交", arguments: [UTType.heic, UTType("public.avif")!])
    func model(type: UTType) async throws {
        let folder = try Self.folder()
        defer { try? FileManager.default.removeItem(at: folder) }
        let odd = try Self.make(400, 300, type, orientation: type == .heic ? 6 : nil, in: folder)
        let plain = try Self.make(64, 48, .jpeg, in: folder)
        let passages = [odd, plain].map { file in
            Contents.Passage(text: file.lastPathComponent, media: .init(kind: .image, path: file.lastPathComponent))
        }
        let work = Library.SemanticWork(job: .init(item: 1, turn: 1), passages: passages, known: [:], folder: folder)
        let seen = Seen()
        let result = try await MediaVectors.expand(work, known: [:]) { files in
            try await seen.look(files)
            return files.map { _ in [1, 0] }
        }
        let looked = await seen.files
        #expect(looked.map(\.ending) == ["jpg", "jpeg"])
        #expect(looked[0].size == (type == .heic ? [300, 400] : [400, 300]))
        #expect(looked[1].url == plain)
        #expect(!FileManager.default.fileExists(atPath: looked[0].url.path), "临时那份算完就删")
        #expect(result.count == 2)
    }

    /// 模型那一头看到的几张：当场读尺寸（临时那份算完就删了）
    actor Seen {
        struct File {
            let url: URL
            let ending: String
            let size: [Int]
        }
        var files: [File] = []
        func look(_ urls: [URL]) throws {
            for url in urls {
                let size = try ImageReaderTests.size(Data(contentsOf: url))
                files.append(File(url: url, ending: url.pathExtension, size: [size.0, size.1]))
            }
        }
    }
    #endif

    @Test("打不开的文件说打不开")
    func broken() async throws {
        let folder = try Self.folder()
        defer { try? FileManager.default.removeItem(at: folder) }
        let file = folder.appending(path: "坏的.jpg")
        try Data("这不是一张图".utf8).write(to: file)
        await #expect(throws: (any Error).self) { try await ImageReader().read(file) }
        #expect(throws: (any Error).self) { try ImageCoder.wallThumbnail(of: file) }
    }
}
