import Foundation

/// 电脑上的文件现在能收哪几种、各归哪一栏、用哪个读法（登记表）。接上一种：写一个读法，在 all 里加一行
/// （同一栏里可以有好几种，例如「文件」里的 PDF 和 MD 各一行；窗口里的蒙层、收不了时的话照这张表自己写）
struct LocalKind: Sendable {
    let source: Source
    /// 这一种写给用户看的叫法：「现在只能添加视频、PDF」
    let name: String
    let reader: any LocalFileReader

    static let all: [LocalKind] = [
        LocalKind(source: .video, name: "视频", reader: VideoFileReader()),
        LocalKind(source: .image, name: "图片", reader: ImageReader()),
        LocalKind(source: .file, name: "PDF", reader: PDFFileReader()),
        LocalKind(source: .file, name: "MD", reader: MarkdownFileReader()),
        LocalKind(source: .file, name: "Word", reader: WordFileReader()),
        LocalKind(source: .file, name: "TXT", reader: TextFileReader()),
    ]

    /// 照后缀认；认不出（还收不了）是 nil
    static func of(_ name: String, in kinds: [LocalKind]) -> LocalKind? {
        let ext = (name as NSString).pathExtension.lowercased()
        return kinds.first { $0.reader.extensions.contains(ext) }
    }
}
