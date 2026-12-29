import Foundation
import Shared
import Testing
@testable import Agent

/// 外文提示词切开交出去、翻完接回来（提示词第 08 张，PromptSheet）：时间段一段对一段、可替换处跟着走、参数和代码一个字不动。内容全是编的。
@Suite struct PromptSheetTests {
    /// 每处可替换的在字里出现几次标几次
    static func slots(_ text: String, _ names: [String]) -> [PromptAPI.Span] {
        names.flatMap { PromptText.places(of: $0, in: text) }.map { range in
            let scalars = Array(text.unicodeScalars)
            let width = { (range: Range<Int>) in scalars[range].reduce(0) { $0 + UTF16.width($1) } }
            return .init(at: width(0..<range.lowerBound), length: width(range))
        }.sorted { $0.at < $1.at }
    }

    /// 时间段：几秒到几秒、是字里的哪一截
    static func segments(_ text: String, _ list: (Double, Double, String)...) throws -> [PromptAPI.Segment] {
        try list.map { from, to, words in
            let span = try #require(slots(text, [words]).first)
            return .init(start: from, end: to, at: span.at, length: span.length)
        }
    }

    static func part(_ text: String, _ at: Int, _ length: Int) -> String { String(decoding: Array(text.utf16)[at..<(at + length)], as: UTF16.self) }

    /// 几截照先后翻成这些
    static func said(_ sheet: PromptSheet, _ words: String...) -> [String: String] {
        Dictionary(uniqueKeysWithValues: zip(sheet.pieces.map(\.id), words))
    }

    static func asked(_ sheet: PromptSheet) -> [String] { sheet.pieces.map(\.text) }

    /// 中文里的可替换处：是原文第几处、写成了什么
    static func marked(_ chinese: PromptAPI.Chinese) -> [String] {
        chinese.slots.map { "\($0.of) \(part(chinese.text, $0.at, $0.length))" }
    }

    @Test("行尾跟着一长串参数的、夹着日文台词的中文不算外文（防：中文的也出「原文 | 中文」）；日文写的、英文里夹几个汉字的算") func foreign() {
        #expect(!PromptSheet.isForeign("窗台上一只打盹的橘猫 --ar 16:9 --style raw --v 7 --no blur, text, watermark, logo, frame, extra paws"))
        #expect(!PromptSheet.isForeign("夜里的渔港，老人推着一车热汤沿石阶往下走，回头笑着用日语喊：「いらっしゃい」。镜头慢慢推近，雾气漫过灯笼。"))
        #expect(PromptSheet.isForeign("港の朝、霧の中を小さな紙の船がゆっくり進む。"))
        #expect(PromptSheet.isForeign("A paper boat in a harbor, a wooden sign reads 早安, soft morning light"))
    }

