import Foundation
import Shared
import Testing
@testable import Agent

// 哔哩哔哩的评论（哔哩哔哩这条线第 09 张）：存的时候网页上已经显示出来的，视频、动态、专栏一样。
// 样例是 app/Tests/Samples/BiliCollect.json 的 comments（插件的检查照同一份），内容全是编的。
// 防：回复当成不相干的一条；评论里的图盖掉正文、封面的图；没翻到评论区再存一次把以前的弄丢；一共多少条写成存了多少条；
// 评论里的字混进关键词搜索、拿去归类。
@Suite struct BiliCommentsTests {
    static let sample = BiliCollectTests.samples["comments"]

    /// 样例里的一条，带上这些评论（nil 是没翻到评论区，不写这一格）
    static func request(_ name: String, _ comments: JSONValue?, action: String = "save") -> JSONValue {
        guard case .object(var raw) = BiliCollectTests.samples[name]["raw"] else { return .null }
        raw[BiliComments.key] = comments
        return BiliCollectTests.request(name, ["action": .string(action), "raw": .object(raw)])
    }

    /// 样例里 list 只留前几条
    static func first(_ count: Int, total: Int64) -> JSONValue {
        .object(["total": .int(total), "upper": sample["upper"], "list": .array(Array((sample["list"].array ?? []).prefix(count)))])
    }

    static func note(_ agent: TestAgent) async throws -> NoteAPI.Reply {
        let id = try #require(try agent.rows("SELECT id FROM items").first?[0].integer)
        return try NoteAPI.Reply.decoded(try await agent.get("\(NoteAPI.path)?id=\(id)").data)
    }

