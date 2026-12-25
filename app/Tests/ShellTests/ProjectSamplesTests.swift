import Foundation
import Shared
import Testing
@testable import Shell

// GitHub 项目详情（GitHub这条线第 04 张）的消息样例。和 WindowMessageSamplesTests 同一组、同一份样例，单放一个文件（那个文件快 500 行了）。
extension WindowMessageSamplesTests {
    @Test("GitHub 项目存下了什么：后台写出来的和样例一样；没写的几样不写进去") func savedProject() throws {
        let intro = ProjectIntro(line: "在终端里开关台灯的小工具", about: "装好以后打一句命令，桌上的台灯就开了。", abilities: ["一句命令开灯、关灯"],
                                 scenes: ["半夜写代码，不想起身"], usage: .init(forms: ["命令行"], selfHost: false, needsKey: true),
                                 aliases: ["台灯遥控器"], tags: ["智能家居"], tech: ["Swift"])
        let facts = SavedArticle.Project(topics: ["lamp", "command-line"], website: "https://lamp.example.com", license: "MIT", archived: true, intro: intro,
                                         readme: .init(problem: "项目不存在，或已设为私密"),
                                         introState: .init(phase: .failed, problem: "密钥不对"),
                                         draft: .init(line: "在终端里开关台灯的小工具", about: "一句命令开关台灯。", edited: [.line]), covers: Self.covers,
                                         redraw: .init(phase: .failed, problem: "账户余额不足（402）", price: 0.24))
        let readme = "# 小台灯\n\n先看[怎么装](#怎么装)。\n\n## 怎么装\n\n开灯。\n"
        #expect(try written(SavedArticle.Reply(original: false, trial: false, text: readme, project: facts)) == json(sample("savedProject")))
        let bare = SavedArticle.Project(topics: [], website: nil, license: nil, archived: false)
        #expect(try written(bare) == json(["topics": [String](), "archived": false, "covers": [String]()] as [String: Any]))
    }

    static let covers: [ProjectCoverAPI.Choice] = [
        .init(name: "original", kind: .original, src: "https://covers.example.com/lamp.png"),
        .init(name: "HiGitHub", kind: .moved, src: ListImage.cover(item: 7, name: "HiGitHub")?.string),
        .init(name: "own-1795058400", kind: .own, at: Date(timeIntervalSince1970: 1_795_058_400), current: true,
              src: ListImage.cover(item: 7, name: "own-1795058400")?.string),
    ]

    @Test("给项目换封面（第 09 张）：网页选文件、放进一张、换成哪一张，外框读得懂、转得过去") func projectCovers() throws {
        typealias API = ProjectCoverAPI
        #expect(BridgeMessage.parse(try sample("webToShell", "pickCover")) == .pick(id: 978, what: .coverImage))
        #expect(!BridgeMessage.Pick.coverImage.isFolder)
        let sent: [(String, Int, String, String)] = [
            ("addCover", 979, API.add, #"{"id":7,"path":"/Users/someone/Pictures/lamp.png"}"#), ("useCover", 980, API.use, #"{"id":7,"name":"original"}"#),
        ]
        for (name, id, path, body) in sent {
            #expect(BridgeMessage.parse(try sample("webToShell", name)) == .request(id: id, method: "POST", path: path, body: body), "\(name)")
        }
        #expect(try WindowAPI.decoder.decode(API.Add.self, from: Data(sent[0].3.utf8)) == .init(id: 7, path: "/Users/someone/Pictures/lamp.png"))
        #expect(try WindowAPI.decoder.decode(API.Use.self, from: Data(sent[1].3.utf8)) == .init(id: 7, name: "original"))
    }

    @Test("相近的项目（第 10 张）：网页发的外框读得懂、转得过去；回话和按编号要几条（lookup）是同一种") func relatedProjects() throws {
        #expect(BridgeMessage.parse(try sample("webToShell", "requestRelated")) == .request(id: 988, method: "GET", path: RelatedAPI.path + "?id=7", body: nil))
        #expect(WindowAPI.forwarded.contains(RelatedAPI.path), "防：后台加了路，外框没放行")
    }

    @Test("重做封面（第 09 张）：画到哪了、哪几个在画、提示词，后台写出来的和样例一样；网页发的外框读得懂、转得过去") func coverRedraws() throws {
        typealias API = ProjectCoverAPI
        let since = Date(timeIntervalSince1970: 1_795_058_400)
        #expect(try written(API.Redraw(phase: .drawing, since: since, price: 0.24)) == json(sample("coverRedraw")))
        let kept = API.Redraw(phase: .failed, problem: "等待 20 分钟后仍未收到图片", price: 0.24, kept: true)
        #expect(try written(kept) == json(sample("coverRedrawKept")))
        let redraws = API.Redraws(drawing: [.init(id: 7, name: "made-up-author/tiny-lamp"), .init(id: 9, name: "made-up-author/wall-clock", waiting: true)],
                                  failed: [.init(id: 8, name: "made-up-author/desk-fan", problem: "密钥不对")])
        #expect(try written(redraws) == json(sample("coverRedraws")))
        #expect(try written(API.Quote(count: 12, kept: 2, going: 1, price: 0.24, parallel: 4)) == json(sample("coverQuote")))
        #expect(try written(API.Prompt(text: "给 {项目名} 画一张封面：{项目介绍}", standard: false)) == json(sample("coverPrompt")))
        let sent: [(String, Int, String, String, String?)] = [
            ("drawCover", 983, "POST", API.draw, #"{"id":7}"#), ("dismissCover", 984, "POST", API.dismiss, #"{"id":7}"#),
            ("drawCovers", 1002, "POST", API.batch, #"{"ids":[7,8],"order":true}"#), ("cancelCovers", 1003, "POST", API.cancel, "{}"),
            ("requestCoverRedraws", 985, "GET", API.redraws, nil), ("requestCoverPrompt", 986, "GET", API.prompt, nil),
            ("editCoverPrompt", 987, "POST", API.prompt, #"{"text":"给 {项目名} 画一张封面：{项目介绍}"}"#),
        ]
        for (name, id, method, path, body) in sent {
            #expect(BridgeMessage.parse(try sample("webToShell", name)) == .request(id: id, method: method, path: path, body: body), "\(name)")
        }
        #expect(API.paths == Set(sent.map(\.3)).union([API.use, API.add]) && API.paths.isSubset(of: WindowAPI.forwarded), "防：后台加了路，外框没放行")
    }
}
