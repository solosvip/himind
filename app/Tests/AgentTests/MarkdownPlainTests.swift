import Testing
@testable import Agent

// 译文去掉 Markdown 记号、给列表那一行当简介（待定第 184 张，MarkdownPlain）。
// 防：列表里露出 ** 、[字](网址)、行首的 # 和 - 这些记号；把 snake_case、单个星号、算式里的字拆坏。
@Suite struct MarkdownPlainTests {
    @Test("加粗、斜体、删除线、行内代码的记号去掉，链接留字，图片不要，转义的字还原")
    func inline() {
        #expect(MarkdownPlain.text("用 **小模型** 记 *笔记*，~~不用~~ `ollama`") == "用 小模型 记 笔记，不用 ollama")
        #expect(MarkdownPlain.text("看 [我的笔记](https://example.com/notes) ![图](https://example.com/a.png)") == "看 我的笔记")
        #expect(MarkdownPlain.text(##"\# 不是标题，\*也不是斜体\*"##) == "# 不是标题，*也不是斜体*")
    }

    @Test("行首的标题、引用、列表记号去掉，空行不要")
    func lineStarts() {
        #expect(MarkdownPlain.text("## 结论\n\n> 引一句\n- 快\n* 便宜\n2. 省电") == "结论\n引一句\n快\n便宜\n省电")
    }

    @Test("不是记号的照原样：snake_case、单个星号、乘号、句中的井号")
    func leavesPlainAlone() {
        #expect(MarkdownPlain.text("my_notes_file 和 5 * 3 = 15，第 #2 条") == "my_notes_file 和 5 * 3 = 15，第 #2 条")
        #expect(MarkdownPlain.text("2026 年") == "2026 年")
    }
}
