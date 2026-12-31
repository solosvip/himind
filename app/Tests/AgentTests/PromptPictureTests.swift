import Foundation
import Shared
import Testing
@testable import Agent

/// 给提示词配图从头走一遍（提示词第 12 张）：存一条带图的推文、整理，看存进资料库的是哪张、哪一格。
/// 看图模型是假的（FakeEyes，认得出图里是什么颜色），图是自己画的，提示词是编的。
@Suite struct PromptPictureTests {
    typealias G = PromptGatherTests
    typealias L = ListFixtures
    typealias Model = PromptModel
    typealias Pick = PromptModel.Pick
    typealias Photo = DrawnPicture.Photo

    static let red = "一艘红纸船停在窗台上，傍晚，水彩", green = "一片绿叶子浮在水面上，微距", blue = "一盏蓝灯笼挂在雪地里，长曝光"

    /// 一条推文：三条提示词、两张图（六宫格拼图；拼图里第一格又单独放了一张）
    struct Scene {
        let images: FakeImageServer, agent: TestAgent, model: Model, eyes: FakeEyes, item: Int64

        var sheet: String { images.url("/sheet.png") }
        var single: String { images.url("/single.png") }

        func stop() {
            agent.stop()
            images.stop()
        }

        /// 眼下能做的都做完：整理、配图、补文件
        func settled() async {
            await agent.downloaded()
            await agent.agent.promptGatherer.wake()
            await agent.agent.promptGatherer.idle()
            await agent.agent.promptMatcher.wake()
            await agent.agent.promptMatcher.idle()
        }

        func list() async throws -> [PromptAPI.Prompt] { try await G.list(agent) }

        /// 每条放着的几样：哪张图、存下来的多大、是什么颜色
        func shown() async throws -> [[String]] {
            try await list().map { one in
                try one.media.map { medium in
                    let name = medium.url == sheet ? "拼图" : medium.url == single ? "单张" : "别的"
                    guard let file = medium.file else { return "\(name)（没下）" }
                    let place = agent.library.appending(path: "提示词/\(one.folder)/\(file)")
                    let size = try ImageCoder.uprightSize(ImageCoder.source(place))
                    #expect(size == (medium.width ?? 0, medium.height ?? 0), "记着的和文件对不上：\(file)")
                    return "\(name) \(size.width)x\(size.height)" + (size.height == 160 ? " \(try DrawnPicture.color(of: place))" : "")
                }
            }
        }
    }

    static let names = ["红", "黄", "绿", "青", "蓝", "紫"]
    /// 拼图多宽多高
    static let size = "768x356"
    /// 看着图配好的样子：红的拿单独那张；绿的、蓝的各拿自己那一格，整张跟在后面
    static let right = [["单张 240x160 红"], ["拼图 240x160 绿", "拼图 \(size)"], ["拼图 240x160 蓝", "拼图 \(size)"]]
    /// 没看过图：照模型说的，红的、绿的都拿整张拼图，蓝的拿单独那张
    static let told = [["拼图 \(size)"], ["拼图 \(size)"], ["单张 240x160 红"]]

    /// 模型看不见图，说得全不对：红的、绿的都说是拼图，蓝的说是单独那张
    static let picks = [
        Pick(red, title: "红纸船", more: ["images": Model.numbers(1)]), Pick(green, title: "绿叶子", more: ["images": Model.numbers(1)]),
        Pick(blue, title: "蓝灯笼", more: ["images": Model.numbers(2)]),
    ]

    static func scene(_ eyes: FakeEyes, clock: TestClock? = nil, holding: String? = nil) async throws -> Scene {
        let images = try FakeImageServer.start()
        images.put("/sheet.png", DrawnPicture.png(DrawnPicture.sheet(names.map { Photo(color: $0) }, across: 3)), type: "image/png")
        images.put("/single.png", DrawnPicture.png(DrawnPicture.photo("红")), type: "image/png")
        if let holding { images.hold(holding) }
        let model = Model { _, _ in .picks(picks) }
        let agent = try await TestAgent.start(clock: clock, downloadMedia: false, localAskers: { id, _ in id == "fake" ? model : nil },
                                              promptPace: .init(look: 0.05), promptEyes: eyes)
        try await G.use(agent, "fake")
        let tweet = L.tweet("100", name: "编的画师", media: [L.photo(images.url("/sheet.png"), width: 768, height: 356),
                                                       L.photo(images.url("/single.png"), width: 240, height: 160)])
            .setting(["legacy", "full_text"], .string("三条都在下面\n\(red)\n\(green)\n\(blue)"))
        return Scene(images: images, agent: agent, model: model, eyes: eyes, item: try await G.save(agent, [tweet]))
    }

