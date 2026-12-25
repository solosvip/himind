import Foundation
@testable import Agent

/// 本机的假 GitHub 网站（GitHub这条线第 05 张）：没登录时看到的项目主页，和页面打开以后另外要的右边那一栏（/_sidebar）。
/// 主页照真的样子写：页头的编号、夹在页面里的一份数据、说明书是没理过的 HTML（图不闭合）。项目、作者、说明书全是编的，绝不连真的 GitHub。
final class FakeGitHubSite: @unchecked Sendable {
    private let lock = NSLock()
    private var pages: [String: String] = [:]
    private var languages: [String: String] = [:]
    /// 接着几回照这个回：排在前面的先用掉
    private var next: [Response] = []
    private var moves: [String: String] = [:]
    private var paths: [String] = []
    private var broken = false
    private var server: HTTPServer?
    /// 看星标的接口和网页（第 07 张）
    let stars = FakeGitHubStars()
    /// 仓库里的文件（第 18 张）
    let files = FakeGitHubFiles()

    static func start() throws -> FakeGitHubSite {
        let fake = FakeGitHubSite()
        let server = try HTTPServer(port: 0, maxBodyBytes: 1024) { [fake] request in fake.answer(request) }
        server.start()
        fake.server = server
        return fake
    }

    func stop() { server?.stop() }

    var endpoints: GitHubClient.Endpoints {
        let port = server?.port ?? 0
        return GitHubClient.Endpoints(ask: { [weak self] url in
            // 断网：指到没人听的端口上
            URL(string: "http://127.0.0.1:\(self?.offline == true ? 9 : port)\(url.path)" + (url.query(percentEncoded: true).map { "?" + $0 } ?? ""))!
        })
    }

    /// 问过哪几个地址，照先后
    var asked: [String] { lock.withLock { paths } }
    var offline: Bool {
        get { lock.withLock { broken } }
        set { lock.withLock { broken = newValue } }
    }

    /// 放上一个项目；readme 是 GitHub 排好的那一段 HTML
    func put(_ owner: String, _ name: String, id: Int, readme: String = "<article class=\"markdown-body\"><p>一段说明</p></article>",
             language: String? = "Swift", extra: [String: Any] = [:]) {
        let page = Self.page(owner, name, id: id, readme: readme, language: language, extra: extra)
        lock.withLock {
            pages["/\(owner)/\(name)".lowercased()] = page
            languages["/\(owner)/\(name)/_sidebar".lowercased()] = language
        }
    }

    func remove(_ path: String) { lock.withLock { pages[path.lowercased()] = nil } }
    /// 改名、转让：问旧地址跳到 target
    func move(_ path: String, to target: String) { lock.withLock { moves[path.lowercased()] = target } }
    /// 接下来的几回都这么回
    func reply(_ status: Int, headers: [(String, String)] = [], times: Int = 1) {
        lock.withLock { next += Array(repeating: Response(status: status, headers: headers), count: times) }
    }

    private func answer(_ request: Request) -> Response {
        if let answered = files.answer(request) ?? stars.answer(request) { return answered }
        return lock.withLock {
            paths.append(request.path)
            if !next.isEmpty { return next.removeFirst() }
            let path = request.path.lowercased()
            if let target = moves[path] { return Response(status: 301, headers: [("Location", target)]) }
            if let language = languages[path] {
                let one = "{\"languages\":{\"languages\":[{\"name\":\"\(language)\",\"percentage\":98.2},{\"name\":\"Shell\",\"percentage\":1.8}]}}"
                return Response(status: 200, headers: [("Content-Type", "application/json")], body: Data(one.utf8))
            }
            guard let page = pages[path] else { return Response(status: 404) }
            return Response(status: 200, headers: [("Content-Type", "text/html; charset=utf-8")], body: Data(page.utf8))
        }
    }

    static func page(_ owner: String, _ name: String, id: Int, readme: String, language: String?, extra: [String: Any]) -> String {
        var about: [String: Any] = [
            "ownerLogin": owner, "repoName": name, "description": "一盏编出来的小台灯，命令行里开关", "website": "https://lamp.example.com",
            "topics": [["name": "lamp"], ["name": "command-line"]], "stargazerCount": 1234, "forksCount": 56,
            "sections": ["languages": language != nil],
            "repo": ["ownerId": 7001, "ownerAvatarUrl": "https://avatars.githubusercontent.com/u/7001?s=60&v=4", "isArchived": false, "isFork": false,
                     "license": ["spdxId": "MIT", "name": "MIT License"]] as [String: Any],
        ]
        about.merge(extra) { $1 }
        let files: [[String: Any]] = [["preferredFileType": "readme", "loaded": true, "richText": readme], ["preferredFileType": "license", "loaded": false]]
        let payload: [String: Any] = ["payload": [
            "csrf_tokens": ["/login": ["post": "secret-token-never-stored"]], "sidebarAbout": about,
            "codeViewRepoRoute": ["overview": ["overviewFiles": files]],
        ]]
        // 夹在页面里的数据把 < 写成 \u003c，不会提前把脚本关掉
        let data = String(decoding: try! JSONSerialization.data(withJSONObject: payload), as: UTF8.self).replacingOccurrences(of: "<", with: "\\u003c")
        return """
            <!DOCTYPE html>
            <html lang="en"><head><meta charset="utf-8">
            <meta name="octolytics-dimension-user_id" content="7001" /><meta name="octolytics-dimension-repository_id" content="\(id)" />
            <meta name="octolytics-dimension-repository_nwo" content="\(owner)/\(name)" />
            <meta property="og:image" content="https://repository-images.example.com/\(id)/cover?a=1&amp;b=2" />
            </head><body><script type="application/json" data-target="react-partial.embeddedData">{"props":{}}</script>
            <script type="application/json" data-target="react-app.embeddedData">\(data)</script></body></html>
            """
    }
}
