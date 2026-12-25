import Foundation
import Shared
import Testing
@testable import Agent

// 哔哩哔哩的动态和专栏写得全不全、下得对不对（哔哩哔哩这条线第 05 张）：小标题、列表、引用、代码、链接卡、头图、标签、文集。
// 样例是 app/Tests/Samples/BiliCollect.json 的 column（专栏）、dynamic（动态），字段照真页面上量的，内容全是编的。
// 防：列表、引用、代码整段不见了；链接只剩字；头图存两份或丢掉；读接口回的摊平写法读不出来。
@Suite struct BiliOpusTests {
    static let columnFolder = "收藏/哔哩哔哩/@虚构的观星人/2026-11-08 第一次拍星空要带什么"

    static let columnBody = """

        ![图片 1](https://i0.hdslb.com/bfs/article/fake-pic-20.jpg)

        ## 1. 要带的东西

        - 三脚架
            - 重一点的更稳
        - 快门线

        ![图片 2](https://i0.hdslb.com/bfs/article/fake-pic-21.jpg)

        > 别忘了带厚衣服。
        >
        > 山顶比山下冷十度。

        1. 先对焦到最亮的星
        2. 曝光时间照这个算：

        ```python
        seconds = 500 / 焦距
        print(seconds)
        ```

        对照表：[编的对照表](https://example.com/table)，原网址 https://example.com/more

        [山顶看一夜星星（延时）](https://www.bilibili.com/video/BV1Fake00001)

        """

