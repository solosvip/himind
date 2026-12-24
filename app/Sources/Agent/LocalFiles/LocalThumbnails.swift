import Foundation
import Shared

// 电脑上的文件在列表里的小图（电脑上的文件第 02 张）。不记进 files 表（免得「删除已下载的」、备份整理把原件当下载的东西处理）：
// 取图时缓存里没有才现做，存 缓存/缩略图/<编号>/1.webp；缓存清了下回看到再做，彻底删除时跟着那个文件夹一起删。
// 哪一种怎么出图照登记表分：图片整张缩小、视频取一帧；别的种类还没有取图的办法，列表里就没有图。
// 图片另有大一档（2.webp，图片页第 01 张）：图片墙上格子大了，窗口把地址里的 1 换成 2 来要，一样是要到了才做。
enum LocalThumbnails {
    static let name = "1.webp"
    static let large = "2.webp"
    /// 图墙滑下去会一下要几十张、原图又大：同时只解这么几张
    private static let gate = Gate(4)

    /// 版本号带原件大小：删掉的编号又给了新收的一条时，窗口里缓存的旧图不会顶上来
    static func address(item: Int64, bytes: Int64) -> String? { ListImage(path: "/thumb/\(item)/\(name)", version: version(bytes: bytes))?.string }

    static func version(bytes: Int64) -> String { "local-\(bytes)" }

    /// 缓存里没有就现做一张。这一条不是电脑上的文件、这一种出不了图（视频没有大一档）、原件没了或打不开，回 false
    static func make(item: Int64, name: String, library: Library) async -> Bool {
        guard let original = try? await library.localOriginal(item),
              let kind = LocalKind.of(original.lastPathComponent, in: LocalKind.all)?.source.id,
              kind == Source.image.id && [Self.name, large].contains(name) || kind == Source.video.id && name == Self.name else { return false }
        return await gate.run {
            do {
                let small = kind == Source.image.id
                    ? try ImageCoder.wallThumbnail(of: original, width: name == large ? ImageCoder.wallLargeWidth : ImageCoder.wallWidth)
                    : try await ImageCoder.thumbnail(ofClip: original, cover: true)
                try await library.storeLocalThumbnail(small, item: item, name: name)
                return true
            } catch {
                AgentLog.write("电脑上的文件没做出小图：\(error)")
                return false
            }
        }
    }
}
