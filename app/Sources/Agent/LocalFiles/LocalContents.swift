import Foundation

// 电脑上的文件交给资料库的那一份（Contents）：内容.md 给 AI 读。开头两条横线夹住来源、文件名、大小、时长、画面、保存时间；
// 下面是标题、指向原文件的链接（和 内容.md 放在同一个文件夹里）、放不了或搜不到字的说明、读出来的正文（PDF 一页一节）。
// 这份由后台生成，手改会被覆盖。
enum LocalContents {
    static func render(_ record: LocalFileRecord, saved: Date, timeZone: TimeZone, transcripts: Transcripts = .none) -> Contents {
        let reading = record.reading
        var lines = ["---", "来源: 电脑上的文件", "文件: \(FrontMatter.quoted(record.file))", "大小: \(LocalFileRecord.sizeText(record.bytes))"]
        let seconds = reading.seconds.map { Int($0.rounded()) }
        if let seconds { lines.append("时长: \(ItemPreviews.durationText(seconds))") }
        if let width = reading.width, let height = reading.height { lines.append("画面: \(width) × \(height)") }
        if let pages = reading.pages { lines.append("页数: \(pages)") }
        lines += ["保存: \(LocalTime.minute(saved, timeZone))", "---", "", "# " + HTMLToMarkdown.escaped(record.title), "",
                  "[\(HTMLToMarkdown.escaped(record.file))](<\(record.file)>)"]
        if let trouble = reading.trouble { lines += ["", HTMLToMarkdown.plainLine(trouble)] }
        for section in reading.sections {
            if let page = section.page { lines += ["", "## 第 \(page) 页"] }
            lines += ["", section.text]
        }
        // 视频转出来的话（Transcripts 按视频的地址记）；放不了画面的视频不算画面
        let videos = record.source == Source.video.id ? [record.address] : []
        let said = transcripts.markdown(videos: videos)
        if !said.isEmpty { lines += [""] + said }
        var contents = Contents(text: lines.joined(separator: "\n") + "\n", files: [])
        // PDF 不给：详情里有这一句就当「一句话概括」摆出来，取的第一行字担不起
        let summary = record.source == Source.file.id && (record.file as NSString).pathExtension.lowercased() != "pdf"
            ? LocalSummary.firstParagraph(reading.sections.map(\.text).joined(separator: "\n\n")) : nil
        contents.preview = ListPreview(authorName: "", summary: summary, duration: seconds)
        let body = reading.sections.map { (number: $0.page, text: withoutInlineImages($0.text)) }
        contents.search = ([record.file] + body.map(\.text) + transcripts.searchText(videos: videos)).joined(separator: "\n")
        contents.passages = Passages.make(body: [record.title] + transcripts.passages(videos: videos), comments: [])
            + Passages.make(pages: body)
        LocalImages.add(to: &contents, record)
        LocalVideos.add(to: &contents, record)
        return contents
    }

    /// MD 里内嵌的图片是几十万个字母：不当字搜、不拿去算向量（内容.md 照原样）
    private static func withoutInlineImages(_ text: String) -> String {
        guard text.contains("data:") else { return text }
        return text.replacingOccurrences(of: #"data:[\w./+-]+;base64,[A-Za-z0-9+/=]+"#, with: "", options: .regularExpression)
    }
}
