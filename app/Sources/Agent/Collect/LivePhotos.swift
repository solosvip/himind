import Foundation

// 实况图（小红书这条线第 07 张）：小红书、抖音图文里会动的那几张图，动的那一段（一小段 MP4）也存。
// 存在 视频/ 里，接在全部图后面按先后编号（5 张图里第 2、4 张是实况图：视频/6.mp4、视频/7.mp4），图片的编号不动
// （以前存的重新抓取、开后台补记时图片不改名）；照设置「下载媒体」视频那一格下，不转文字、画面搜索不另算（Contents.File.live）。
// md 里紧跟在那张图下面写一行「![实况](视频/6.mp4)」；详情里那张图带上它（DetailLookup.noteImage 的 live）。
enum LivePhotos {
    /// 一张张图（已经编好号的）和各自会动的那一段（不是实况图是 nil，和图一样多）：要存的文件（图在前、实况那几段在后）、md 里的几行
    static func lay(_ images: [Contents.File], lives: [String?]) -> (files: [Contents.File], lines: [String]) {
        let clips = files(lives)
        var lines: [String] = []
        for (index, image) in images.enumerated() {
            lines.append("![](图片/\(image.name))")
            if let clip = clips[index] { lines.append("![实况](视频/\(clip.name))") }
        }
        return (images + clips.keys.sorted().compactMap { clips[$0] }, lines)
    }

    /// 第几张图（从 0 数）→ 它会动的那一段存成的文件：接在全部图后面按先后编号
    static func files(_ lives: [String?]) -> [Int: Contents.File] {
        var files: [Int: Contents.File] = [:]
        for (index, live) in lives.enumerated() {
            guard let live else { continue }
            files[index] = Contents.File(name: "\(lives.count + files.count + 1).mp4", url: live, kind: .video, live: true)
        }
        return files
    }
}
