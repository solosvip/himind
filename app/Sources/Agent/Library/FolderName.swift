import Foundation

// 收藏文件夹的名字（规格「资料库」）：收藏/<来源>/@<作者>/<发布日期> <开头约 20 个字>/。
// 名字定了就不改：交给过 AI 的路径一直有效，作者改名后新存的才进新名字的文件夹。
enum FolderName {
    static let leadLength = 20
    /// 文件名最多 255 字节（APFS）。开头那段最多占 200，给日期、省略号、「 2」这类后缀留出余地；
    /// 一个字带一串附加符号时，20 个字能有好几百字节
    static let leadBytes = 200
    static let authorBytes = 100

    /// 「2026-10-24 大模型的提示词工程其实就是…」。text 是正文（来源的转义符号由适配器换回字符）；
    /// 去掉链接、符号后一个字都不剩时用 fallback（「图片」「视频」）。
    static func title(published: Date, text: String, fallback: String, timeZone: TimeZone) -> String {
        let lead = lead(of: text)
        return LocalTime.day(published, timeZone) + " " + (lead.isEmpty ? fallback : lead)
    }

    static func author(_ handle: String) -> String {
        let name = prefix(clean(handle), characters: .max, bytes: authorBytes)
        return "@" + (name.isEmpty ? "未知作者" : name)
    }

    /// 同一作者同一天、开头也一样时，后面加「 2」「 3」……
    static func unique(_ name: String, isTaken: (String) throws -> Bool) rethrows -> String {
        guard try isTaken(name) else { return name }
        var number = 2
        while try isTaken("\(name) \(number)") { number += 1 }
        return "\(name) \(number)"
    }

    private static func lead(of text: String) -> String {
        let withoutLinks = text.replacing(/https?:\/\/\S+/, with: " ")
        let cleaned = clean(withoutLinks)
        let kept = prefix(cleaned, characters: leadLength, bytes: leadBytes)
        return kept == cleaned ? cleaned : kept.trimmingCharacters(in: .whitespaces) + "…"
    }

    /// 按字数（表情、带附加符号的字都算一个）和字节数都不超
    private static func prefix(_ text: String, characters: Int, bytes: Int) -> String {
        var result = ""
        var used = 0
        for character in text.prefix(characters) {
            used += character.utf8.count
            guard used <= bytes else { break }
            result.append(character)
        }
        return result
    }

    /// 换行、连着的空白变一个空格；去掉文件名里不能用的符号（各系统、网盘、对象存储都不出问题的那一套）、
    /// 控制符和改文字方向的符号；表情中间看不见的连接符留着，不然连在一起的表情会拆开。
    /// 开头的点也去掉，不然访达里看不见这个文件夹。
    private static func clean(_ text: String) -> String {
        let forbidden = CharacterSet(charactersIn: "/\\:*?\"<>|\u{200E}\u{200F}\u{202A}\u{202B}\u{202C}\u{202D}\u{202E}\u{2066}\u{2067}\u{2068}\u{2069}")
        let kept = String(String.UnicodeScalarView(text.unicodeScalars.map { scalar in
            CharacterSet.whitespacesAndNewlines.contains(scalar) ? " " : scalar
        }.filter { !forbidden.contains($0) && $0.properties.generalCategory != .control }))
        let spaced = kept.split(separator: " ", omittingEmptySubsequences: true).joined(separator: " ")
        return String(spaced.drop { $0 == "." || $0 == " " })
    }
}
