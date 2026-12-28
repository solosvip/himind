import Foundation
import Shared

extension Library {
    /// 在资料库的串行写入之间核对版本并打开文件；随后可并发读取，每张只读一遍。
    /// 写入用 atomic 替换路径，已打开的文件仍指向旧内容，不会把新图装进旧版本地址。
    func openListImage(_ address: ListImage) throws -> FileHandle? {
        if case .cover(let item, let name) = address.target { return try openCover(item: item, name: name) }
        guard let version = try database.previews.version(of: address.target), address.version == nil || address.version == version else { return nil }
        let base = root.resolvingSymlinksInPath().standardizedFileURL
        let folder: URL
        let name: String
        switch address.target {
        case .thumb(let item, let file):
            folder = base.appending(path: Area.cache.rawValue).appending(path: Self.thumbnailsFolder)
            name = "\(item)/\(file)"
        case .avatar(let source, let author):
            guard let source = self.source(source) else { return nil }
            folder = base.appending(path: Area.items.rawValue).appending(path: source.folder).appending(path: Self.avatarsFolder)
            name = author + ".webp"
        case .original(let item, let file):
            guard let itemFolder = try database.folder(of: item), let kind = try database.previews.originalKind(item: item, name: file) else { return nil }
            folder = base.appending(path: itemFolder).appending(path: kind.folder)
            name = file
        case .wechatVideo, .local, .cover, .prompt, .frame:
            return nil
        }
        let file = folder.appending(path: name).resolvingSymlinksInPath().standardizedFileURL
        guard file.path.hasPrefix(folder.path + "/"),
              (try? file.resourceValues(forKeys: [.isRegularFileKey]).isRegularFile) == true else { return nil }
        return try? FileHandle(forReadingFrom: file)
    }
}
