import Foundation
import Testing
@testable import Agent

// 长文出不出「翻译」（待定第 24 张）：X 给挂着长文的那条推文标 zxx（推文本身只是长文的链接），要照长文的标题和正文看是不是中文。
// 用编的数据：照 X 长文的结构（article.article_results.result 的 title、content_state.blocks）。
@Suite struct ArticleTranslateTests {
    private func essay(lang: String = "zxx", title: String, paragraphs: [String]) throws -> XTweet {
        let blocks: [JSONValue] = paragraphs.map { .object(["type": .string("unstyled"), "text": .string($0), "entityRanges": .array([])]) }
        let article: JSONValue = .object(["title": .string(title), "content_state": .object(["blocks": .array(blocks), "entityMap": .array([])])])
        let raw = FakeTweets.tweet("1", text: "https://t.co/abc", lang: lang).setting(["article", "article_results", "result"], article)
        return try #require(XTweet(raw))
    }

    @Test("标 zxx 的英文长文出「翻译」，中文长文不出，日文长文出（防：长文只看推文的标记，英文长文没有翻译按钮）") func byArticleText() throws {
        #expect(XTranslation.translatable(try essay(title: "How I ship small tools", paragraphs: ["First, write the test.", "Then make it pass."])))
        #expect(!XTranslation.translatable(try essay(title: "我怎么做小工具", paragraphs: ["先写一个会失败的测试，再让它通过。", "用 Swift 写，几个 API 都很顺手。"])))
        #expect(XTranslation.translatable(try essay(title: "小さな道具の作り方", paragraphs: ["まずテストを書きます。", "次に通るようにします。"])))
        // 标的是中文、长文是英文：也照长文出（防：推文的标记和长文对不上时不出）
        #expect(XTranslation.translatable(try essay(lang: "zh", title: "Notes", paragraphs: ["A long English body."])))
    }

    @Test("没有长文的推文照旧看推文的标记：外文出、中文和 zxx 不出") func plainTweets() throws {
        let tweet = { (lang: String, text: String) in try #require(XTweet(FakeTweets.tweet("2", text: text, lang: lang))) }
        #expect(XTranslation.translatable(try tweet("en", "Hello there")))
        #expect(!XTranslation.translatable(try tweet("zh", "你好")))
        #expect(!XTranslation.translatable(try tweet("zxx", "https://t.co/abc")))
    }

    @Test("是不是中文：汉字占大多数、没有假名；夹几个英文词、数字、标点照样算中文") func chinese() {
        #expect(ChineseText.isChinese("用 Swift 写的 API，2026 年 11 月。"))
        #expect(!ChineseText.isChinese("Ship it. 好的"))
        // 一大段英文里引了几个汉字：还是外文（按词数比，英文词多）
        #expect(!ChineseText.isChinese("The word 中文 means Chinese, and 你好 means hello in that language."))
        #expect(!ChineseText.isChinese("日本語の文章です"))
        #expect(!ChineseText.isChinese("1234 !!! 🙂"))
        #expect(!ChineseText.isChinese(""))
    }
}
