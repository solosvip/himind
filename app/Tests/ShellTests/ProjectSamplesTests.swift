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
                                         introState: .init(phase: .failed, problem: "密钥不对"))
        let readme = "# 小台灯\n\n先看[怎么装](#怎么装)。\n\n## 怎么装\n\n开灯。\n"
        #expect(try written(SavedArticle.Reply(original: false, trial: false, text: readme, project: facts)) == json(sample("savedProject")))
        let bare = SavedArticle.Project(topics: [], website: nil, license: nil, archived: false)
        #expect(try written(bare) == json(["topics": [String](), "archived": false] as [String: Any]))
    }
}