    @Test("模型说得全不对，看着图各拿各的：拼图切开只拿自己那一格、整张跟在后面，单独放了一张的拿单独那张；放进提示词.md") func matches() async throws {
        let scene = try await Self.scene(FakeEyes())
        defer { scene.stop() }
        #expect(try await G.gather(scene.agent, scene.item).made == 3)
        await scene.settled()
        let shown = try await scene.shown()
        #expect(shown == Self.right, "防：几条都拿一整张六宫格，墙上看不出是哪条的效果")
        let made = try await scene.list()
        #expect(made.map { $0.media.map(\.file) } == [["图 1.webp"], ["图 1.webp", "图 2.webp"], ["图 1.webp", "图 2.webp"]])
        #expect(made.map { $0.media.map(\.sheet) } == [[nil], [nil, true], [nil, true]], "防：窗口不知道哪张是整张拼图，鼠标一划就翻了出来")
        #expect(try G.page(scene.agent, made[1]).contains("## 效果\n\n![](<图 1.webp>)\n![](<图 2.webp>)"))
        #expect(G.files(scene.agent, made[1]) == ["图 1.webp", "图 2.webp", "提示词.md"].sorted())
        // 窗口照地址要小图：切出来的一格也有
        let small = try #require(made[1].media.first?.small)
        #expect(small.width == 240 && small.height == 160)
        let file = try await PromptPageTests.file(scene.agent, small.src)
        #expect(file.http.statusCode == 200)
        #expect(try ImageCoder.uprightSize(of: file.data) == (240, 160))
    }

    @Test("配图拷图还没完的，名单里、收藏上都写着还在整理；完了才算完、才跟窗口说") func finding() async throws {
        let eyes = FakeEyes(), scene = try await Self.scene(eyes)
        defer { scene.stop() }
        eyes.holding = true
        #expect(try await G.ask(scene.agent, scene.item).status == 200)
        for _ in Patience() { guard eyes.looks == 0 else { break }; try await Task.sleep(for: .milliseconds(10)) }
        #expect(try await G.gathering(scene.agent, scene.item).phase == .finding)
        #expect(try await PromptPageTests.reply(scene.agent).coming == [.init(item: scene.item, phase: .finding)], "防：一百条的长文要配一会儿，这时名单里什么都没有")
        eyes.holding = false
        #expect(try await G.settled(scene.agent, scene.item).made == 3)
        #expect(try await PromptPageTests.reply(scene.agent).coming.isEmpty)
    }

    @Test("看图模型后来才打开：先照先后、照模型说的放着，打开了自己重配，换下来的文件拿掉，跟窗口说一声；没再问整理的模型") func later() async throws {
        let eyes = FakeEyes(on: false), scene = try await Self.scene(eyes)
        defer { scene.stop() }
        try await G.gather(scene.agent, scene.item)
        await scene.settled()
        #expect(try await scene.shown() == Self.told && eyes.looks == 0)
        eyes.on = true
        let said = try await PromptPageTests.said(scene.agent) {
            scene.agent.agent.library.promptBell.ring()
            for _ in Patience() { guard eyes.looks == 0 else { break }; try await Task.sleep(for: .milliseconds(10)) }
            await scene.settled()
        }
        let made = try await scene.list()
        let now = try await scene.shown()
        #expect(now == Self.right && scene.model.asked.count == 1)
        #expect(said.prompts.map(Set.init) == Set(made.map(\.id)))
        #expect(G.files(scene.agent, made[0]).count == 2 && G.files(scene.agent, made[1]).count == 3, "防：换下来的图留在文件夹里")
        // 配过了的不再配
        scene.agent.agent.library.promptBell.ring()
        await scene.settled()
        #expect(eyes.looks == 1)
    }

    @Test("重新整理：模型说的没变，图原样不动；换了说法也还是照看着的配") func again() async throws {
        let scene = try await Self.scene(FakeEyes())
        defer { scene.stop() }
        try await G.gather(scene.agent, scene.item)
        await scene.settled()
        let before = try await scene.list()
        func files() -> [Date?] {
            before.flatMap { one in
                G.files(scene.agent, one).filter { $0.hasSuffix(".webp") }.map { name in
                    let path = scene.agent.library.appending(path: "提示词/\(one.folder)/\(name)").path
                    return (try? FileManager.default.attributesOfItem(atPath: path))?[.modificationDate] as? Date
                }
            }
        }
        let was = files()
        try await G.gather(scene.agent, scene.item)
        await scene.settled()
        #expect(try await scene.list() == before && files() == was)
        var other = Self.picks
        other[0].more["images"] = Model.numbers(2)
        other[2].more["images"] = Model.numbers(1)
        scene.model.now { [other] _, _ in .picks(other) }
        try await G.gather(scene.agent, scene.item)
        await scene.settled()
        let shown = try await scene.shown()
        #expect(shown == Self.right)
        #expect(try await scene.list().map(\.id) == before.map(\.id))
    }

    @Test("等满十分钟没等到的拼图，后来才下好：照样重配一遍") func arrives() async throws {
        let clock = TestClock(), scene = try await Self.scene(FakeEyes(), clock: clock, holding: "/sheet.png")
        defer { scene.stop() }
        #expect(try await G.ask(scene.agent, scene.item).status == 200)
        for _ in Patience() {
            guard try await G.gathering(scene.agent, scene.item).phase != .downloading else { break }
            try await Task.sleep(for: .milliseconds(10))
        }
        clock.advance(seconds: 601)
        #expect(try await G.settled(scene.agent, scene.item).made == 3)
        #expect(try await scene.shown().last?.first?.hasPrefix("拼图") != true)
        scene.images.release("/sheet.png")
        await scene.settled()
        for _ in Patience() { guard try await scene.shown() != Self.right else { break }; try await Task.sleep(for: .milliseconds(20)) }
        let shown = try await scene.shown()
        #expect(shown == Self.right)
    }

