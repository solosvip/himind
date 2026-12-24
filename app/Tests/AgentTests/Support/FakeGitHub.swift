import Foundation
@testable import Agent

/// 编的 GitHub 项目：字段照插件 平台/GitHub/项目.js 交来的那一份（GitHub这条线第 02 张，GitHubProject 写着），项目、作者、说明书全是编的
enum FakeGitHub {
    static let id = "900100200"
    static let owner = "made-up-author"
    static let name = "tiny-lamp"
    static let url = "https://github.com/made-up-author/tiny-lamp"

    /// 说明书照 GitHub 排出来的样子包一层
    static func readme(_ inner: String) -> String {
        "<article xmlns=\"http://www.w3.org/1999/xhtml\" class=\"markdown-body entry-content container-lg\" itemprop=\"text\">\(inner)</article>"
    }

    /// 一份什么都有的说明书：小标题旁边的链接记号、中转过的徽章、仓库里的截图、相对链接、页内跳转、代码块和复制按钮、表格、折叠的一段、勾选清单、视频
    static let fullReadme = readme("""
        <div class="markdown-heading" dir="auto"><h1 tabindex="-1" class="heading-element">小台灯</h1>\
        <a id="user-content-小台灯" class="anchor" aria-label="Permalink: 小台灯" href="#小台灯"><svg class="octicon"><path d="m7 3"/></svg></a></div>
        <p dir="auto"><a href="https://ci.example.com/run">\
        <img src="https://camo.example.com/aa11" alt="build" data-canonical-src="https://img.shields.io/badge/build-passing.svg"/></a></p>
        <p dir="auto"><a target="_blank" href="/made-up-author/tiny-lamp/blob/main/docs/shot.png">\
        <img src="/made-up-author/tiny-lamp/raw/main/docs/shot.png" alt="截图"/></a></p>
        <p dir="auto">先看<a href="/made-up-author/tiny-lamp/blob/main/docs/guide.md">用法</a>，再跳到<a href="#怎么装">怎么装</a>。</p>
        <h2>怎么装</h2>
        <div class="highlight highlight-source-shell"><pre>brew install tiny-lamp
        tiny-lamp on</pre><div class="zeroclipboard-container">\
        <clipboard-copy aria-label="Copy" value="brew install tiny-lamp"><svg><path d="M0 6.75"/></svg></clipboard-copy></div></div>
        <markdown-accessiblity-table><table><thead><tr><th>命令</th><th>做什么</th></tr></thead>\
        <tbody><tr><td><code>on</code></td><td>开灯</td></tr></tbody></table></markdown-accessiblity-table>
        <details><summary>还有几句</summary><p>折起来的一段话。</p></details>
        <ul class="contains-task-list"><li class="task-list-item"><input type="checkbox" checked="checked" disabled="disabled"/> 能开</li>\
        <li class="task-list-item"><input type="checkbox" disabled="disabled"/> 能调亮</li></ul>
        <video src="https://github.com/user-attachments/assets/0001" controls="controls"></video>
        """)

    static func project(owner: String = owner, name: String = name, id: String = id, readme: String = fullReadme,
                        extra: [String: JSONValue] = [:], without: [String] = []) -> JSONValue {
        var raw: [String: JSONValue] = [
            "id": .string(id), "owner": .string(owner), "owner_id": .string("7001"), "name": .string(name),
            "avatar": .string("https://avatars.githubusercontent.com/u/7001?s=60&v=4"), "description": .string("一盏编出来的小台灯，命令行里开关"),
            "website": .string("https://lamp.example.com"), "topics": .array([.string("lamp"), .string("command-line")]),
            "language": .string("Swift"), "license": .string("MIT"), "stars": .int(1234), "forks": .int(56), "archived": .bool(false), "fork": .bool(false),
            "cover": .string("https://repository-images.example.com/7001/cover"), "readme": .string(readme),
        ]
        raw.merge(extra) { $1 }
        for key in without { raw[key] = nil }
        return .object(raw)
    }

    static func collect(_ action: String = "save", id: String = id, kind: String = "project", raw: JSONValue = project()) -> JSONValue {
        let url = "https://github.com/\(raw["owner"].string ?? "")/\(raw["name"].string ?? "")"
        return .object([
            "version": .int(2), "source": .string("github"), "action": .string(action), "page_url": .string(url),
            "root": .object(["kind": .string(kind), "id": .string(id), "url": .string(url)]),
            "raw": raw, "captured_at": .string("2026-12-21T12:00:00.000Z"),
        ])
    }
}
