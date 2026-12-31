import Foundation
import Shared
import Testing
@testable import Agent

/// 写报告（助手第 06 张）：模型是假的，照写好的回；读原文、核对、存进库、另存 MD 都是真走一遍。内容全是编的。
/// 防：编的话留在报告里、原文和整份报告塞进聊天、停下就什么都没了、收藏删了报告打不开、标了不给 AI 看的漏出去。
@Suite struct AssistantReportTests {
    typealias Desk = AssistantDesk
    typealias API = AssistantAPI

    private static let deep = "阳台种番茄，土要十五厘米深，浇水三天一回。侧芽长到五厘米就掰掉。"
    private static let daily = "种番茄我从来不掰侧芽，掰了反而少结果。浇水要每天一回。"
    private static let order = #"我把这几条写成一份。{"do":[{"report":"番茄怎么种","use":["x/9601","x/9602","x/9603","x/404"]}]}"#
    /// 第三段是编的原话，第四段的数原文里没有，第五段没写出处
    private static let draft = """
        # 番茄怎么种
        浇水两种说法都有：一位说三天一回[[x/9601|浇水三天一回]]，一位说每天一回[[x/9602|浇水要每天一回]]。

        ## 怎么种
        1. 土要 15 厘米深[[x/9601|土要十五厘米深]]。
        [图 x/9603 图1] 搭好的架子
        [图 x/9603 图7] 没有这一张
        2. 每株施肥八百克[[x/9601|每株施肥八百克]]。
        3. 种下去 70 天能收[[x/9601|阳台种番茄]]。

        多晒太阳长得就快，这是谁都知道的。

        | | 甲 | 乙 |
        | --- | --- | --- |
        | 掰侧芽 | 五厘米就掰[[x/9601|侧芽长到五厘米就掰掉]] | 不掰[[x/9602|从来不掰侧芽]] |

        ## 没弄清的
        一株能结多少个，这几条都没有写。
        """

    /// 开着的后台，里面三条收藏：两条说法相反的，一条带一张没下载的图和一段视频
    private func desk(_ model: Desk.Listener, limits: Assistant.Limits = .init()) async throws -> Desk {
        let desk = try await Desk.start(model, limits: limits), library = desk.agent.agent.library
        for (id, text) in [("9601", Self.deep), ("9602", Self.daily)] { _ = try await KnowledgeLibraryTests.keep(library, id, text) }
        let pictures = ListFixtures.tweet("9603", media: [
            ListFixtures.photo("https://pbs.twimg.com/media/frame.jpg", width: 1200, height: 800),
            ListFixtures.video(poster: "https://pbs.twimg.com/media/cover.jpg", variants: [("https://video.twimg.com/vid/1280x720/grow.mp4", 2_000_000)]),
        ])
        _ = try await library.collect(try FakeTweets.capture(FakeTweets.collect("save", root: "9603", [pictures])))
        return desk
    }

    private func report(_ desk: Desk, _ id: Int64 = 1) async throws -> ReportAPI.Report {
        try Desk.read(try await desk.agent.get("\(ReportAPI.one)?id=\(id)"))
    }

    private func reports(_ desk: Desk) async throws -> [ReportAPI.Summary] {
        try Desk.read(try await desk.agent.get(ReportAPI.list), ReportAPI.List.self).reports
    }

