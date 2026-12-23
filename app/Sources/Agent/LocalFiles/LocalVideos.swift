import Foundation

// 拖进来的视频在资料库里比别的文件多出来的两样（电脑上的文件第 01 张）：列表卡片照画面宽高记一张「视频」配图（封面和图片的小图一样，
// 看到时现做），画面排进「按画面搜」。苹果系统放不了的（avi、mkv 这些）两样都没有，卡片是空底。
enum LocalVideos {
    static func add(to contents: inout Contents, _ record: LocalFileRecord) {
        guard record.source == Source.video.id, record.reading.plays != false else { return }
        contents.passages.append(.init(text: "", media: .init(kind: .video, path: record.file)))
        guard let width = record.reading.width, let height = record.reading.height else { return }
        contents.preview?.media = [.init(name: record.file, kind: .video, width: width, height: height)]
    }
}
