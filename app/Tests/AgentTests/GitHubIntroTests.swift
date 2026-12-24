import Foundation
import Shared
import Testing
@testable import Agent

// GitHub 项目的中文介绍（GitHub这条线第 06 张起）：存在收藏文件夹里，写进 内容.md，墙上那句话、详情、搜索都用它。
// 防：重新抓取、翻译以后介绍没了；想起来的说法搜不到；早先写的那种少几样，内容.md 里留着空的小标题。
@Suite struct GitHubIntroTests {
    typealias G = FakeGitHub

    static let full = ProjectIntro(
        line: "在终端里开关台灯的小工具", about: "装好以后打一句命令，桌上的台灯就开了。\n几盏灯能分组。",
        abilities: ["一句命令开灯、关灯", "- 几盏灯编成一组"], scenes: ["半夜写代码，不想起身", "离开桌子时一起关掉"],
        usage: .init(forms: ["命令行", "代码库"], selfHost: true, needsKey: false), aliases: ["台灯遥控器", "智能照明"],
        tags: ["智能家居", "命令行工具"], tech: ["Swift", "命令行工具"])

    private func saved(_ raw: JSONValue = G.project(without: ["cover", "avatar"])) async throws -> TestAgent {
        let agent = try await TestAgent.start()
        _ = try await agent.post("/v1/collect", G.collect(raw: raw))
        return agent
    }

    private func home(_ agent: TestAgent) throws -> String { try #require(try agent.items().first?["folder"]?.text) }

    private func row(_ agent: TestAgent, _ query: String = "") async throws -> [WindowAPI.Item] {
        try WindowAPI.decoder.decode(WindowAPI.Page.self, from: try await agent.get("/v1/items?source=github\(query)").data).items
    }

    private func project(_ agent: TestAgent) async throws -> SavedArticle.Project? {
        try WindowAPI.decoder.decode(SavedArticle.Reply.self, from: try await agent.get("\(SavedArticle.path)?id=1").data).project
    }

    @Test("存上：内容.md 里夹在原简介和说明书中间，标签写在开头；墙上那句换成它的一句话；点开带着整份")
    func writes() async throws {
        let agent = try await saved()
        defer { agent.stop() }
        #expect(try await project(agent)?.intro == nil)
        #expect(try await agent.agent.library.saveIntro(Self.full, item: 1))
        let text = try agent.contents(try home(agent))
        let intro = """
            # tiny-lamp

            一盏编出来的小台灯，命令行里开关

            在终端里开关台灯的小工具

            装好以后打一句命令，桌上的台灯就开了。 几盏灯能分组。

            ## 能做什么

            - 一句命令开灯、关灯
            - \\- 几盏灯编成一组

            ## 什么时候用得上

            - 半夜写代码，不想起身
            - 离开桌子时一起关掉

            ## 怎么用上

            - 形式：命令行、代码库
            - 部署：需要自行部署
            - 密钥：不需要

            ## 别人会怎么叫它

            台灯遥控器、智能照明

            ## 说明书

            """
        #expect(text.contains(intro), "\(text)")
        #expect(text.contains("\n标签: \"智能家居、命令行工具、Swift\"\n"), "\(text.prefix(500))")
        #expect(try await row(agent).first?.summary == Self.full.line)
        #expect(try await project(agent)?.intro == Self.full)
        #expect(try await agent.agent.library.projectIntro(item: 1) == Self.full)
    }

    @Test("忘了名字，打别人会怎么叫它、能做什么里的字，搜得到；按意思搜的那一份也带着") func finds() async throws {
        let agent = try await saved()
        defer { agent.stop() }
        for word in ["智能照明", "不想起身", "智能家居"] {
            #expect(try await row(agent, "&q=\(SearchRoutesTests.encoded(word))").isEmpty, "写介绍以前搜不到：\(word)")
        }
        try await agent.agent.library.saveIntro(Self.full, item: 1)
        for word in ["智能照明", "不想起身", "智能家居", "小台灯"] {
            #expect(try await row(agent, "&q=\(SearchRoutesTests.encoded(word))").count == 1, "\(word)")
        }
        let raw = try GitHubProject(GitHubProject.kept(G.project()))
        let contents = try GitHubContents.render(raw, saved: Date(), timeZone: .current, annotations: Annotations(intro: Self.full))
        let first = try #require(contents.passages.first)
        #expect("\(first)".contains("台灯遥控器") && "\(first)".contains(Self.full.line), "\(first)")
    }

    @Test("重新抓取、翻译以后介绍还在，墙上那句还是它，不换成译文") func stays() async throws {
        func raw(_ said: String) -> JSONValue {
            G.project(readme: GitHubDetailTests.english, extra: ["description": .string(said)], without: ["cover", "avatar"])
        }
        let agent = try await saved(raw("A made-up lamp"))
        defer { agent.stop() }
        try await agent.agent.library.saveIntro(Self.full, item: 1)
        _ = try await agent.post("/v1/collect", G.collect("refresh", raw: raw("A better made-up lamp")))
        #expect(try agent.contents(try home(agent)).contains("A better made-up lamp\n\n\(Self.full.line)\n"))
        let main = TranslateAPI.Request(id: 1, part: "main")
        let pieces = try await agent.agent.library.translationPieces(main)
        _ = try await agent.agent.library.saveTranslation(main, Dictionary(pieces.map { ($0.id, "译文：" + $0.text) }) { first, _ in first })
        #expect(try await row(agent).first?.summary == Self.full.line, "刚翻好")
        _ = try await agent.post("/v1/collect", G.collect("refresh", raw: raw("A made-up lamp")))
        let text = try agent.contents(try home(agent))
        #expect(text.contains("## 能做什么") && text.contains("译文：Turn it on."), "\(text)")
        #expect(try await row(agent).first?.summary == Self.full.line)
        #expect(try await project(agent)?.intro == Self.full)
    }

    @Test("少几样的：没有的那一节连小标题都不写；一句话是空的，墙上照旧写原简介；存坏了的当没写过") func bare() async throws {
        let agent = try await saved()
        defer { agent.stop() }
        try await agent.agent.library.saveIntro(ProjectIntro(line: "", about: "桌上的一盏灯", abilities: ["开灯"]), item: 1)
        let text = try agent.contents(try home(agent))
        #expect(text.contains("\n\n桌上的一盏灯\n\n## 能做什么\n\n- 开灯\n\n## 说明书"), "\(text)")
        #expect(!text.contains("标签:") && !text.contains("## 怎么用上") && !text.contains("## 别人会怎么叫它"))
        #expect(try await row(agent).first?.summary == "一盏编出来的小台灯，命令行里开关")
        try Data("{".utf8).write(to: agent.library.appending(path: try home(agent)).appending(path: GitHubIntro.file))
        #expect(try await project(agent)?.intro == nil)
        #expect(try await project(agent)?.license == "MIT", "别的几样照旧")
    }

    @Test("不是 GitHub 的、没有这一条的：什么都不动") func others() async throws {
        let agent = try await TestAgent.start()
        defer { agent.stop() }
        #expect(try await agent.agent.library.saveIntro(Self.full, item: 7) == false)
        _ = try await agent.post("/v1/collect", FakeWeb.collect())
        #expect(try await agent.agent.library.saveIntro(Self.full, item: 1) == false)
        #expect(!FileManager.default.fileExists(atPath: agent.library.appending(path: try home(agent)).appending(path: GitHubIntro.file).path))
    }
}
