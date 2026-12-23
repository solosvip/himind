import Foundation
import Shared

// 拖进来的图片在资料库里比别的文件多出来的几样（电脑上的文件第 02 张）：列表卡片照宽高留位置、按画面里有什么能搜到、点开是图文那一页。
enum LocalImages {
    /// 列表那一张的宽高、按画面搜的那一段；不是图片的什么都不加
    static func add(to contents: inout Contents, _ record: LocalFileRecord) {
        guard record.source == Source.image.id, let width = record.reading.width, let height = record.reading.height else { return }
        contents.preview?.media = [.init(name: record.file, kind: .image, width: width, height: height)]
        contents.passages.append(.init(text: "", media: .init(kind: .image, path: record.file)))
    }
}

extension LocalFileAdapter {
    /// 图片的详情：原文件一张，没有正文和作者。
    /// 不给文件名：单张的下载、删除照后台的下载记录做，本机原件没有那种记录，给了就会出现「删除已下载的」
    func note(_ raw: JSONValue, id: Int64, lookup: DetailLookup) -> NoteAPI.Reply? {
        guard let record = try? LocalFileRecord(raw), record.source == Source.image.id,
              let width = record.reading.width, let height = record.reading.height else { return nil }
        let image = NoteAPI.Image(src: ListImage.local(item: id).string, width: width, height: height, state: .done)
        return NoteAPI.Reply(id: id, text: "", images: [image])
    }
}