    @Test("看图没看成：先照模型说的放着，不算配过；收藏在废纸篓里的先不配，拿出来再配") func broken() async throws {
        let eyes = FakeEyes(), scene = try await Self.scene(eyes)
        defer { scene.stop() }
        eyes.failing = true
        try await G.gather(scene.agent, scene.item)
        await scene.settled()
        #expect(try await scene.shown() == Self.told)
        #expect(try scene.agent.rows("SELECT matched FROM prompt_jobs").first?[0].integer == 0)

        eyes.failing = false
        func trash(_ on: Bool) async throws {
            #expect(try await G.post(scene.agent, TrashAPI.trash, #"{"ids": [\#(scene.item)], "trashed": \#(on)}"#).status == 200)
        }
        // 过一小时才再来：换一个刚起来的
        let matcher = PromptMatcher(library: scene.agent.agent.library, eyes: eyes)
        try await trash(true)
        await matcher.wake()
        await matcher.idle()
        #expect(try scene.agent.rows("SELECT matched FROM prompt_jobs").first?[0].integer == 0)
        try await trash(false)
        await matcher.wake()
        await matcher.idle()
        let shown = try await scene.shown()
        #expect(shown == Self.right)
        await matcher.stop()
    }

    @Test("以前整理的（没记模型说过什么、没配过）：开着看图模型就自己配上，不用重新整理") func old() async throws {
        let eyes = FakeEyes(on: false), scene = try await Self.scene(eyes)
        defer { scene.images.stop() }
        try await G.gather(scene.agent, scene.item)
        await scene.settled()
        scene.agent.stop(keepLibrary: true)
        eyes.on = true
        let agent = try await TestAgent.start(library: scene.agent.library, downloadMedia: false, promptEyes: Shut())
        defer { agent.stop() }
        // 后台自己也有一个在配：先停下，不然两个一起写同一张图，下面读到写了一半的
        await agent.agent.promptMatcher.stop()
        try agent.sql("UPDATE prompts SET said = NULL")
        try agent.sql("UPDATE prompt_jobs SET matched = NULL")
        let matcher = PromptMatcher(library: agent.agent.library, eyes: eyes)
        await matcher.wake()
        await matcher.idle()
        await matcher.stop()
        let back = Scene(images: scene.images, agent: agent, model: scene.model, eyes: eyes, item: scene.item)
        let shown = try await back.shown()
        #expect(shown == Self.right)
        #expect(try agent.rows("SELECT said FROM prompts ORDER BY id").first?[0].text?.contains("sheet.png") == true, "换掉以前先把模型说的记下来")
    }

    @Test("看图用的就是语义搜索那个模型：装好开着的，不用另外选；模型说反了的两张换回来") func semantic() async throws {
        let models = try FakeModelServer.start(), images = try FakeImageServer.start()
        defer {
            models.stop()
            images.stop()
        }
        let red = "一面红色的墙，午后的阳光斜着照上来", green = "一面绿色的墙，阴天，墙根一排空花盆"
        let model = Model(Pick(red, more: ["images": Model.numbers(2)]), Pick(green, more: ["images": Model.numbers(1)]))
        let agent = try await TestAgent.start(downloadMedia: false, semanticSources: models.sources(),
                                              localAskers: { id, _ in id == "fake" ? model : nil }, promptPace: .init(look: 0.05))
        defer { agent.stop() }
        try await agent.act(.download)
        _ = try await agent.semanticUntil { $0.state == .ready && $0.on }
        try JSONEncoder().encode(MediaSemanticTests.concepts).write(to: agent.library.appending(path: "模型/Tiny-Embedding/概念.json"))
        try await G.use(agent, "fake")
        let addresses = ["red", "green"].map { images.url("/color/\($0)/240x160.jpg") }
        let tweet = L.tweet("100", media: addresses.map { L.photo($0, width: 240, height: 160) }).setting(["legacy", "full_text"], .string("\(red)\n\(green)"))
        try await G.gather(agent, try await G.save(agent, [tweet]))
        await agent.agent.promptGatherer.idle()
        await agent.agent.promptMatcher.wake()
        await agent.agent.promptMatcher.idle()
        #expect(try await G.list(agent).map { $0.media.map(\.url) } == addresses.map { [$0] })
        #expect(try agent.rows("SELECT matched FROM prompt_jobs").first?[0].integer == Int64(PromptMatcher.version))
    }

    /// 一直说没开着：后台自己那份不插手
    struct Shut: PictureEyes {
        func ready() async -> Bool { false }
        func busy() async -> Bool { false }
        func vectors(_ texts: [String], _ pictures: [URL]) async throws -> (texts: [[Float]], pictures: [[Float]?]) { ([], []) }
    }
}
