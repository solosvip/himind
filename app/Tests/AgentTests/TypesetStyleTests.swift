import Foundation
import Shared
import Testing
@testable import Agent

// 设置「排版样式」用的接口（公众号这条线第 10 张，Shared 的 TypesetStyleAPI）：像外框那样来新建、导入、打开、改名、删除、设默认，
// 再看资料库「排版样式」文件夹里的文件和列出来的对不对上。打开、放进废纸篓换成假的（FakeFinder），不真开编辑器、不往废纸篓里扔。
@Suite struct TypesetStyleTests {
    typealias API = TypesetStyleAPI

    @Test("新建：写起步模板、叫默认的编辑器打开；列出来有名字和开头那句说明，按访达的排法；重名（大小写不同也算）不收，名字不合规的说清")
    func create() async throws {
        let desk = FakeFinder()
        let agent = try await TestAgent.start(finder: desk.actions)
        defer { agent.stop() }
        #expect(try await agent.get(API.styles).body == .object(["styles": .array([])]))

        #expect(try await post(agent, API.styles, ["name": .string("简洁")]).status == 200)
        let file = agent.library.appending(path: "排版样式/简洁.md")
        #expect(try String(contentsOf: file, encoding: .utf8) == StyleTemplate.text)
        #expect(desk.opened == ["简洁.md"], "防：建好了不打开，用户找不到在哪写")
        _ = try await post(agent, API.styles, ["name": .string(" 简洁 10.md ")])
        let listed = try await post(agent, API.styles, ["name": .string("简洁 2")])
        #expect(listed.body["styles"].array?.map { $0["name"].string } == ["简洁", "简洁 2", "简洁 10"], "防：「简洁 10」排在「简洁 2」前面")
        #expect(listed.body["styles"].array?.first?["summary"].string == "一句话说这种样式读起来是什么感觉（设置里的列表显示这一句，改成你自己的）。")

        _ = try await post(agent, API.styles, ["name": .string("Clean")])
        let taken = try await post(agent, API.styles, ["name": .string("clean")])
        #expect(taken.status == 409 && taken.body["error"].string == "已经有叫「clean」的排版样式了", "防：大小写不同当成两份，盖掉了原来那份")
        #expect(try String(contentsOf: agent.library.appending(path: "排版样式/Clean.md"), encoding: .utf8) == StyleTemplate.text)
        let bad: [(String, String)] = [(" ", "排版样式要起个名字"), (".藏起来", "名字不能用「.」开头：访达里会看不见这个文件"),
                                       ("一/二", "名字里不能有「/」"), ("一:二", "名字里不能有「:」"), ("一\t二", "名字里不能有换行、制表这类看不见的字"),
                                       (String(repeating: "长", count: API.maxName + 1), "名字最多 \(API.maxName) 个字"),
                                       // 一个拼起来的表情 25 字节：没到 40 个字，文件名的字节先超了
                                       (String(repeating: "👨‍👩‍👧‍👦", count: 9), "名字最多 \(API.maxName) 个字")]
        for (name, message) in bad {
            let reply = try await post(agent, API.styles, ["name": .string(name)])
            #expect(reply.status == 400 && reply.body["error"].string == message, "\(name)")
        }
        #expect(desk.opened.count == 4, "不合规、重名的不打开")
    }

