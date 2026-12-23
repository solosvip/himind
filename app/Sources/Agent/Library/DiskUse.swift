import Foundation

// 数文件占了多少硬盘（设置「已用空间」、补下载和删掉已下载的）：和访达「显示简介」里的「磁盘上」、du 一样按占了几块算，不按文件里有几个字节。
// 本地模型的几个环境是从下库的缓存里克隆出来的（uv 的 UV_LINK_MODE=clone，docs/adr/0012）：同一份东西在硬盘上只有一份，
// 按文件加会算两三遍（待定第 60 张：真资料库多算了 1.4 GB）。数它们时带着 seen：第一块在硬盘上哪个位置见过的，就是同一份，不再加。
// 只看可能是克隆的（mayShareFileContent），别的不开文件；量过 6.5 万个文件约 2.6 秒。
enum DiskUse {
    /// 见过的：文件第一块在硬盘上哪个位置
    typealias Seen = Set<Int64>

    /// 一个文件，或一个文件夹里所有的文件（隐藏的也算；替身不跟过去）占了多少硬盘
    static func bytes(_ url: URL) -> Int64 {
        walk(url) { size, _, _ in size }
    }

    /// 收藏文件夹一起数：一共占多少，和里面的媒体各占多少（设置「统计」的「媒体」，统计页第 02 张；照 mediaKind 认，认不出的只算进一共）
    static func items(_ url: URL) -> (total: Int64, media: [String: Int64]) {
        var media: [String: Int64] = [:]
        let total = walk(url) { size, file, _ in
            if let kind = mediaKind(file) { media[kind, default: 0] += size }
            return size
        }
        return (total, media)
    }

    /// 一个文件是哪种媒体（SettingsAPI.Storage.media 的名字）：照放在哪个文件夹认，收藏文件夹的 图片/ 里 .mp4 是动图、别的是图片，
    /// 视频/ 里是视频，来源的 .头像/ 里是头像；别处的（内容.md、原始数据、视频文字……）不是媒体
    static func mediaKind(_ file: URL) -> String? {
        switch file.deletingLastPathComponent().lastPathComponent {
        case Contents.File.Kind.image.folder: file.pathExtension.lowercased() == "mp4" ? "clip" : "image"
        case Contents.File.Kind.video.folder: "video"
        case Library.avatarsFolder: "avatar"
        default: nil
        }
    }

    /// 一样地数，克隆出来的同一份只算一次（seen 跨几个文件夹一起用）
    static func bytes(_ url: URL, seen: inout Seen) -> Int64 {
        var found = seen
        let total = walk(url) { size, file, clone in
            guard clone, let block = firstBlock(file) else { return size }
            return found.insert(block).inserted ? size : 0
        }
        seen = found
        return total
    }

    private static let keys: [URLResourceKey] = [.isRegularFileKey, .isDirectoryKey, .isSymbolicLinkKey, .totalFileAllocatedSizeKey, .fileAllocatedSizeKey,
                                                 .mayShareFileContentKey]

    /// 每个文件叫一回 add（占多少、哪个文件、可不可能是克隆的），加起来
    private static func walk(_ url: URL, _ add: (Int64, URL, Bool) -> Int64) -> Int64 {
        func one(_ file: URL) -> Int64 {
            guard let values = try? file.resourceValues(forKeys: Set(keys)), values.isRegularFile == true else { return 0 }
            #if os(Linux)
            let size = occupied(file)
            #else
            let size = Int64(values.totalFileAllocatedSize ?? values.fileAllocatedSize ?? 0)
            #endif
            return size == 0 ? 0 : add(size, file, values.mayShareFileContent == true)
        }
        guard (try? url.resourceValues(forKeys: [.isDirectoryKey, .isSymbolicLinkKey]))?.isDirectory == true else { return one(url) }
        var total: Int64 = 0
        let walker = FileManager.default.enumerator(at: url, includingPropertiesForKeys: keys)
        while let file = walker?.nextObject() as? URL { total += one(file) }
        return total
    }

    /// 文件第一块在硬盘上哪个位置；问不出来是 nil（当成没和别的共用）
    private static func firstBlock(_ file: URL) -> Int64? {
        let descriptor = open(file.path, O_RDONLY)
        guard descriptor >= 0 else { return nil }
        defer { close(descriptor) }
        var place = log2phys()
        place.l2p_contigbytes = 1
        place.l2p_devoffset = 0
        guard fcntl(descriptor, F_LOG2PHYS_EXT, &place) != -1, place.l2p_devoffset > 0 else { return nil }
        return Int64(place.l2p_devoffset)
    }
}