    @Test("空一行的地方、时间段的头尾切开；接回来段和段中间照原样，时间段一段对一段；前面有表情的位置也数得准") func beats() throws {
        let first = "0-3s: The camera glides beside the boat 🚤.", second = "3-6s: A paper whale rises and lifts it."
        let text = "A paper boat 🌊 drifts down a narrow canal at dawn.\n\n\(first)\n- \(second)\n\nSoft morning light, no text."
        let sheet = PromptSheet(text, slots: [], segments: try Self.segments(text, (0, 3, first), (3, 6, second)))
        #expect(Self.asked(sheet) == ["A paper boat 🌊 drifts down a narrow canal at dawn.", first, second, "Soft morning light, no text."])
        let made = sheet.joined(Self.said(sheet, "清晨，纸船 🌊 沿着窄水道漂下。", "0–3 秒：镜头贴着纸船 🚤 滑行。", "3–6 秒：一头纸鲸浮起，托住它。", "柔和的晨光，不出现文字。"))
        #expect(made.text == "清晨，纸船 🌊 沿着窄水道漂下。\n\n0–3 秒：镜头贴着纸船 🚤 滑行。\n- 3–6 秒：一头纸鲸浮起，托住它。\n\n柔和的晨光，不出现文字。")
        #expect(made.segments.map { [$0.start, $0.end] } == [[0, 3], [3, 6]])
        #expect(made.segments.map { Self.part(made.text, $0.at, $0.length) } == ["0–3 秒：镜头贴着纸船 🚤 滑行。", "3–6 秒：一头纸鲸浮起，托住它。"],
                "防：点了时间跳到别的那一段")
    }

    @Test("可替换处带着记号去翻，挪了先后也认得出是哪一处；同一个名字只有一种译法，括号照原文的；代号不翻") func slots() {
        let text = "Fold a [PAPER ANIMAL] and float it on [N] ponds.\n\nPhotograph the [PAPER ANIMAL] at dusk, <MOOD> style."
        let sheet = PromptSheet(text, slots: Self.slots(text, ["[PAPER ANIMAL]", "[N]", "<MOOD>"]), segments: [])
        #expect(Self.asked(sheet) == [
            "Fold a ⟦0|[PAPER ANIMAL]⟧ and float it on ⟦1|[N]⟧ ponds.", "Photograph the ⟦2|[PAPER ANIMAL]⟧ at dusk, ⟦3|<MOOD>⟧ style."
        ])
        let made = sheet.joined(Self.said(sheet, "在 ⟦1|[几]⟧ 个池塘里，各放一只折好的⟦0|【纸动物】⟧。", "黄昏时拍下⟦2|折纸小兽⟧，⟦3|<氛围>⟧风格。"))
        #expect(made.text == "在 [N] 个池塘里，各放一只折好的[纸动物]。\n\n黄昏时拍下[纸动物]，<氛围>风格。")
        #expect(Self.marked(made) == ["1 [N]", "0 [纸动物]", "2 [纸动物]", "3 <氛围>"])
    }

    @Test("记号丢了的单独再问；还是没有的，照中文的叫法、原文的叫法找，找不着的不标，坏了一半的记号不留在字里") func lost() {
        let text = "Fold a [PAPER ANIMAL] with [COLOR] paper on [N] ponds.\n\nPhotograph the [PAPER ANIMAL]."
        let sheet = PromptSheet(text, slots: Self.slots(text, ["[PAPER ANIMAL]", "[COLOR]", "[N]"]), segments: [])
        let said = Self.said(sheet, "用彩纸折一只[纸动物]⟧，放进 [N] 个池塘。", "拍下⟦3|[纸动物]⟧。")
        #expect(sheet.lost(in: said).map(\.id) == [sheet.pieces[0].id])
        #expect(sheet.lost(in: Self.said(sheet, "⟦0|[a]⟧⟦2|[N]⟧⟦1|[b]⟧", "⟦3|[a]⟧")).isEmpty)
        let made = sheet.joined(said)
        #expect(made.text == "用彩纸折一只[纸动物]，放进 [N] 个池塘。\n\n拍下[纸动物]。")
        #expect(Self.marked(made) == ["0 [纸动物]", "2 [N]", "3 [纸动物]"])
    }

    @Test("一行末尾的参数照抄，里面可替换的还标着；一句话中间的「--quiet」不是参数；已经是中文的、没有话的不发") func parameters() {
        let drawn = "A lantern fish in ink --ar [RATIO] --style raw --v 7\nIt glows. --no blur, heavy shadow"
        let text = drawn + "\n\nlint --quiet stays silent for the whole folder\n\n背景留白。\n\n---\n\n16:9"
        let sheet = PromptSheet(text, slots: Self.slots(text, ["[RATIO]"]), segments: [])
        #expect(Self.asked(sheet) == ["A lantern fish in ink", "It glows.", "lint --quiet stays silent for the whole folder"])
        let made = sheet.joined(Self.said(sheet, "一条水墨灯笼鱼", "它发着光。", "lint --quiet 扫完整个文件夹没有动静"))
        #expect(made.text == "一条水墨灯笼鱼 --ar [RATIO] --style raw --v 7\n它发着光。 --no blur, heavy shadow\n\nlint --quiet 扫完整个文件夹没有动静\n\n背景留白。\n\n---\n\n16:9")
        #expect(Self.marked(made) == ["0 [RATIO]"])
    }

    @Test("JSON 只翻引号里的话，带着键名去问；键名、数值、色号不动，回来还是读得通的 JSON；括号写坏了的，块外面的键名也不动") func json() throws {
        let text = """
            Use this:
            {
              "scene": "a [ITEM] on a pond", "camera": {"lens": "85mm", "angle": "low angle"},
              "palette": ["warm amber", "#FFAA00"], "notes": "say \\"hello\\"\\nsoftly", "title": "灯会", "steps": 4
            }
            """
        let sheet = PromptSheet(text, slots: Self.slots(text, ["[ITEM]"]), segments: [])
        #expect(Self.asked(sheet) == ["Use this:", "a ⟦0|[ITEM]⟧ on a pond", "low angle", "warm amber", "say \"hello\"\nsoftly"])
        #expect(sheet.pieces.map(\.note) == [nil, "scene", "angle", "palette", "notes"])
        let made = sheet.joined(Self.said(sheet, "照这个：", "池塘上的⟦0|[物件]⟧", "低机位", "暖琥珀色", "轻声说\"你好\"\n再停一下"))
        let start = try #require(made.text.firstIndex(of: "{")), object = try JSONValue.parse(Data(made.text[start...].utf8))
        #expect(made.text.hasPrefix("照这个：\n{\n  \"scene\": \"池塘上的[物件]\"") && Self.marked(made) == ["0 [物件]"])
        #expect(object["camera"]["lens"].string == "85mm" && object["camera"]["angle"].string == "低机位" && object["steps"].int == 4)
        #expect(object["palette"].array == [.string("暖琥珀色"), .string("#FFAA00")] && object["notes"].string == "轻声说\"你好\"\n再停一下")

        let broken = #"{"a": "one lamp", "b": "two lamps"}, "extra": {"c": "three lamps", "d": "four lamps"}}"#
        #expect(Self.asked(.init(broken, slots: [], segments: [])) == ["one lamp", "two lamps", "three lamps", "four lamps"])
    }

    @Test("写明是哪种代码的框整块照抄；没写的框里装的是话，照样翻，框留着") func code() {
        let text = "Make a card:\n```css\n.card { color: red; }\n\n.card p { margin: 0 }\n```\nThen fill it:\n```\nA quiet harbor at night.\n\nBoats rest.\n```"
        let sheet = PromptSheet(text, slots: [], segments: [])
        #expect(Self.asked(sheet) == ["Make a card:", "Then fill it:", "A quiet harbor at night.", "Boats rest."])
        #expect(sheet.joined(Self.said(sheet, "做一张卡片：", "再填上：", "夜里安静的港口。", "船都歇着。")).text
            == "做一张卡片：\n```css\n.card { color: red; }\n\n.card p { margin: 0 }\n```\n再填上：\n```\n夜里安静的港口。\n\n船都歇着。\n```")
    }

    @Test("一截太长的在换行的地方切开，可替换的几个字里不切；什么都没翻的接回来一字不差") func long() {
        let lines = (1...60).map { "Rule \($0): keep the harbor quiet and let every single boat find its own way home before the light goes." }
        let slot = "[the name of\n\nyour harbor]", text = lines.joined(separator: "\n") + "\nSign it as \(slot)."
        let sheet = PromptSheet(text, slots: Self.slots(text, [slot]), segments: [])
        #expect(sheet.pieces.count == 4 && sheet.pieces.allSatisfy { $0.text.count <= PromptSheet.longest + 10 }, "\(sheet.pieces.map(\.text.count))")
        #expect(sheet.pieces.last?.text.hasSuffix("Sign it as ⟦0|\(slot)⟧.") == true)
        let made = sheet.joined([:])
        #expect(made.text == text && Self.marked(made) == ["0 \(slot)"])
    }

    @Test("照宽度硬折行的长文，切在一句说完的那一行（防：半句话各翻各的，接起来不成句）") func wrapped() {
        let lines = (1...30).flatMap {
            ["Boat \($0) leaves the old stone harbor at first light and", "follows the slow green current past the mill, the bridge and the",
             "sleeping ducks until it reaches the quiet lake."]
        }
        let text = lines.joined(separator: "\n"), sheet = PromptSheet(text, slots: [], segments: [])
        #expect(sheet.pieces.count == 3 && sheet.pieces.allSatisfy { $0.text.hasPrefix("Boat") && $0.text.hasSuffix("lake.") },
                "\(sheet.pieces.map { $0.text.suffix(20) })")
        #expect(sheet.joined([:]).text == text)
    }

    @Test("作者自己给了中文的：可替换处照括号的先后对，时间段照他写的认；一多一少对不上的不标，字照用") func written() throws {
        let text = "0-3s: A [BOAT] drifts.\n3-6s: It meets a <WHALE>."
        let slots = Self.slots(text, ["[BOAT]", "<WHALE>"])
        let segments = try Self.segments(text, (0, 3, "0-3s: A [BOAT] drifts."), (3, 6, "3-6s: It meets a <WHALE>."))
        let made = PromptAPI.Chinese(written: "0-3秒：【填写哪只船】漂着。\n3-6秒：它遇见<鲸>。\n\n整条都要安静", slots: slots, segments: segments)
        #expect(Self.marked(made) == ["0 【填写哪只船】", "1 <鲸>"])
        #expect(made.segments.map { Self.part(made.text, $0.at, $0.length) } == ["0-3秒：【填写哪只船】漂着。", "3-6秒：它遇见<鲸>。"])
        #expect(made.segments.map { [$0.start, $0.end] } == [[0, 3], [3, 6]])
        #expect(PromptAPI.Chinese(written: "一只船漂着，遇见<鲸>。", slots: slots, segments: segments) == .init(text: "一只船漂着，遇见<鲸>。"))
    }
}
