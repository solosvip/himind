import Foundation
import Shared

/// 换封面（GitHub这条线第 09 张）：先把要换上的那张取来、转好，再叫资料库一下子换上（Library+Covers）。取不到、读不懂的什么都不动。
/// 接连点了几张的只换最后点的那张：前面的转得慢，也不会后来居上。
actor CoverDesk {
    private let library: Library
    private let fetcher: MediaFetcher
    /// 每个项目最后点的是第几回
    private var turns: [Int64: Int] = [:]
    /// 自己选的图最大多少字节
    static let largest = 50 << 20

    init(library: Library, fetcher: MediaFetcher) {
        self.library = library
        self.fetcher = fetcher
    }

    func use(_ name: String, item: Int64) async throws -> ProjectCoverAPI.Choices {
        let turn = (turns[item] ?? 0) + 1
        turns[item] = turn
        defer { if turns[item] == turn { turns[item] = nil } }
        let quality = try await library.imageQuality()
        let picture = try await picture(try await library.coverPicture(name, item: item), item: item, quality: quality)
        if turns[item] == turn { try await library.wearCover(name, item: item, picture: picture, quality: quality) }
        return try await library.covers(of: item)
    }

    /// 自己选的一张：缩到够用的大小，留一份，换上
    func add(_ path: String, item: Int64) async throws -> ProjectCoverAPI.Choices {
        let file = URL(filePath: path)
        guard let size = try? file.resourceValues(forKeys: [.fileSizeKey]).fileSize, let data = size <= Self.largest ? try? Data(contentsOf: file) : nil else {
            throw Rejection.badRequest("无法读取所选文件，或文件超过 \(Self.largest >> 20) MB")
        }
        let kept: Data
        do { kept = try await fetcher.fitted(data, width: ProjectCover.widest) } catch {
            throw Rejection.badRequest("所选文件不是可用的图片，或图片尺寸过大")
        }
        return try await use(try await library.addCover(kept, item: item), item: item)
    }

    private func picture(_ source: Library.CoverPicture, item: Int64, quality: Int) async throws -> ImageCoder.Encoded? {
        do {
            switch source {
            case .chart: return nil
            case .stored(let file): return try await fetcher.encoded(try Data(contentsOf: file), quality: quality)
            case .remote(let address): return try await fetcher.encoded(try await fetcher.picture(address, item: item), quality: quality)
            }
        } catch let failure as MediaFetcher.Failure {
            throw Rejection(status: 502, message: "默认封面无法下载：\(failure.description)")
        } catch is ImageCoder.Failure {
            throw Rejection(status: 502, message: "这张封面的图片已损坏，无法使用")
        }
    }
}
