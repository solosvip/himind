import Foundation
import Shared

// YouTube 视频的翻译怎么分（YouTube这条线第 03 张，照 Reddit 那一套，RedditTranslation）：
// - 哪些出「翻译」：标题、简介、评论的字不是中文（ChineseText，有字、汉字不占多数）就出。不看视频标的原声语言：简介、评论常常和原声不是一种话。
// - 点一次翻哪些：正文那一回（main）是标题和简介；评论各自点，一次只翻那一条。视频文字另有它自己的翻译（视频转文字那一套）。
// - 拆成几段交给模型：标题一段（编号 视频编号#title），简介按空行分段、每段一段（视频编号#3，从 0 数）；只有网址的段不翻。评论整条一段（编号就是评论编号）。
// - 内容.md 末尾「## 译文」一节：视频在前，翻过的评论照评论区的顺序跟在后面。
enum YouTubeTranslation {
    static func units(_ video: YouTubeVideo, part: String) throws -> [TranslationUnit] {
        if part == TranslateAPI.Request.main {
            let pieces = pieces(of: video)
            guard translatable(pieces.map(\.text)) else { return [] }
            let blocks = paragraphs(video.description)
            return [TranslationUnit(id: video.id, pieces: pieces, assemble: { texts in
                guard pieces.allSatisfy({ texts[$0.id] != nil }) else { return nil }
                return ItemDetail.Translation(text: "", article: .init(title: texts[video.id + "#title"] ?? video.title,
                                                                        blocks: blocks.indices.map { texts["\(video.id)#\($0)"] }))
            })]
        }
        guard let comment = everyone(video.comments).first(where: { $0.id == part }) else {
            throw Rejection(status: 404, message: "此评论不存在，可能已被删除")
        }
        guard translatable([comment.text]) else { return [] }
        return [TranslationUnit(id: comment.id, pieces: [.init(id: comment.id, text: comment.text)], assemble: { texts in
            texts[comment.id].map { ItemDetail.Translation(text: $0) }
        })]
    }

    /// 视频（标题和简介）出不出「翻译」（详情里照它画那一行）
    static func translatable(_ video: YouTubeVideo) -> Bool { translatable(pieces(of: video).map(\.text)) }

    /// 评论出不出「翻译」
    static func translatable(_ comment: YouTubeVideo.Comment) -> Bool { translatable([comment.text]) }

    /// 简介按空行分段（详情里 article.blocks 也照这个分，译文一段对一段）
    static func paragraphs(_ text: String) -> [String] {
        var blocks: [String] = []
        var current: [String] = []
        for line in text.components(separatedBy: .newlines) {
            if line.trimmingCharacters(in: .whitespaces).isEmpty {
                if !current.isEmpty { blocks.append(current.joined(separator: "\n")) }
                current = []
            } else {
                current.append(line)
            }
        }
        if !current.isEmpty { blocks.append(current.joined(separator: "\n")) }
        return blocks
    }

    /// 内容.md 末尾的「译文」一节：视频（标题加粗、翻过的段）、翻过的评论；一条都没翻过是空的
    static func markdown(_ video: YouTubeVideo, _ translations: Translations) -> [String] {
        guard !translations.isEmpty else { return [] }
        var lines: [String] = []
        if let article = translations[video.id]?.article {
            lines += ["", "### 视频", "", "**\(article.title)**"]
            for block in article.blocks.compactMap({ $0 }) { lines += [""] + block.components(separatedBy: "\n") }
        }
        for comment in everyone(video.comments) {
            guard let translation = translations[comment.id] else { continue }
            let time = YouTubeContents.when(comment)
            lines += ["", "### 评论：\(comment.author.isEmpty ? "YouTube 用户" : comment.author)" + (time.isEmpty ? "" : " · " + time), ""]
            lines += translation.text.components(separatedBy: "\n")
        }
        return lines.isEmpty ? [] : ["", "## 译文"] + lines
    }

    /// 要搜的字里加的：标题和简介的译文（评论本来就不进关键词搜索，它的译文也不进）
    static func searchText(_ video: YouTubeVideo, _ translations: Translations) -> [String] {
        guard let article = translations[video.id]?.article else { return [] }
        return [article.title] + article.blocks.compactMap { $0 }
    }

    /// 列表那一行的字换成标题的译文；没翻过是 nil
    static func lead(_ video: YouTubeVideo, _ translations: Translations) -> String? {
        translations[video.id]?.article?.title
    }

    /// 列表那一行的简介换成简介的译文（待定第 184 张）：没翻的段（只有网址的）照原文接上；没翻过是 nil
    static func summary(_ video: YouTubeVideo, _ translations: Translations) -> String? {
        guard let blocks = translations[video.id]?.article?.blocks else { return nil }
        let original = paragraphs(video.description)
        return original.indices.map { index in (index < blocks.count ? blocks[index] : nil) ?? original[index] }.joined(separator: "\n")
    }

    /// 要交给模型的几段：标题、简介里有字的每一段（只有网址的不翻）
    private static func pieces(of video: YouTubeVideo) -> [Translator.Piece] {
        var out: [Translator.Piece] = [.init(id: video.id + "#title", text: video.title)]
        for (index, block) in paragraphs(video.description).enumerated() where hasWords(block) {
            out.append(.init(id: "\(video.id)#\(index)", text: block))
        }
        return out
    }

    /// 有字、不是中文
    private static func translatable(_ texts: [String]) -> Bool {
        let text = texts.joined(separator: "\n")
        return hasWords(text) && !ChineseText.isChinese(text)
    }

    /// 去掉链接、空白以后还有字
    private static func hasWords(_ text: String) -> Bool {
        text.split(whereSeparator: \.isWhitespace).contains { !$0.hasPrefix("http://") && !$0.hasPrefix("https://") && $0.contains { $0.isLetter } }
    }

    /// 评论区里的每一条（连回复），照评论区的顺序
    private static func everyone(_ comments: [YouTubeVideo.Comment]) -> [YouTubeVideo.Comment] {
        comments.flatMap { [$0] + everyone($0.replies) }
    }
}