    @Test("专栏的 内容.md：开头带文集、标签；头图在最前、正文里有的不重写；小标题、两层列表、引用、代码、链接、链接卡都照写")
    func column() async throws {
        let agent = try await TestAgent.start(downloadMedia: false)
        defer { agent.stop() }
        #expect(try await BiliCollectTests.collect(agent, "column").body["status"].string == "accepted")
        #expect(try agent.contents(Self.columnFolder) == """
            ---
            来源: 哔哩哔哩
            作者: "虚构的观星人"
            发布: 2026-11-08 20:00
            保存: 2026-11-10 09:00
            链接: https://www.bilibili.com/opus/900000000000000003
            文集: "观星笔记"
            标签: "星空、摄影入门"
            数据: 点赞 40 · 投币 9 · 收藏 21
            ---

            # 第一次拍星空要带什么

            """ + Self.columnBody)
    }

    @Test("读接口回的那一份把列表、引用摊平了：写出来和页面自带的一样")
    func flattened() throws {
        let nested = try BiliOpus(BiliCollectTests.samples["column"]["raw"])
        let flat = try BiliOpus(Self.changed("column") { paragraph in
            if let items = paragraph["list"]["children"].array {
                let list: [JSONValue] = items.map {
                    .object(["level": $0["level"], "order": $0["order"], "nodes": $0["children"].array?.first?["text"]["nodes"] ?? .null])
                }
                return [.object(["para_type": .int(5), "list": .object(["style": paragraph["list"]["style"], "items": .array(list)])])]
            }
            guard let quoted = paragraph["blockquote"]["children"].array else { return [paragraph] }
            return quoted.map { .object(["para_type": .int(4), "text": $0["text"]]) }
        })
        #expect(flat.pieces == nested.pieces && flat.pieces.count > 9)
    }

    @Test("动态：没有标题，字在前图在后；话题只留字、链接留网址；话题名当标签")
    func dynamic() async throws {
        let agent = try await TestAgent.start(downloadMedia: false)
        defer { agent.stop() }
        #expect(try await BiliCollectTests.collect(agent, "dynamic").body["status"].string == "accepted")
        let folder = try #require(try agent.items().first?["folder"]?.text)
        let contents = try agent.contents(folder)
        #expect(contents.contains("标签: \"周末去看星星\"\n"), "\(contents)")
        #expect(contents.hasSuffix("""
            ---

            \\#周末去看星星#
            今晚的银河，完整的过程在[山顶看一夜星星（延时）](https://www.bilibili.com/video/BV1Fake00001)里 \\[星星眼\\]

            ![图片 1](https://i0.hdslb.com/bfs/article/fake-pic-11.jpg)

            ![图片 2](https://i0.hdslb.com/bfs/article/fake-pic-12.jpg)

            """), "\(contents)")
    }

    @Test("详情里的字：列表带记号、链接后面写网址、字就是网址的不重写；图照先后")
    func detail() async throws {
        let agent = try await TestAgent.start()
        defer { agent.stop() }
        _ = try await BiliCollectTests.collect(agent, "column")
        let id = try #require(try agent.rows("SELECT id FROM items").first?[0].integer)
        let note = try NoteAPI.Reply.decoded(try await agent.get("\(NoteAPI.path)?id=\(id)").data)
        #expect(note.text == """
            1. 要带的东西
            · 三脚架
              · 重一点的更稳
            · 快门线
            别忘了带厚衣服。
            山顶比山下冷十度。
            1. 先对焦到最亮的星
            2. 曝光时间照这个算：
            seconds = 500 / 焦距
            print(seconds)
            对照表：编的对照表（https://example.com/table），原网址 https://example.com/more
            山顶看一夜星星（延时）（https://www.bilibili.com/video/BV1Fake00001）
            """)
        #expect(note.images.map { "\($0.width)x\($0.height)" } == ["1920x800", "1600x900"])
    }

    @Test("专栏的详情带着照原来先后写的正文，图夹在段落中间、写的是详情里那几张图的地址（下好了是本机的）；动态没有这一份（防：图全堆到最上面；正文里的图还去原网站取）")
    func body() async throws {
        let agent = try await TestAgent.start(downloadMedia: false)
        defer { agent.stop() }
        _ = try await BiliCollectTests.collect(agent, "column")
        _ = try await BiliCollectTests.collect(agent, "dynamic")
        let rows = try agent.rows("SELECT id FROM items ORDER BY id")
        let ids = rows.compactMap { $0[0].integer }
        try agent.sql("UPDATE files SET state = 'done' WHERE item_id = \(ids[0]) AND name = '2.webp'")
        let column = try NoteAPI.Reply.decoded(try await agent.get("\(NoteAPI.path)?id=\(ids[0])").data)
        #expect(column.images.map { $0.src.hasPrefix("https://") } == [true, false], "\(column.images)")
        var wanted = Self.columnBody.trimmingCharacters(in: .newlines)
        for (at, address) in ["https://i0.hdslb.com/bfs/article/fake-pic-20.jpg", "https://i0.hdslb.com/bfs/article/fake-pic-21.jpg"].enumerated() {
            wanted = wanted.replacingOccurrences(of: "![图片 \(at + 1)](\(address))", with: "![图片](\(column.images[at].src))")
        }
        #expect(column.body == wanted)
        let dynamic = try NoteAPI.Reply.decoded(try await agent.get("\(NoteAPI.path)?id=\(ids[1])").data)
        #expect(dynamic.body == nil && dynamic.images.count == 2)
    }

    @Test("设置「下载媒体」里勾上哔哩哔哩的图片：图文的图全下；没勾只下第一张")
    func downloads() async throws {
        for ticked in [true, false] {
            let agent = try await TestAgent.start(downloadMedia: false)
            defer { agent.stop() }
            let setting: JSONValue = .object(["enabled": .bool(true), "images": .array(ticked ? [.string("bili")] : []), "videos": .array([])])
            let body = try JSONValue.object(["media_download": setting]).encoded()
            #expect(try await agent.send("PUT", SettingsAPI.settings, body: body, origin: nil).status == 200)
            _ = try await BiliCollectTests.collect(agent, "dynamic")
            let states = Dictionary(uniqueKeysWithValues: try agent.rows("SELECT name, state FROM files").map { ($0[0].text ?? "", $0[1].text) })
            #expect(states["1.webp"] != "remote" && (states["2.webp"] != "remote") == ticked, "\(ticked) \(states)")
        }
    }

    @Test("只有 http 的外站网址照原样留；网址里的括号换掉，链接不断；不是网址的当普通字")
    func links() throws {
        func text(_ url: String) throws -> [String] {
            let node: JSONValue = .object(["rich": .object(["text": .string("一处"), "jump_url": .string(url)])])
            let pieces = BiliParagraphs.pieces(.object(["para_type": .int(1), "text": .object(["nodes": .array([node])])]))
            return Array(BiliParagraphs.markdown(pieces) { _ in "" }.dropFirst())
        }
        #expect(try text("http://example.com/a") == ["[一处](http://example.com/a)"])
        #expect(try text("https://example.com/a(1)") == ["[一处](https://example.com/a%281%29)"])
        #expect(try text("javascript:alert(1)") == ["一处"])
        #expect(try text("") == ["一处"])
    }

    /// 样例里那一条的 raw，正文的每一段换一换
    static func changed(_ name: String, _ change: (JSONValue) -> [JSONValue]) -> JSONValue {
        let opus = BiliCollectTests.samples[name]["raw"]["opus"]
        let modules: [JSONValue] = (opus["modules"].array ?? []).map { module in
            guard let paragraphs = module["module_content"]["paragraphs"].array else { return module }
            return .object(["module_type": module["module_type"], "module_content": .object(["paragraphs": .array(paragraphs.flatMap(change))])])
        }
        return .object(["opus": .object(["id_str": opus["id_str"], "modules": .array(modules)])])
    }
}