    @Test("写成一份：编的三句一句都不留，相反的两边都在；聊天里只有一句话和开头那段，原文不进聊天；开得了会话的、开不了的都一样")
    func writes() async throws {
        for talks in [false, true] {
            let model = Desk.Listener("甲", talks: talks)
            let desk = try await desk(model)
            defer { desk.agent.stop() }
            model.plays(Self.order, Self.draft, "【1】去掉\n【2】种下去 70 天就能收了[[x/9601|阳台种番茄]]。")
            let line = try await desk.say("番茄怎么种，我存过的都怎么说")
            #expect(line.state == .done && line.answer == "写好了，用了 3 条。[[r1]]\n\n浇水两种说法都有：一位说三天一回，一位说每天一回。", "\(line)")
            #expect(line.refs == [.init(key: "r1", kind: .report, title: "番茄怎么种", id: 1)], "\(line.refs)")

            let page = try await report(desk)
            #expect(page.title == "番茄怎么种" && page.asked == "番茄怎么种，我存过的都怎么说")
            #expect(page.state == .done && page.checking == nil && page.problem == nil)
            #expect(page.blocks.map(\.kind) == [.text, .heading, .list, .table, .heading, .text], "\(page.blocks)")
            #expect(page.blocks[2].items?.map(\.text) == ["土要 15 厘米深[[x/9601|土要十五厘米深]]。"], "防：编的那几句留下来了：\(page.blocks[2])")
            #expect(page.blocks[3].rows == [["掰侧芽", "五厘米就掰[[x/9601|侧芽长到五厘米就掰掉]]", "不掰[[x/9602|从来不掰侧芽]]"]])
            let photo = "https://pbs.twimg.com/media/frame.jpg?name=orig"
            #expect(page.blocks[2].items?[0].figures == [.init(key: "x/9603", n: 1, text: "搭好的架子", film: false, src: photo)],
                    "没下载的图照原网站的地址画；没有的那张不摆：\(page.blocks[2])")
            #expect(page.sources.map(\.key) == ["x/9601", "x/9602", "x/9603"])
            #expect(page.sources.allSatisfy { $0.item != nil && $0.gone == nil && $0.group == .item })

            let sent = talks ? model.opened.dropFirst().first.map { [$0.rules] + $0.said } : model.asked.dropFirst().first.map { $0.map(\.content) }
            let given = try #require(sent)
            #expect(given[0] == ReportScript.rules && given[1].contains("要写的报告：番茄怎么种"))
            #expect(given[1].contains("# 编号 x/9602") && given[1].contains(Self.daily))
            #expect(!given[1].contains("x/404"), "读不到的那条不提")
            if talks { #expect(model.opened.count == 2 && !model.opened[0].isOpen && !model.opened[1].isOpen, "防：开着的程序没关") }
            let redo = try #require(talks ? model.opened[1].said.last : model.asked.last?.last?.content)
            #expect(redo.contains("【1】每株施肥八百克") && redo.contains("【2】种下去 70 天") && redo.contains("【3】多晒太阳") && !redo.contains("【4】"), "\(redo)")

            let rounds = try desk.agent.rows("SELECT line_id, did FROM assistant_rounds ORDER BY id")
            #expect(rounds.count == 3 && rounds.allSatisfy { $0[0] == .integer(line.id) } && rounds[1][1].text?.contains("write") == true, "\(rounds)")

            // 接着说：它知道是哪份、用了哪几条，原文和整份报告不再带
            model.plays(#"{"do":[{"read":"r1"}]}"#, "好")
            #expect(try await desk.say("报告里那条说每天浇的，再说细一点").answer == "好")
            let next = talks ? model.opened[2].said : model.asked.suffix(2).map { $0.map(\.content).joined(separator: "\n") }
            #expect(next[0].contains("写好了，用了 3 条。[[r1]]") && next[0].contains("〔答这句时看过：x/9601《"), "\(next[0])")
            #expect(!next[0].contains(Self.deep) || next[0].contains("<资料"), "\(next[0])")
            #expect(next[1].contains("# 报告：番茄怎么种") && next[1].contains("掰侧芽 | 五厘米就掰"), "\(next[1])")
        }
    }

    @Test("没多找就要写的，himind 拿题目再找一遍，问它漏了哪几条，答成什么样都接着写；自己找过的不再问") func widens() async throws {
        let model = Desk.Listener("甲")
        let desk = try await desk(model)
        defer { desk.agent.stop() }
        let narrow = #"{"do":[{"report":"番茄 浇水","use":["x/9601"]}]}"#, body = "三天一回[[x/9601|浇水三天一回]]。每天一回[[x/9602|浇水要每天一回]]。"
        model.plays(narrow, "还漏了 x/9602，说法相反；x/96021 不是。", body)
        #expect(try await desk.say("番茄怎么种，写成报告").answer.hasPrefix("写好了，用了 2 条。"))
        let told = try #require(model.asked.dropFirst().first?.last?.content), given = try #require(model.asked.last?.last?.content)
        #expect(told.contains("# 拿「番茄 浇水」又找了一遍") && told.contains("你还没挑的有：x/9602"), "\(told)")
        #expect(given.contains("# 编号 x/9601") && given.contains("# 编号 x/9602"), "\(given)")
        model.plays(narrow, "没有", body)
        #expect(try await desk.say("只照第一条再写一份").answer.hasPrefix("写好了，用了 1 条。"), "没给它的那条，引了也不留")
        let before = model.asked.count
        model.plays(#"{"do":[{"search":"番茄"}]}"#, narrow, body)
        #expect(try await desk.say("再写一份").answer.hasPrefix("写好了，用了 1 条。"))
        #expect(!model.asked[before...].joined().contains { $0.content.contains("你还没挑的有") })
    }

    @Test("另存一份 MD：出处是脚注，图照地址连过去；移到废纸篓连文件一起删，放回来又有；收藏删了写明是哪一条，标了不给 AI 看的只有助手看不到")
    func keeps() async throws {
        let model = Desk.Listener("甲")
        let desk = try await desk(model)
        defer { desk.agent.stop() }
        let library = desk.agent.agent.library, folder = desk.agent.library.appending(path: "报告")
        #expect(!FileManager.default.fileExists(atPath: folder.path), "没写过报告的，不多一个空文件夹")
        model.plays(Self.order, Self.draft, "【1】去掉")
        try await desk.say("番茄怎么种")
        func files() -> [String] { (try? FileManager.default.contentsOfDirectory(atPath: folder.path)) ?? [] }
        #expect(files() == ["2026-11-10 番茄怎么种.md"], "\(files())")
        let page = try String(contentsOf: folder.appending(path: files()[0]), encoding: .utf8)
        #expect(page.contains("# 番茄怎么种\n") && page.contains("一位说三天一回[^1]，一位说每天一回[^2]。") && !page.contains("[["), "\(page)")
        #expect(page.contains("![](<https://pbs.twimg.com/media/frame.jpg?name=orig>)\n   搭好的架子"), "\(page)")
        #expect(page.contains("[^1]: ") && page.contains("「浇水三天一回」 <https://x.com/"), "\(page)")

        let listed = try await reports(desk)
        #expect(listed.map(\.title) == ["番茄怎么种"] && listed[0].used == 3, "\(listed)")
        #expect(listed[0].lead == "浇水两种说法都有：一位说三天一回，一位说每天一回。", "防：名单里露出 [[…]] 这种记号：\(listed)")
        #expect(try await desk.post(ReportAPI.remove, ["id": .int(1)]).status == 200)
        #expect(files().isEmpty)
        let shelf = try Desk.read(try await desk.agent.get(ReportAPI.list), ReportAPI.List.self)
        #expect(shelf.reports.isEmpty && shelf.trashed == listed, "废纸篓里列着它，写的字一样：\(shelf)")
        #expect(try await desk.agent.get("\(ReportAPI.one)?id=1").status == 404)
        #expect(try await desk.lines()[0].refs.isEmpty, "删了的，聊天里不再指着它")
        #expect(try await desk.post(ReportAPI.remove, ["id": .int(1)]).status == 404)
        #expect(try await desk.post(ReportAPI.restore, ["id": .int(1)]).status == 200)
        #expect(files() == ["2026-11-10 番茄怎么种.md"])

        let ids = try await report(desk).sources.compactMap(\.id)
        _ = try await library.trash(.init(ids: [ids[1]], trashed: true))
        _ = try await library.mark(.init(ids: [ids[0]], withheld: true))
        let sources = try await report(desk).sources
        #expect(sources[1].gone == true && sources[1].item == nil && sources[1].title.hasPrefix("种番茄我从来不掰侧芽"), "\(sources[1])")
        #expect(sources[0].gone == nil && sources[0].item?.id == ids[0], "用户自己看，照样在")
        let told = try await library.reportForReader(1)
        #expect(!told.contains("9601") && !told.contains("9602") && !told.contains("每天一回") && told.contains("没弄清的"), "\(told)")
    }

    @Test("改名：题目、聊天里指着它的、另存的 MD 都跟着换，不重名；空的、太长的、废纸篓里的不收。彻底删除只删废纸篓里的，不动的一直留着")
    func renames() async throws {
        let model = Desk.Listener("甲"), desk = try await desk(model)
        defer { desk.agent.stop() }
        let folder = desk.agent.library.appending(path: "报告")
        func files() -> [String] { ((try? FileManager.default.contentsOfDirectory(atPath: folder.path)) ?? []).sorted() }
        func rename(_ id: Int64, _ title: String) async throws -> Int {
            try await desk.post(ReportAPI.rename, ["id": .int(id), "title": .string(title)]).status
        }
        for _ in 0..<2 {
            model.plays(Self.order, Self.draft, "【1】去掉")
            try await desk.say("番茄怎么种")
        }
        #expect(files() == ["2026-11-10 番茄怎么种 2.md", "2026-11-10 番茄怎么种.md"])
        #expect(try await rename(1, "  阳台上的\n番茄 ") == 200)
        #expect(try await reports(desk).map(\.title) == ["番茄怎么种", "阳台上的 番茄"], "防：换行、多的空格留在题目里")
        #expect(try await desk.lines()[0].refs.map(\.title) == ["阳台上的 番茄"])
        #expect(files() == ["2026-11-10 番茄怎么种 2.md", "2026-11-10 阳台上的 番茄.md"], "\(files())")
        let page = try String(contentsOf: folder.appending(path: "2026-11-10 阳台上的 番茄.md"), encoding: .utf8)
        #expect(page.contains("# 阳台上的 番茄\n") && page.contains("[^1]: "), "\(page)")
        // 两份改成同一个名字：文件各是各的；大小写、符号这种在文件名里看不出来的，文件名不动
        #expect(try await rename(2, "阳台上的 番茄") == 200)
        #expect(try await rename(2, "阳台上的 番茄?") == 200)
        #expect(files() == ["2026-11-10 阳台上的 番茄 2.md", "2026-11-10 阳台上的 番茄.md"], "\(files())")
        // 那份被删掉了的，照新名字另写一份
        try FileManager.default.removeItem(at: folder.appending(path: files()[0]))
        #expect(try await rename(2, "掰侧芽") == 200)
        #expect(files() == ["2026-11-10 掰侧芽.md", "2026-11-10 阳台上的 番茄.md"], "\(files())")

        #expect(try await rename(1, " \n ") == 400)
        #expect(try await rename(1, String(repeating: "长", count: ReportAPI.maxTitle + 1)) == 400)
        #expect(try await rename(9, "没有这一份") == 404)
        #expect(try await desk.post(ReportAPI.remove, ["id": .int(1)]).status == 200)
        #expect(try await rename(1, "在废纸篓里") == 404)

        desk.clock.advance(days: 60)
        model.plays(Self.order, Self.draft, "【1】去掉")
        try await desk.say("番茄怎么种")
        #expect(try await desk.post(ReportAPI.purge, ["ids": .array([.int(2)])]).status == 200)
        let kept = try Desk.read(try await desk.agent.get(ReportAPI.list), ReportAPI.List.self)
        #expect(kept.reports.map(\.id) == [3, 2] && kept.trashed.map(\.id) == [1], "防：放久了自己没了；不在废纸篓里的也删：\(kept)")
        #expect(try await desk.post(ReportAPI.purge, ["ids": .array([.int(1)])]).status == 200)
        #expect(try await desk.post(ReportAPI.restore, ["id": .int(1)]).status == 404)
        #expect(try Desk.read(try await desk.agent.get(ReportAPI.list), ReportAPI.List.self).trashed.isEmpty)
    }

    @Test("正写着就看得到写到哪了；停下的留着写好的部分，编的照样拿掉；一个字没写就停的不列出来") func stops() async throws {
        let model = Desk.Listener("甲")
        let desk = try await desk(model)
        defer { desk.agent.stop() }
        // 第二问写到第 3 步一半就停住，等人来停
        let half = try #require(Self.draft.range(of: " 70 天").map { String(Self.draft[..<$0.lowerBound]) })
        model.writes = { $0.contains("要写的报告") ? half : nil }
        model.plays(Self.order)
        let line = try await desk.begin("番茄怎么种")
        let writing = try await desk.until(line.id) { $0.doing?.kind == .write }
        #expect(writing.doing == .init(kind: .write, what: "番茄怎么种", report: 1) && writing.answer.isEmpty, "\(writing)")
        var page = try await report(desk)
        for _ in Patience() {
            if page.blocks.count == 3 { break }
            try await Task.sleep(for: .milliseconds(10))
            page = try await report(desk)
        }
        #expect(page.state == .writing && page.blocks.map(\.kind) == [.text, .heading, .list] && page.sources.count == 3, "\(page)")
        #expect(page.blocks.last?.items?.count == 2, "没写完的那一步先不给看：\(page.blocks)")
        #expect(try await desk.post(ReportAPI.remove, ["id": .int(1)]).status == 409)
        let listed = try await reports(desk)
        #expect(listed.map(\.state) == [.writing] && listed[0].lead == nil, "\(listed)")
        _ = try await desk.post(API.stop)
        let stopped = try await desk.line(line.id), kept = try await report(desk)
        #expect(stopped.state == .stopped && stopped.answer == "报告没有写完，写好的部分已保存。[[r1]]", "\(stopped)")
        #expect(kept.state == .stopped && kept.problem == nil && kept.blocks.map(\.kind) == [.text, .heading, .list], "\(kept)")
        #expect(kept.blocks.last?.items?.map(\.text) == ["土要 15 厘米深[[x/9601|土要十五厘米深]]。"], "写好的几步留着，编的那一步去掉：\(kept.blocks)")

        model.writes = { $0.contains("要写的报告") ? "" : nil }
        model.plays(Self.order)
        let again = try await desk.begin("番茄怎么种")
        _ = try await desk.until(again.id) { $0.doing?.kind == .write }
        _ = try await desk.post(API.stop)
        #expect(try await desk.line(again.id).answer.isEmpty)
        #expect(try await reports(desk).map(\.id) == [1])
    }

    @Test("说太长了，材料减半再来一回；写的都对不上原文，照实说没写成；挑的几条一条都读不到，让它重挑") func fails() async throws {
        let model = Desk.Listener("甲")
        let desk = try await desk(model, limits: .init(material: 2000))
        defer { desk.agent.stop() }
        let long = "很长的一条。" + (1...200).map { "第\($0)天去看了一回，没什么要说的。" }.joined()
        _ = try await KnowledgeLibraryTests.keep(desk.agent.agent.library, "9604", long)
        model.answer = { said in
            if said.contains("要写的报告") {
                return said.count > 1500 ? .failure(.init(message: "太长", reach: .shorter)) : .success("只有编的话[[x/9604|没有写过这句]]。")
            }
            return .success(said.contains("对不上，照原文重写") ? "【1】还是编的[[x/9604|也没有写过]]。" : #"{"do":[{"report":"去看了几回","use":["x/9604"]}]}"#)
        }
        let line = try await desk.say("去看了几回")
        #expect(line.state == .failed && line.answer.isEmpty && line.problem?.contains("都对不上原文") == true, "\(line)")
        let asked = model.asked.compactMap(\.last?.content).filter { $0.contains("要写的报告") }
        #expect(asked.count == 2 && asked[1].count < asked[0].count && asked[1].contains("省略"), "\(asked.map(\.count))")
        #expect(try await reports(desk).isEmpty)

        model.plays(#"{"do":[{"report":"没有的","use":["x/404","r9"]}]}"#, "你没有存过")
        #expect(try await desk.say("再写一份").answer == "你没有存过")
        #expect(model.asked.last?.last?.content.contains("这几条都读不到了：x/404、r9") == true)
    }
}
