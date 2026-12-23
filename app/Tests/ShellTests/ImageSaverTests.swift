import Foundation
import ImageIO
import Testing
@testable import Shell

// 看大图里的「存图片」（第 1 段第 20 张工单）：WebP 原样拷、PNG 写得出来打得开、尺寸不变，重名不盖掉，名字里不能有的字换掉。
// 尺寸和真的原图一样（大图）由全链路检查在真窗口里对着资料库里的那张看。
@Suite struct ImageSaverTests {
    /// 1×1 的 WebP（无损的、有损的各一张）
    static let lossless = Data(base64Encoded: "UklGRhoAAABXRUJQVlA4TA0AAAAvAAAAEAcQERGIiP4HAA==")!
    static let lossy = Data(base64Encoded: "UklGRiIAAABXRUJQVlA4IBYAAAAwAQCdASoBAAEADsD+JaQAA3AAAAAA")!

    private func folder() -> URL {
        FileManager.default.temporaryDirectory.appending(path: "himind-saver-test-\(UUID().uuidString)", directoryHint: .isDirectory)
    }

    private func size(_ file: URL) -> (Int, Int)? {
        guard let source = CGImageSourceCreateWithURL(file as CFURL, nil), let image = CGImageSourceCreateImageAtIndex(source, 0, nil) else { return nil }
        return (image.width, image.height)
    }

    @Test("存 WebP：一个字节不改地拷过去（不重新压）；文件夹没有就建") func webpIsCopied() throws {
        let saver = ImageSaver(folder: folder())
        defer { try? FileManager.default.removeItem(at: saver.folder) }
        let file = try saver.save(Self.lossy, as: .webp, name: "@amu 2026-10-18 1")
        #expect(file.lastPathComponent == "@amu 2026-10-18 1.webp")
        #expect(try Data(contentsOf: file) == Self.lossy)
    }

    @Test("存动图：MP4 一个字节不改地拷过去；不是 MP4 的不存（待定第 42 张）") func clipIsCopied() throws {
        let saver = ImageSaver(folder: folder())
        defer { try? FileManager.default.removeItem(at: saver.folder) }
        let mp4 = Data([0, 0, 0, 0x18]) + Data("ftypisom".utf8) + Data(repeating: 0, count: 12)
        let file = try saver.save(mp4, as: .mp4, name: "@amu 2026-10-18")
        #expect(file.lastPathComponent == "@amu 2026-10-18.mp4")
        #expect(try Data(contentsOf: file) == mp4)
        // 防：资料库里那个文件坏了、其实是张图，存出来一个打不开的 .mp4
        #expect(throws: ImageSaver.Failure(description: "此动图不是 MP4 格式")) { try saver.save(Self.lossy, as: .mp4, name: "坏的") }
    }

    @Test("存 PNG：真的是 PNG，打得开，尺寸和原图一样") func pngIsReal() throws {
        let saver = ImageSaver(folder: folder())
        defer { try? FileManager.default.removeItem(at: saver.folder) }
        for (n, webp) in [Self.lossless, Self.lossy].enumerated() {
            let file = try saver.save(webp, as: .png, name: "图 \(n)")
            let data = try Data(contentsOf: file)
            // 防：只是把 WebP 改了个扩展名，别的软件打不开
            #expect(data.prefix(8) == Data([0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A]), "\(file.lastPathComponent)")
            #expect(size(file).map { [$0.0, $0.1] } == [1, 1])
        }
    }

    @Test("重名：加「 2」「 3」，原来的不动") func keepsExisting() throws {
        let saver = ImageSaver(folder: folder())
        defer { try? FileManager.default.removeItem(at: saver.folder) }
        let names = try (1...3).map { _ in try saver.save(Self.lossy, as: .webp, name: "同一张").lastPathComponent }
        #expect(names == ["同一张.webp", "同一张 2.webp", "同一张 3.webp"])
        // 同名的 PNG 和 WebP 不算重名
        #expect(try saver.save(Self.lossy, as: .png, name: "同一张").lastPathComponent == "同一张.png")
    }

    @Test("名字里不能有的字换掉：斜杠、冒号、控制字符，开头的点；什么都不剩叫「图片」；太长截掉") func cleansNames() {
        // 防：名字里的「/」把文件存进下一层文件夹、开头的「.」存成看不见的文件
        #expect(ImageSaver.clean("a/b:c") == "a-b-c")
        #expect(ImageSaver.clean("..隐藏") == "隐藏")
        #expect(ImageSaver.clean("一\n二\t三") == "一二三")
        #expect(ImageSaver.clean("  ") == "图片")
        #expect(ImageSaver.clean(String(repeating: "字", count: 200)).count == ImageSaver.longestName)
    }

    @Test("不是图：存 WebP 说不是 WebP，存 PNG 说读不出来，什么都不留") func rejectsGarbage() throws {
        let saver = ImageSaver(folder: folder())
        defer { try? FileManager.default.removeItem(at: saver.folder) }
        #expect(throws: ImageSaver.Failure(description: "此图片不是 WebP 格式")) { try saver.save(Data("<html>".utf8), as: .webp, name: "x") }
        #expect(throws: ImageSaver.Failure(description: "无法读取此图片")) { try saver.save(Data("<html>".utf8), as: .png, name: "x") }
        #expect((try? FileManager.default.contentsOfDirectory(atPath: saver.folder.path))?.isEmpty ?? true)
    }
}