    static func contents(_ agent: TestAgent) throws -> String {
        try agent.contents(try #require(try agent.items().first?["folder"]?.text))
    }

    static func section(picture: String, _ other: String) -> String {
        """


        ## 评论

        共 9 条，已保存 5 条。

        - **虚构的木匠（UP 主）** · 置顶 · 2026-11-08 浙江 · 126 赞
          木料尺寸写在第 3 集里 \\[doge\\]
        - **刨花飞舞** · 2026-11-09 上海 · 34 赞
          照着做了一个，榫头紧了半毫米，
          泡了一夜才敲进去。
          ![评论里的图](\(picture))
          - **虚构的木匠（UP 主）** · 2026-11-09 浙江 · 8 赞
            第一次做成这样很好了
          - **半截铅笔** · 2026-11-09 四川
            回复 @刨花飞舞 :紧了好，松了才麻烦
          - （还有 1 条回复，存的时候页面上没展开）
        - **没带工具** · 2026-11-09
          ![评论里的图](\(other))
          - （还有 2 条回复，存的时候页面上没展开）

        """
    }

    @Test("动态的 内容.md：最后一节「评论」，写一共多少、存了多少；置顶、UP 主、地方、赞数都有，没人点赞的不写 0；回复缩一层，没展开的写几条；关键词搜不到评论")
    func written() async throws {
        let agent = try await TestAgent.start(downloadMedia: false)
        defer { agent.stop() }
        #expect(try await agent.post("/v1/collect", Self.request("dynamic", Self.sample)).body["status"].string == "accepted")
        let at = "https://i0.hdslb.com/bfs/new_dyn/fake-reply-", text = try Self.contents(agent)
        #expect(text.hasSuffix("fake-pic-12.jpg)" + Self.section(picture: at + "1.jpg", at + "2.jpg")), "\(text)")
        for (words, count) in [("银河", 1), ("敲进去", 0)] {
            let query = try #require(words.addingPercentEncoding(withAllowedCharacters: .alphanumerics))
            let found = try WindowAPI.decoder.decode(WindowAPI.Page.self, from: try await agent.get("/v1/items?q=\(query)&limit=10").data)
            #expect(found.items.count == count, "\(words)")
        }
    }

    @Test("评论里的图接着正文的图往下编号、标成评论里的，不进列表；照设置「下载媒体」下；评论的字单独算一段，不和正文混")
    func pictures() async throws {
        for ticked in [true, false] {
            let agent = try await TestAgent.start(downloadMedia: false)
            defer { agent.stop() }
            let setting: JSONValue = .object(["enabled": .bool(true), "images": .array(ticked ? [.string("bili")] : []), "videos": .array([])])
            let body = try JSONValue.object(["media_download": setting]).encoded()
            #expect(try await agent.send("PUT", SettingsAPI.settings, body: body, origin: nil).status == 200)
            _ = try await agent.post("/v1/collect", Self.request("dynamic", Self.sample))
            let files = try agent.rows("SELECT name, listed, state FROM files ORDER BY name").map { ($0[0].text ?? "", $0[1].integer ?? 0, $0[2].text ?? "") }
            #expect(files.map(\.0) == ["1.webp", "2.webp", "3.webp", "4.webp"] && files.map(\.1) == [1, 0, 0, 0], "\(files)")
            #expect(files.suffix(2).allSatisfy { ($0.2 != "remote") == ticked }, "\(ticked) \(files)")
        }
        let opus = try BiliOpus(BiliCollectTests.samples["dynamic"]["raw"])
        let made = BiliContents.render(opus, saved: TestAgent.now, timeZone: .gmt, comments: BiliComments(Self.sample))
        #expect(made.files.map(\.comment) == [false, false, true, true])
        let said = made.passages.filter { $0.media == nil && $0.comment }.map(\.text).joined(), body = made.passages.filter { !$0.comment }.map(\.text).joined()
        #expect(said.contains("敲进去") && said.contains("第一次做成这样很好了") && !body.contains("敲进去") && body.contains("银河"), "\(said)｜\(body)")
        #expect(made.passages.filter { $0.media != nil }.map(\.comment) == [false, false, true, true])
    }

    @Test("视频的：评论写在「视频文字」后面，图从封面后面编起，不动存着的那几集；视频详情照旧")
    func video() async throws {
        var details: [MediaDetail.Video] = []
        for comments in [nil, Self.sample] {
            let agent = try await TestAgent.start(downloadMedia: false)
            defer { agent.stop() }
            #expect(try await agent.post("/v1/collect", Self.request("parts", comments)).body["status"].string == "accepted")
            details.append(try await BiliCaptionsTests.detail(agent))
            guard comments != nil else { continue }
            let at = "https://i0.hdslb.com/bfs/new_dyn/fake-reply-", text = try Self.contents(agent)
            #expect(text.hasSuffix("锯的时候慢一点" + Self.section(picture: at + "1.jpg", at + "2.jpg")), "\(text)")
            let files = try agent.rows("SELECT name, kind FROM files ORDER BY name").map { "\($0[0].text ?? "") \($0[1].text ?? "")" }
            #expect(files == ["1.webp image", "2.mp4 video", "2.webp image", "3.webp image"], "\(files)")
        }
        #expect(details[0] == details[1])
    }

    @Test("再存一次：没翻到评论区、一条都没显示出来的留着上一回的；带来了的整份换成这一回的")
    func again() async throws {
        let agent = try await TestAgent.start(downloadMedia: false)
        defer { agent.stop() }
        _ = try await agent.post("/v1/collect", Self.request("dynamic", Self.sample))
        let before = try Self.contents(agent)
        for nothing in [nil, .object(["total": .int(0), "list": .array([])])] as [JSONValue?] {
            #expect(try await agent.post("/v1/collect", Self.request("dynamic", nothing, action: "refresh")).body["status"].string == "updated")
            let total = try await Self.note(agent).total
            #expect(try Self.contents(agent) == before && total == 9, "\(String(describing: nothing))")
        }
        _ = try await agent.post("/v1/collect", Self.request("dynamic", Self.first(1, total: 12), action: "refresh"))
        let text = try Self.contents(agent)
        #expect(text.contains("共 12 条，已保存 1 条。") && !text.contains("刨花飞舞"), "\(text)")
        #expect(try await Self.note(agent).comments.map(\.name) == ["虚构的木匠"])
        #expect(try agent.rows("SELECT name FROM files ORDER BY name").map { $0[0].text } == ["1.webp", "2.webp"], "换掉的那几条评论里的图还登记着")
    }

    @Test("动态、专栏的详情：一共多少条，置顶和 UP 主各标各的；图带宽高和文件名；回复挂在那一条下面，还有几条没存；以前存的没有评论，照旧")
    func detail() async throws {
        for name in ["dynamic", "column"] {
            let agent = try await TestAgent.start(downloadMedia: false)
            defer { agent.stop() }
            _ = try await agent.post("/v1/collect", Self.request(name, nil))
            let plain = try await Self.note(agent)
            #expect(plain.total == nil && plain.comments.isEmpty)
            _ = try await agent.post("/v1/collect", Self.request(name, Self.sample, action: "refresh"))
            let note = try await Self.note(agent)
            // 第一张图一收下就去下，两回之间它下没下会变，只比是哪几张
            #expect(note.total == 9 && note.images.map(\.file) == plain.images.map(\.file) && note.text == plain.text)
            try #require(note.comments.count == 3)
            let (top, second, third) = (note.comments[0], note.comments[1], note.comments[2])
            #expect(top.pinned == true && top.byAuthor && top.time == "2026-11-08 浙江" && top.likes == 126 && top.avatar == nil && top.more == nil)
            #expect(second.pinned == nil && !second.byAuthor && second.more == 1 && second.avatar == "https://i0.hdslb.com/bfs/face/fake-face-11.jpg")
            let picture = try #require(second.images?.first), number = note.images.count + 1
            #expect(picture.src == "https://i0.hdslb.com/bfs/new_dyn/fake-reply-1.jpg" && picture.width == 1200 && picture.height == 1600)
            #expect(picture.file == "\(number).webp" && picture.state == .remote)
            #expect(second.replies?.map(\.name) == ["虚构的木匠", "半截铅笔"] && second.replies?.map(\.byAuthor) == [true, false])
            #expect(second.replies?.map(\.likes) == [8, nil])
            #expect(third.text.isEmpty && third.images?.first?.file == "\(number + 1).webp" && third.more == 2 && third.replies == nil)
        }
    }

    @Test("写得不全的照样读：没有字也没有图的不算一条，没有名字的写「哔哩哔哩用户」，图不在图床上的不要，平台给的总数比存下的还少时照存下的")
    func partial() {
        let words: JSONValue = .object(["content": .object(["message": .string(" 只有字 ")])])
        let picture: JSONValue = .object(["img_src": .string("file:///etc/hosts")])
        let outside: JSONValue = .object(["content": .object(["message": .string("带图"), "pictures": .array([picture])])])
        let empty: JSONValue = .object(["content": .object(["message": .string(" \n ")]), "rcount": .int(3)])
        let read = BiliComments(.object(["total": .int(1), "list": .array([words, outside, empty, .int(3), .null])]))
        #expect(read.list.map(\.text) == ["只有字", "带图"] && read.list.map(\.name) == ["哔哩哔哩用户", "哔哩哔哩用户"])
        #expect(read.total == 2 && read.list.allSatisfy { !$0.byOwner && !$0.pinned && $0.images.isEmpty && $0.time == nil && $0.more == 0 })
        for nothing in [.null, .object([:]), .object(["total": .int(5)]), .string("x")] as [JSONValue] {
            #expect(BiliComments(nothing).list.isEmpty && BiliComments(nothing).markdown(from: 1, timeZone: .gmt).lines.isEmpty)
        }
    }
}
