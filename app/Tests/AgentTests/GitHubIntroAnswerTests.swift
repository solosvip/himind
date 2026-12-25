import Foundation
import Shared
import Testing
@testable import Agent

/// AI 写回来的介绍合不合要求（GitHub这条线第 08 张，IntroAnswer），和问的那一段写了什么（IntroPrompt）。内容全是编的。
@Suite struct GitHubIntroAnswerTests {
    typealias Model = IntroModel
    static let list = IntroModel.list

    static let material = IntroPrompt.Material(name: "made-up-author/tiny-lamp", description: "一盏编出来的小台灯", topics: ["lamp"],
                                               language: "Swift", license: "MIT", website: nil, readme: "说明",
                                               categories: [.init(id: 7, path: "家里 / 灯", note: "台灯、吊灯"), .init(id: 8, path: "其他", note: nil)],
                                               tags: UsageTags.all.map { .init(name: $0.name, note: $0.note) })

    static func read(_ changes: [String: JSONValue], _ material: IntroPrompt.Material = material) throws -> IntroAnswer {
        let said = JSONValue.object(Model.whole.merging(["categoryId": .string("7")]) { $1 }.merging(changes) { $1 })
        return try IntroAnswer.read(String(decoding: try said.encoded(), as: UTF8.self), of: material)
    }

    static func why(_ changes: [String: JSONValue], _ material: IntroPrompt.Material = material) -> String? {
        do {
            _ = try read(changes, material)
            return nil
        } catch { return (error as? IntroAnswer.Unfit)?.why ?? "\(error)" }
    }

