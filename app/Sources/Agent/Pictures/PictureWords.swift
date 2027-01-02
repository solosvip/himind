import Foundation

// 图里认出来的字放进这一条（图片文字第 01 张）：内容.md 末尾单独一节「图片文字」，按图 1、图 2 排，不混进作者写的；跟着能搜、能按意思搜、能归类。
// 认好的记在收藏文件夹的 .图里的字.json（图的下载地址 → 字，KnowledgeText.seen），重写 内容.md 时从那里读，重新抓取不丢。
// 从库里读一条收藏的内容都走 Source.contents，不直接叫适配器；只要作者原文的（Library.original）照旧叫适配器。
struct ReadablePicture: Sendable, Equatable {
    /// 在收藏文件夹里的位置：图片/1.webp，自己拖进来的图就是文件名
    let path: String
    let url: String

    var name: String { (path as NSString).lastPathComponent }
}

extension Source {
    private static let wordsTitle = "## 图片文字"

    /// 内容.md 的正文去掉末尾那一节：窗口照它画文章的，图里的字另有一行
    static func withoutPictureWords(_ body: String) -> String {
        body.range(of: "\n\(wordsTitle)\n\n### 图 ", options: .backwards).map { String(body[..<$0.lowerBound]) } ?? body
    }

    func contents(_ raw: JSONValue, saved: Date, timeZone: TimeZone, annotations: Annotations) throws -> Contents {
        adding(annotations.pictures, to: try adapter.contents(raw, saved: saved, timeZone: timeZone, annotations: annotations), raw)
    }

    /// 这一条里能认字的图，照 内容.md 里的先后；数到第几张就是图几。视频封面、评论里的、没摆在正文里的（网页拍的那张截图）不算，
    /// GitHub 说明书里的图多半是徽标和截图，说明书本身就是字，也不算
    func pictures(_ contents: Contents, _ raw: JSONValue) -> [ReadablePicture] {
        if self == .image { return (try? LocalFileRecord(raw)).map { [ReadablePicture(path: $0.file, url: $0.address)] } ?? [] }
        guard self != .github else { return [] }
        var seen: Set<String> = []
        return contents.files.filter { $0.kind == .image && !$0.poster && !$0.comment && seen.insert($0.url).inserted }
            .map { ReadablePicture(path: $0.kind.folder + "/" + $0.name, url: $0.url) }
            .filter { contents.text.contains("](\($0.path))") }
    }

    func adding(_ words: [String: String], to contents: Contents, _ raw: JSONValue) -> Contents {
        guard !words.isEmpty else { return contents }
        let said = pictures(contents, raw).enumerated().compactMap { index, one in
            words[one.url].flatMap { $0.allSatisfy(\.isWhitespace) ? nil : (number: index + 1, text: $0) }
        }
        guard !said.isEmpty else { return contents }
        var contents = contents
        var lines = ["", Self.wordsTitle]
        for one in said {
            lines += ["", "### 图 \(one.number)", ""]
            lines += one.text.split(whereSeparator: \.isNewline).map { HTMLToMarkdown.plainLine($0.trimmingCharacters(in: .whitespaces)) + "  " }
        }
        contents.text += lines.joined(separator: "\n") + "\n"
        contents.search += "\n" + said.map(\.text).joined(separator: "\n")
        contents.passages += said.flatMap { one in Passages.split(one.text).map { Contents.Passage(text: $0, picture: one.number) } }
        return contents
    }
}
