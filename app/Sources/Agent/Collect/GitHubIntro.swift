import Foundation
import Shared

// GitHub 项目的中文介绍存哪、怎么写进 内容.md（GitHub这条线第 06、08 张）：收藏文件夹里隐藏的 .介绍.json，和译文一样跟着文件夹走，
// 重新抓取、翻译时都不丢（Annotations）。写进 内容.md 的几节夹在原简介和说明书中间，说法和窗口里一样。
enum GitHubIntro {
    static let file = ".介绍.json"
    /// AI 重写好、等用户说换不换的那一份（第 13 张）
    static let draftFile = ".介绍草稿.json"

    /// 存着的；没有、读不懂（手改坏了）是 nil，当没写过
    static func read(in folder: URL, file: String = Self.file) -> ProjectIntro? {
        guard let data = try? Data(contentsOf: folder.appending(path: file)) else { return nil }
        return try? JSONDecoder().decode(ProjectIntro.self, from: data)
    }

    /// 整份写回（先写临时文件再换上，断电也不会只剩半份）
    static func write(_ intro: ProjectIntro, to folder: URL, file: String = Self.file) throws {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
        try encoder.encode(intro).write(to: folder.appending(path: file), options: .atomic)
    }

    /// 用途的在前，技术的在后；两边都有的只留一个
    static func tags(_ intro: ProjectIntro) -> [String] {
        (intro.tags + intro.tech).reduce(into: []) { if !$0.contains($1) { $0.append($1) } }
    }

    /// 内容.md 里的几节；没有的那一节不写
    static func markdown(_ intro: ProjectIntro) -> [String] {
        var lines: [String] = []
        for text in [intro.line, intro.about] where !text.isEmpty { lines += ["", plain(text)] }
        func list(_ title: String, _ points: [String]) {
            if !points.isEmpty { lines += ["", "## " + title, ""] + points.map { "- " + plain($0) } }
        }
        list("能做什么", intro.abilities)
        list("什么时候用得上", intro.scenes)
        list("怎么用上", intro.usage.map(usage) ?? [])
        if !intro.aliases.isEmpty { lines += ["", "## 别人会怎么叫它", "", plain(intro.aliases.joined(separator: "、"))] }
        return lines
    }

    /// 一段就写成一行：里面的换行当空格，免得一条断成两条
    private static func plain(_ text: String) -> String {
        HTMLToMarkdown.plainLine(text.split(whereSeparator: \.isNewline).joined(separator: " "))
    }

    private static func usage(_ usage: ProjectIntro.Usage) -> [String] {
        (usage.forms.isEmpty ? [] : ["形式：" + usage.forms.joined(separator: "、")])
            + ["部署：" + (usage.selfHost ? "需要自行部署" : "不需要"), "密钥：" + (usage.needsKey ? "需要填写" : "不需要")]
    }

    /// 按字、按意思搜都照它：一样一行。「怎么用上」只放形式（「不需要」这种字搜来没用）
    static func words(_ intro: ProjectIntro) -> [String] {
        let joined = [intro.usage?.forms ?? [], intro.aliases, tags(intro)].map { $0.joined(separator: "、") }
        return ([intro.line, intro.about] + intro.abilities + intro.scenes + joined).filter { !$0.isEmpty }
    }
}
