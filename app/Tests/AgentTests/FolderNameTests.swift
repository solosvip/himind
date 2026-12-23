import Foundation
import Testing
@testable import Agent

// 每条收藏的文件夹名：「来源 / @作者 / 发布日期 开头约 20 个字」（规格「资料库」）
@Suite struct FolderNameTests {
    let shanghai = TimeZone(identifier: "Asia/Shanghai")!
    // 2026-10-24 08:00 上海时间
    let published = Date(timeIntervalSince1970: 1_792_800_000)

    func title(_ text: String, fallback: String = "图片") -> String {
        FolderName.title(published: published, text: text, fallback: fallback, timeZone: shanghai)
    }

    @Test("日期加开头 20 个字，太长的加省略号") func dateAndFirstTwentyCharacters() {
        #expect(title("大模型的提示词工程其实就是把需求说清楚这件事本身") == "2026-10-24 大模型的提示词工程其实就是把需求说清楚这…")
        #expect(title("短的不加省略号") == "2026-10-24 短的不加省略号")
        #expect(title("一二三四五六七八九十一二三四五六七八九十") == "2026-10-24 一二三四五六七八九十一二三四五六七八九十")
    }

    @Test("日期按本地时区算") func dateUsesLocalTimeZone() {
        // 防：按 UTC 算，上海早上 8 点前发的推文日期差一天
        let utcEvening = Date(timeIntervalSince1970: 1_792_785_600)  // UTC 2026-10-23 20:00 = 上海 10-24 04:00
        #expect(FolderName.title(published: utcEvening, text: "早", fallback: "图片", timeZone: shanghai) == "2026-10-24 早")
    }

    @Test("换行变空格，去掉链接和文件名里不能用的符号") func cleansText() {
        #expect(title("第一行\n\n第二行\t第三行") == "2026-10-24 第一行 第二行 第三行")
        #expect(title("看这里 https://t.co/abc123 很好") == "2026-10-24 看这里 很好")
        #expect(title("a/b\\c:d*e?f\"g<h>i|j") == "2026-10-24 abcdefghij")
        #expect(title("...隐藏") == "2026-10-24 隐藏")
    }

    @Test("表情算一个字") func emojiIsOneCharacter() {
        #expect(title(String(repeating: "👍🏽", count: 21)) == "2026-10-24 " + String(repeating: "👍🏽", count: 20) + "…")
    }

    @Test("连在一起的表情不拆开") func keepsJoinedEmoji() {
        // 防：去符号时把表情中间看不见的连接符去掉，一家三口变成三个人
        #expect(title("👨‍👩‍👧 周末") == "2026-10-24 👨‍👩‍👧 周末")
        #expect(title("a\u{202E}b\u{0007}c") == "2026-10-24 abc")  // 反转文字方向的、响铃这类控制符去掉
    }

    @Test("名字不超过系统允许的长度") func fitsFileNameLimit() {
        // 防：20 个字但每个字带一串附加符号，超过 255 字节，这条永远存不进去
        let heavy = String(repeating: "e" + String(repeating: "\u{0301}", count: 12), count: 20)
        let name = title(heavy)
        #expect(name.utf8.count + " 99".utf8.count <= 255)
        #expect(name.hasPrefix("2026-10-24 ") && name.hasSuffix("…") && name.count == 11 + 8 + 1)  // 每个字 25 字节，放得下 8 个
        #expect(FolderName.author(String(repeating: "长", count: 200)).utf8.count <= 255)
    }

    @Test("没有文字的用替代词") func fallbackWhenNoText() {
        #expect(title("https://t.co/onlyalink") == "2026-10-24 图片")
        #expect(title("", fallback: "视频") == "2026-10-24 视频")
    }

    @Test("作者文件夹是 @名字") func authorFolder() {
        #expect(FolderName.author("karpathy") == "@karpathy")
        #expect(FolderName.author("") == "@未知作者")
    }

    @Test("同名的后面加 2、3") func numbersDuplicates() {
        let taken: Set = ["2026-10-24 早", "2026-10-24 早 2"]
        #expect(FolderName.unique("2026-10-24 早", isTaken: taken.contains) == "2026-10-24 早 3")
        #expect(FolderName.unique("2026-10-24 晚", isTaken: taken.contains) == "2026-10-24 晚")
    }
}