    @Test("导入：拷一份进来、原文件不动，名字照文件名，重名的加「 2」，回话说导进来叫什么；不是 md、找不到、太大、不是 UTF-8 的说清")
    func importing() async throws {
        let agent = try await TestAgent.start()
        defer { agent.stop() }
        let outside = TestTemp.root.appending(path: "下载-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: outside, withIntermediateDirectories: true)
        let design = outside.appending(path: "design.md")
        try Data("# Linear — Style Reference\n> calm and precise\n".utf8).write(to: design)

        let first = try await post(agent, API.importing, ["path": .string(design.path)])
        #expect(first.status == 200 && first.body["imported"].string == "design")
        #expect(first.body["styles"] == .array([.object(["name": .string("design"), "summary": .string("calm and precise")])]))
        #expect(try Data(contentsOf: agent.library.appending(path: "排版样式/design.md")) == Data(contentsOf: design))
        #expect(FileManager.default.fileExists(atPath: design.path), "防：导入把用户的原文件挪走了")
        #expect(try await post(agent, API.importing, ["path": .string(design.path)]).body["imported"].string == "design 2", "防：重名的盖掉原来那份")
        #expect(try await agent.get(API.styles).body["imported"] == .null, "只有导入的回话写 imported")

        let notes = outside.appending(path: "notes.txt"), big = outside.appending(path: "big.md"), binary = outside.appending(path: "binary.md")
        try Data("说明".utf8).write(to: notes)
        try Data(repeating: 0x61, count: API.maxBytes + 1).write(to: big)
        try Data([0xFF, 0xFE, 0x00, 0x41]).write(to: binary)
        let refused: [(String, Int, String)] = [("design.md", 400, "path 要写完整的路径"), (notes.path, 400, "只能导入 md 文件，「notes.txt」不是"),
                                                (outside.appending(path: "没有.md").path, 404, "找不到「没有.md」，可能挪走或删掉了"),
                                                (big.path, 400, "「big.md」超过 1 MB，不像一份排版样式"), (binary.path, 400, "「binary.md」不是 UTF-8 编码的文字，打不开")]
        for (path, status, message) in refused {
            let reply = try await post(agent, API.importing, ["path": .string(path)])
            #expect(reply.status == status && reply.body["error"].string == message, "\(path)")
        }
        #expect(try await agent.get(API.styles).body["styles"].array?.count == 2, "拒收的一份也没进来")
    }

    @Test("设默认、改名、打开、删除：默认的改了名照样是默认，删了当没设；只改大小写也改得了；删除交给废纸篓，扔不进去的说清、文件还在")
    func manage() async throws {
        let desk = FakeFinder()
        let agent = try await TestAgent.start(finder: desk.actions)
        defer { agent.stop() }
        for name in ["简洁", "杂志感", "clean"] { _ = try await post(agent, API.styles, ["name": .string(name)]) }
        #expect(try await post(agent, API.makeDefault, ["name": .string("简洁")]).body["default_style"].string == "简洁")

        let renamed = try await post(agent, API.rename, ["name": .string("简洁"), "to": .string("清爽")])
        #expect(renamed.body["default_style"].string == "清爽", "防：默认的改了名就没了默认")
        #expect(!FileManager.default.fileExists(atPath: agent.library.appending(path: "排版样式/简洁.md").path))
        #expect(try await post(agent, API.rename, ["name": .string("清爽"), "to": .string("杂志感")]).status == 409)
        #expect(try await post(agent, API.rename, ["name": .string("没有"), "to": .string("有")]).status == 404)
        #expect(try await post(agent, API.rename, ["name": .string("clean"), "to": .string("Clean")]).status == 200)
        let names = try FileManager.default.contentsOfDirectory(atPath: agent.library.appending(path: "排版样式").path).sorted()
        #expect(names.contains("Clean.md") && !names.contains("clean.md"), "防：只改大小写说已经有了，改不了：\(names)")

        #expect(try await post(agent, API.open, ["name": .string("杂志感")]).status == 200)
        #expect(desk.opened.last == "杂志感.md")
        _ = try await post(agent, API.makeDefault, ["name": .string("杂志感")])
        desk.trashFails = true
        let stuck = try await post(agent, API.remove, ["name": .string("杂志感")])
        #expect(stuck.status == 500 && stuck.body["error"].string?.hasPrefix("「杂志感」放不进废纸篓：") == true)
        #expect(try await agent.get(API.styles).body["default_style"].string == "杂志感", "扔不进去的照旧在、照旧是默认")
        desk.trashFails = false
        let removed = try await post(agent, API.remove, ["name": .string("杂志感")])
        #expect(desk.trashed == ["杂志感.md"] && removed.body["default_style"] == .null)
        // 中文名和英文名谁先谁后跟着这台 Mac 的语言走，这里只看剩下哪几份
        #expect(Set(removed.body["styles"].array?.compactMap { $0["name"].string } ?? []) == ["Clean", "清爽"])

        _ = try await post(agent, API.makeDefault, ["name": .string("清爽")])
        try FileManager.default.removeItem(at: agent.library.appending(path: "排版样式/清爽.md"))
        #expect(try await agent.get(API.styles).body["default_style"] == .null, "防：在访达里删掉了默认那份，还说它是默认")
        #expect(try await post(agent, API.styles, ["name": .string("清爽")]).body["default_style"] == .null, "防：再建一份同名的，它又悄悄成了默认")
        _ = try await post(agent, API.makeDefault, ["name": .string("Clean")])
        #expect(try await post(agent, API.makeDefault, ["name": .null]).body["default_style"] == .null)
        #expect(try await post(agent, API.makeDefault, ["name": .string("没有")]).status == 404)
    }

    @Test("每回现看文件夹：编辑器里改了说明、访达里加了一份，下回列出来就是新的；藏起来的、文件夹、不是 md 的不算；整个文件夹删了照样建得出")
    func readsFolderEachTime() async throws {
        let agent = try await TestAgent.start()
        defer { agent.stop() }
        let folder = agent.library.appending(path: "排版样式")
        try Data("适合长文\n".utf8).write(to: folder.appending(path: "长文.md"))
        try Data("藏".utf8).write(to: folder.appending(path: ".藏.md"))
        try Data("文字".utf8).write(to: folder.appending(path: "笔记.txt"))
        try FileManager.default.createDirectory(at: folder.appending(path: "旧的.md"), withIntermediateDirectories: true)
        #expect(try await agent.get(API.styles).body["styles"] == .array([.object(["name": .string("长文"), "summary": .string("适合长文")])]))
        try Data("改成适合手机看\n".utf8).write(to: folder.appending(path: "长文.md"))
        #expect(try await agent.get(API.styles).body["styles"].array?.first?["summary"].string == "改成适合手机看")

        try FileManager.default.removeItem(at: folder)
        #expect(try await agent.get(API.styles).body["styles"] == .array([]))
        #expect(try await post(agent, API.styles, ["name": .string("新的")]).status == 200)
    }

    @Test("开头那句说明：标题、YAML 头、代码块、表格、图片、分隔线跳过；YAML 头写了 description 用它；去掉引用号、列表号、加粗记号；太长的截掉")
    func summaries() {
        #expect(StyleSummary.of(StyleTemplate.text) == "一句话说这种样式读起来是什么感觉（设置里的列表显示这一句，改成你自己的）。")
        #expect(StyleSummary.of("# 标题\n\n> 安静、克制\n正文") == "安静、克制")
        #expect(StyleSummary.of("---\nname: 杂志\ndescription: \"给长文用的\"\n---\n# 杂志\n别的") == "给长文用的")
        #expect(StyleSummary.of("---\nname: 杂志\n---\n# 杂志\n留白多") == "留白多")
        #expect(StyleSummary.of("---\ndescription: >\n  多行写的说明\n  第二行\n---\n正文") == "多行写的说明", "防：多行的写法列表里只显示一个「>」")
        #expect(StyleSummary.of("```\n代码\n```\n| a | b |\n---\n![图](a.png)\n<!-- 注 -->\n真正的说明") == "真正的说明")
        #expect(StyleSummary.of("- **适合**长文") == "适合长文")
        #expect(StyleSummary.of("1. 第一条") == "第一条")
        #expect(StyleSummary.of("\u{FEFF}说明\r\n第二行") == "说明")
        let long = String(repeating: "字", count: 100)
        #expect(StyleSummary.of(long) == String(repeating: "字", count: API.maxSummary - 1) + "…")
        #expect(StyleSummary.of("# 只有标题\n") == "")
    }

    @Test("导入的文件名不拒收：开头的「.」去掉，冒号这类换成「-」，太长的截掉，什么都不剩叫「导入的样式」") func importedNames() {
        #expect(StyleName.fromFile(URL(filePath: "/下载/.藏起来.md")) == "藏起来")
        #expect(StyleName.fromFile(URL(filePath: "/下载/杂志:长文.md")) == "杂志-长文")
        #expect(StyleName.fromFile(URL(filePath: "/下载/" + String(repeating: "长", count: 50) + ".md")) == String(repeating: "长", count: API.maxName))
        #expect(StyleName.fromFile(URL(filePath: "/下载/" + String(repeating: "👨‍👩‍👧‍👦", count: 9) + ".md")).utf8.count <= StyleName.maxBytes)
        #expect(StyleName.fromFile(URL(filePath: "/下载/ .md")) == "导入的样式")
    }

    @Test("只给窗口用：带 Origin 的（插件、网页）一律不收") func onlyWindow() async throws {
        let agent = try await TestAgent.start()
        defer { agent.stop() }
        #expect(try await agent.get(API.styles, origin: TestAgent.pluginOrigin).status == 403)
        #expect(try await agent.post(API.styles, .object(["name": .string("偷偷建")])).status == 403)
        #expect(try await post(agent, API.styles, ["name": .string("简洁"), "color": .string("红")]).body["error"].string == "不认识的一项：color")
    }

    @Test("网页发的那几条（样例）照顺序发给一个空的后台都成") func samples() async throws {
        let desk = FakeFinder()
        let agent = try await TestAgent.start(finder: desk.actions)
        defer { agent.stop() }
        let file = URL(filePath: #filePath).deletingLastPathComponent().deletingLastPathComponent().appending(path: "Samples/WindowMessages.json")
        let samples = try JSONValue.parse(Data(contentsOf: file))["webToShell"]
        let design = TestTemp.root.appending(path: "下载-\(UUID().uuidString)/design.md")
        try FileManager.default.createDirectory(at: design.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data("# 样式\n".utf8).write(to: design)
        for name in ["requestTypesetStyles", "createTypesetStyle", "importTypesetStyle", "openTypesetStyle", "renameTypesetStyle",
                     "defaultTypesetStyle", "removeTypesetStyle"] {
            let sample = samples[name]
            let method = try #require(sample["method"].string, "样例里没有 \(name)")
            let body = (sample["body"].string ?? "").replacingOccurrences(of: "/Users/me/Downloads/design.md", with: design.path)
            let reply = try await agent.send(method, try #require(sample["path"].string), body: Data(body.utf8), origin: nil)
            // 防：网页改了正文的写法（字段名、类型），后台不认，样式一直建不上
            #expect(reply.status == 200, "\(name)：\(reply.body)")
        }
        #expect(try await agent.get(API.styles).body["styles"].array?.map { $0["name"].string } == ["design"])
        #expect(desk.opened == ["杂志感.md", "杂志感.md"] && desk.trashed == ["杂志.md"])
    }

    private func post(_ agent: TestAgent, _ path: String, _ body: [String: JSONValue]) async throws -> TestAgent.Reply {
        try await agent.post(path, .object(body), origin: nil)
    }
}
