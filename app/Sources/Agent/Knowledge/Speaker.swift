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

    /// 比名字用的：「老周（评论里）」和「老周」一样，「@lin」和「lin」一样
    static func key(_ who: String) -> String { PageNames.key(name(who).trimmingPrefix("@").description) }

    /// 写的就是作者：没写、写「作者」，或者照作者的名字、账号写的。byline 是给它看的开头那行「小林（@lin）」
    static func isAuthor(_ who: String, _ author: String, byline: String) -> Bool {
        let key = key(who)
        guard !key.isEmpty, !selves.contains(key) else { return true }
        return (parts(author) + parts(byline)).contains(key)
    }

    private static let nobody: Set<String> = Set(["没写是谁", "没写名字", "不知道是谁", "不清楚是谁", "未知", "不详", "佚名", "匿名", "人", "网友", "用户", "读者", "观众", "粉丝",
                                                  "朋友", "同事", "同学", "专家", "业内人士", "知情人士", "评论者", "评论", "大家", "anonymous", "unknown", "someone"]
        .map(PageNames.key))
    private static let some = ["评论区的", "评论区", "一位", "一个", "一名", "某位", "某个", "某", "有的", "有位", "有", "几位", "很多", "不少", "其他", "别的", "匿名"]

    /// 没写是谁：空的、「没写是谁」，或者「网友」「有人」「一位用户」这种，认不到哪一个人头上。两处都这样，说不定是同一个人
    static func isUnknown(_ who: String) -> Bool {
        var name = name(who)
        for _ in 0..<2 {
            if name.isEmpty || nobody.contains(PageNames.key(name)) { return true }
            if name.hasSuffix("们") { name.removeLast() }
            if let head = some.first(where: name.hasPrefix) { name.removeFirst(head.count) }
        }
        return name.isEmpty || nobody.contains(PageNames.key(name))
    }

    /// 一句话里拿「作者」「我」当说话的人，离开那一份就看不出是谁：回写着的那几个字。前面写了是哪一份的（《某某》的作者）不算。
    /// 「和作者一起长大」「作者的父亲」也一样
    static func faceless(in text: String) -> String? {
        let calls = text.matches(of: #/
            (作者|博主|楼主|推主|号主|笔者|发帖人|(?i:up)主|本人|我) (?:本人|自己)?
            (?:认为|觉得|说(?!明|法)|表示|建议|提到|指出|估计|推测|猜|发现|试过|实测)
            /#)
        let said = calls.first { call in
            guard call.range.lowerBound > text.startIndex else { return true }
            let before = text[text.index(before: call.range.lowerBound)]
            return ["本人", "我"].contains(call.output.1) ? before.isPunctuation || before.isWhitespace : !"的》」）".contains(before)
        }.map { String($0.output.0) }
        return said ?? text.matches(of: #/
            ([和与跟同陪替给向]) (?:作者|博主|楼主|笔者) (?!们|权|署名)
            | (作者|博主|楼主|笔者) (?: 自己 | 小时候 | 童年 | 的 (?:父|母|爸|妈|妻|丈夫|孩子|儿子|女儿|哥|姐|弟|妹|朋友|同事|同学|老师|家|老家) )
            /#).first { call in
            guard call.output.1 == nil, call.range.lowerBound > text.startIndex else { return true }
            return !"的》」）".contains(text[text.index(before: call.range.lowerBound)])
        }.map { String($0.output.0) }
    }

    private static func parts(_ name: String) -> [String] {
        ([name] + name.split { "（）()@｜|".contains($0) }.map(String.init)).map(PageNames.key).filter { !$0.isEmpty }
    }
}
