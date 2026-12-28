import CoreGraphics
import Foundation
import ImageIO
import Shared
import UniformTypeIdentifiers

/// 提示词的图和视频怎么给窗口（提示词第 02 张）：原件照原样给；墙上用的小图要到了才做，存 缓存/提示词小图/<编号>/，缓存清了下回看到再做。
/// 视频的一格格画面在 PromptFrames，存在一起。
enum PromptPictures {
    static let folder = "提示词小图"
    /// 一格最大约 900×700，两倍屏上够清楚
    private static let mostPixels = 1_300_000.0
    /// 滑下去会一下要几十张、原图又大：同时只解这么几张
    private static let gate = Gate(4)

    /// 一样东西在哪：原件、裁剩的那一块、小图放哪
    struct Place: Sendable {
        let file: URL
        let crop: WhiteMargin.Crop?
        var small: URL
    }

    /// 第几样，从 1 数；没有这一样、版本对不上、文件没了是 nil
    static func open(_ id: Int64, _ n: Int, small: Bool, version: String?, library: Library) async throws -> (file: FileHandle, type: String)? {
        guard let place = try await library.promptPicture(id, n, version: version) else { return nil }
        guard small else {
            let type = UTType(filenameExtension: place.file.pathExtension)?.preferredMIMEType
            return (try FileHandle(forReadingFrom: place.file), type ?? "application/octet-stream")
        }
        if (try? place.small.resourceValues(forKeys: [.isRegularFileKey]).isRegularFile) == true, let made = try? FileHandle(forReadingFrom: place.small) {
            return (made, "image/webp")
        }
        return await gate.run {
            do {
                try FileManager.default.createDirectory(at: place.small.deletingLastPathComponent(), withIntermediateDirectories: true)
                try Self.small(of: place.file, crop: place.crop).write(to: place.small, options: .atomic)
                return (try FileHandle(forReadingFrom: place.small), "image/webp")
            } catch {
                AgentLog.write("提示词第 \(id) 条的小图没做出来：\(error)")
                return nil
            }
        }
    }

    /// 白边裁掉，缩到约 130 万个点；比例不变，不放大
    static func small(of file: URL, crop: WhiteMargin.Crop?) throws(ImageCoder.Failure) -> Data {
        let source = try ImageCoder.source(file), size = try ImageCoder.uprightSize(source)
        let kept = crop ?? .init(x: 0, y: 0, width: size.width, height: size.height)
        let scale = min(1, (mostPixels / Double(kept.width * kept.height)).squareRoot())
        let image = try ImageCoder.shrunk(source, longest: max(1, Int((Double(max(size.width, size.height)) * scale).rounded(.up))))
        guard let crop else { return try ImageCoder.encode(image, quality: ImageCoder.thumbnailQuality) }
        let across = Double(image.width) / Double(size.width), down = Double(image.height) / Double(size.height)
        let part = CGRect(x: (Double(crop.x) * across).rounded(.up), y: (Double(crop.y) * down).rounded(.up),
                          width: max(1, (Double(crop.width) * across).rounded(.down)), height: max(1, (Double(crop.height) * down).rounded(.down)))
        guard let cut = image.cropping(to: part) else { throw ImageCoder.Failure(description: "无法裁掉白边") }
        return try ImageCoder.encode(cut, quality: ImageCoder.thumbnailQuality)
    }
}

extension Library {
    /// 这条提示词的小图放哪；提示词删了一起删
    func promptPictures(_ id: Int64) -> URL {
        folder(.cache).appending(path: PromptPictures.folder).appending(path: String(id), directoryHint: .isDirectory)
    }

    /// 地址里只有号：文件名、裁哪一块照库里的，版本要和现在的一样
    func promptPicture(_ id: Int64, _ n: Int, version: String?) throws -> PromptPictures.Place? {
        guard let row = try database.prompts.row(id) else { return nil }
        let media = try database.prompts.media(of: id)
        guard n >= 1, n <= media.count, let name = media[n - 1].file, version == nil || version == media[n - 1].version else { return nil }
        let base = promptFolder(row.folder).resolvingSymlinksInPath().standardizedFileURL
        let file = base.appending(path: name).resolvingSymlinksInPath().standardizedFileURL
        guard file.path.hasPrefix(base.path + "/"), (try? file.resourceValues(forKeys: [.isRegularFileKey]).isRegularFile) == true else { return nil }
        return .init(file: file, crop: media[n - 1].crop, small: promptPictures(id).appending(path: media[n - 1].version + ".webp"))
    }
}
