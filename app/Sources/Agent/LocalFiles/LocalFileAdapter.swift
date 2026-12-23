import Foundation
import Shared

/// 电脑上的文件的适配器（三个来源「视频」「图片」「文件」共用）。插件收不了它们：只从外框拷进来（Library+LocalFiles）
struct LocalFileAdapter: SourceAdapter {
    func capture(_ request: CollectRequest) throws(Rejection) -> Capture {
        throw .badRequest("电脑上的文件只能拖进 himind 窗口，或者用「文件 › 添加文件」")
    }

    func contents(_ raw: JSONValue, saved: Date, timeZone: TimeZone, annotations: Annotations) throws -> Contents {
        LocalContents.render(try LocalFileRecord(raw), saved: saved, timeZone: timeZone, transcripts: annotations.transcripts)
    }

    /// 没有作者
    func authorURL(id: String, handle: String) -> String { "" }

    /// 视频的详情：放得了的给本机原文件的地址，放不了的给空字
    func media(_ raw: JSONValue, id: Int64, lookup: DetailLookup) -> MediaDetail.Video? {
        guard let record = try? LocalFileRecord(raw), record.source == Source.video.id else { return nil }
        let reading = record.reading
        let ratio = reading.width.flatMap { width in reading.height.map { MediaDetail.Size(width: width, height: $0) } }
        let play = reading.plays == false ? nil : ListImage.local(item: id)
        return MediaDetail.Video(id: id, summary: "", play: play?.string ?? "", ratio: ratio, file: record.file, state: .done,
                                 transcript: lookup.transcript(of: record.address))
    }

    /// 视频能转文字：声音直接从收进来的那一份里取。没有作者和正文，整理时只告诉模型文件名
    func speechVideos(in raw: JSONValue) -> [SpeechVideo] {
        guard let record = try? LocalFileRecord(raw), record.source == Source.video.id else { return [] }
        return [SpeechVideo(url: record.address, name: record.file, post: .init(author: "", text: "", title: record.title, place: .local))]
    }

    /// 「文件」的详情：PDF 给原文件的地址（窗口用系统的 PDF 预览显示），别的把读出来的正文给阅读页排
    func document(_ raw: JSONValue, id: Int64) -> MediaDetail.Document? {
        guard let record = try? LocalFileRecord(raw) else { return nil }
        let reading = record.reading
        if (record.file as NSString).pathExtension.lowercased() == "pdf" {
            return MediaDetail.Document(id: id, pdf: ListImage.local(item: id).string, pages: reading.pages ?? 0, trouble: reading.trouble)
        }
        return MediaDetail.Document(id: id, markdown: reading.sections.map(\.text).joined(separator: "\n\n"), trouble: reading.trouble)
    }
}