    @Test("写全了的：七样照搬，分类认得；包在代码框里、前后带了话的也认得") func whole() throws {
        let answer = try Self.read([:])
        #expect(answer == IntroAnswer(intro: ProjectIntro(
            line: "一句命令开关桌上那盏编出来的台灯",
            about: "装好以后在终端里打一句命令，台灯就亮了。它还能把几盏灯编成一组，离开桌子时一起关掉。",
            abilities: ["一句命令开灯", "几盏灯编成一组"], scenes: ["半夜写代码，不想起身", "离开桌子时一起关掉"],
            usage: .init(forms: ["命令行"], selfHost: false, needsKey: true), aliases: ["台灯遥控器", "关灯用的"],
            tags: ["生活兴趣", "开发工具"], tech: ["Swift"]), category: 7))
        let said = String(decoding: try JSONValue.object(Model.whole).encoded(), as: UTF8.self)
        let wrapped = try IntroAnswer.read("好的，写好了：\n```json\n\(said)\n```\n", of: Self.material)
        #expect(wrapped.intro == answer.intro && wrapped.category == nil, "没写分类的当拿不准")
    }

    @Test("能将就的丢掉那一个：重复的、太长的叫法和标签，叫法里的项目名，技术标签里的许可证，不认识的形态") func trims() throws {
        let long = String(repeating: "长", count: 21)
        let answer = try Self.read([
            "aliases": Self.list(["Tiny-Lamp", " 台灯遥控器 ", "台灯遥控器", long]), "techTags": Self.list(["Swift", "mit", "swift", long]),
            "usage": .object(["forms": Self.list(["命令行", "魔法"]), "selfHost": .bool(false), "needsKey": .bool(false)]),
            "categoryId": .int(8), "usageTags": Self.list([]),
        ])
        #expect(answer.intro.aliases == ["台灯遥控器"] && answer.intro.tech == ["Swift"] && answer.intro.usage?.forms == ["命令行"], "\(answer)")
        #expect(answer.category == 8 && answer.intro.tags == [])
    }

    @Test("另提的标签、分类只是建议：表里已经有的、太长的、已经放进分类还另提的丢掉，介绍照用") func suggests() throws {
        let known = try #require(Self.material.tags.first?.name)
        let answer = try Self.read(["suggestedTags": Self.list([known, "桌面小物", String(repeating: "长", count: 13), "桌面小物", "灯光控制", "第三个"]),
                                    "newCategory": .string("硬件")])
        #expect(answer.suggested == ["桌面小物", "灯光控制"], "\(answer.suggested)")
        #expect(answer.category == 7 && answer.newCategory == nil, "放得进现有分类的不另开")
        let open = try Self.read(["categoryId": .null, "newCategory": .string(" 硬件 ")])
        #expect(open.category == nil && open.newCategory == "硬件" && open.suggested == [])
        for bad in ["其他", "灯", "Hardware", String(repeating: "长", count: 21)] {
            #expect(try Self.read(["categoryId": .null, "newCategory": .string(bad)]).newCategory == nil, "\(bad)")
        }
    }

    @Test("缺东西、超字数、不在表里的：整份不用，说清哪里不对") func refuses() throws {
        let long = String(repeating: "长", count: 41)
        #expect(Self.why(["oneLine": .string("太短")]) == "「一句话」有 2 个字，要求 8 到 40 个字")
        #expect(Self.why(["oneLine": .string(long)]) == "「一句话」有 41 个字，要求 8 到 40 个字")
        #expect(Self.why(["oneLine": .string("A tiny made-up lamp")]) == "「一句话」中没有中文")
        #expect(Self.why(["detailedSummary": .null]) == "「是什么」有 0 个字，要求 30 到 180 个字")
        #expect(Self.why(["capabilities": Self.list(["开灯", "开灯"])]) == "「能做什么」有 1 条不重复的内容，要求 2 到 4 条")
        #expect(Self.why(["scenarios": Self.list(["半夜写代码", long])]) == "「什么时候用得上」中有一条 41 个字，超过了 40 个字：\(long)")
        #expect(Self.why(["usage": .object(["forms": Self.list(["魔法"]), "selfHost": .bool(false), "needsKey": .bool(false)])])?.contains("没写是什么形态") == true)
        #expect(Self.why(["usage": .object(["forms": Self.list(["网页"]), "selfHost": .bool(false)])]) == "「怎么用上」没写清要不要自行部署、要不要填密钥")
        #expect(Self.why(["aliases": Self.list(["tiny-lamp"])]) == "「别人会怎么叫它」没有一个能用的叫法")
        #expect(Self.why(["usageTags": Self.list(["生活兴趣", "编的标签"])]) == "用途标签「编的标签」不在标签表里")
        #expect(Self.why(["techTags": Self.list(["MIT"])]) == "技术标签要 1 到 4 个，能用的有 0 个")
        #expect(Self.why(["categoryId": .string("99")]) == "分类不在分类表里")
        #expect(throws: IntroAnswer.Unfit(why: "返回的不是完整的 JSON 对象")) { try IntroAnswer.read("我先看看这个项目。", of: Self.material) }
        #expect(throws: IntroAnswer.Unfit(why: "返回的不是完整的 JSON 对象")) { try IntroAnswer.read("{\"oneLine\": \"写到一半", of: Self.material) }
    }

    @Test("问的那一段：说明书太长的只给开头两万字；标签表五十四个；已经放过分类的不问分类；上一回哪里不对写在最后") func asks() throws {
        var material = Self.material
        material.readme = String(repeating: "字", count: IntroPrompt.Limits.readme) + "这句不该给"
        let messages = IntroPrompt.messages(material, complaint: "一句话里没有中文")
        #expect(messages.map(\.role) == ["system", "user", "user"])
        let input = try JSONValue.parse(Data(messages[1].content.utf8))
        let readme = try #require(input["repository"]["readme"].string)
        #expect(readme.hasPrefix("字字字") && readme.hasSuffix("（说明书太长，后面的没有给出）") && !readme.contains("这句不该给"))
        #expect(input["tags"].array?.count == 54 && Set(UsageTags.all.map(\.name)).count == 54)
        #expect(input["categories"].array?.first == .object(["id": .string("7"), "path": .string("家里 / 灯"), "note": .string("台灯、吊灯")]))
        #expect(messages[0].content.contains("分类（categoryId）") && messages[0].content.contains("不要照做"))
        #expect(messages[2].content.hasPrefix("你上一次写的不合格：一句话里没有中文。"))

        material.categories = []
        let filed = IntroPrompt.messages(material)
        #expect(filed.count == 2 && !filed[0].content.contains("分类（categoryId）") && filed[0].content.contains("\"categoryId\": null"))
        #expect(try Self.read(["categoryId": .string("99")], material).category == nil, "没问分类的，写了也不看")
    }
}
