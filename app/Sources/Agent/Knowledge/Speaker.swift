import Foundation

/// 一句话是谁说的（知识库第 15 张）：AI 写回来的「小林」「作者」「老周（评论里）」，认到人头上，好数是不是两个不相干的人都这么说。
enum Speaker {
    /// 没写名字、说的就是写这份的人
    private static let selves: Set<String> = Set(["作者", "作者本人", "原作者", "本文作者", "原文作者", "文章作者", "视频作者", "博主", "up主", "号主", "楼主", "推主",
                                                  "发帖人", "笔者", "本人", "我", "author", "the author"].map(PageNames.key))

    /// 括号前头那个名字：「老周（评论里）」是老周。整个都在括号里的照原样
    static func name(_ who: String) -> String {
        let name = who.prefix { !"（(".contains($0) }.trimmingCharacters(in: .whitespacesAndNewlines)
        return name.isEmpty ? who.trimmingCharacters(in: .whitespacesAndNewlines) : name
    }

    /// 写的就是作者：没写、写「作者」，或者照作者的名字、账号写的。byline 是给它看的开头那行「小林（@lin）」
    static func isAuthor(_ who: String, _ author: String, byline: String) -> Bool {
        let key = PageNames.key(name(who).trimmingPrefix("@").description)
        guard !key.isEmpty, !selves.contains(key) else { return true }
        return (parts(author) + parts(byline)).contains(key)
    }

    private static func parts(_ name: String) -> [String] {
        ([name] + name.split { "（）()@｜|".contains($0) }.map(String.init)).map(PageNames.key).filter { !$0.isEmpty }
    }
}
