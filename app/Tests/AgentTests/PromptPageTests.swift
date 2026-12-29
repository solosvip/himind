import CoreGraphics
import Foundation
import ImageIO
import Shared
import Testing
import UniformTypeIdentifiers
@testable import Agent

/// 「提示词」那一页要的几样（提示词第 02 张）：整份名单和只要几条、在来的、标星、重试，变了就跟窗口说一声；图裁掉整圈白边，小图要到了才做。
/// 一条收藏怎么圈、怎么存在 PromptGatherTests。内容全是编的。
@Suite struct PromptPageTests {
    typealias G = PromptGatherTests
    typealias T = FakeTweets
    typealias L = ListFixtures
    typealias Model = PromptModel
    typealias Pick = PromptModel.Pick

    static func reply(_ agent: TestAgent, _ query: String = "") async throws -> PromptAPI.Reply {
        try WindowAPI.decoder.decode(PromptAPI.Reply.self, from: try await agent.get(PromptAPI.prompts + query).data)
    }

    static func changed(_ reply: TestAgent.Reply) -> [Int64]? { reply.body["changed"].array?.compactMap(\.int) }

    /// 这之后窗口听到的变化
    static func said(_ agent: TestAgent, _ work: () async throws -> Void) async throws -> WindowAPI.Events {
        let feed = agent.agent.library.changes, before = await feed.next(after: 0, instance: nil, hold: .zero)
        try await work()
        return await feed.next(after: before.seq, instance: before.instance, hold: .zero)
    }

    /// 窗口照地址来要一张图、一段视频
    static func file(_ agent: TestAgent, _ address: String?, range: String? = nil) async throws -> (data: Data, http: HTTPURLResponse) {
        let image = try #require(address.flatMap(URL.init(string:)).flatMap(ListImage.init(url:)))
        var request = URLRequest(url: URL(string: "http://127.0.0.1:\(agent.agent.port)\(image.requestPath)")!)
        if let range { request.setValue(range, forHTTPHeaderField: "Range") }
        let (data, response) = try await TestHTTP.session.data(for: request)
        return (data, try #require(response as? HTTPURLResponse))
    }

    // MARK: - 名单

    @Test("名单：写了编号只给那几条，空着一条都不给，分类每回都在；没选模型照实说；编号写错的说清楚") func lists() async throws {
        let agent = try await G.start(Model(Pick(G.boat), Pick(G.window)))
        defer { agent.stop() }
        for (id, text) in [("100", G.boat), ("200", G.window)] { try await G.gather(agent, try await G.save(agent, [T.tweet(id, text: text)])) }
        let all = try await Self.reply(agent)
        #expect(all.prompts.map(\.text) == [G.window, G.boat] && all.coming.isEmpty && all.stopped == nil && all.unset == nil)
        let boat = try #require(all.prompts.last)
        #expect(try await Self.reply(agent, "?ids=\(boat.id),999").prompts == [boat], "没有了的不在里面")
        let none = try await Self.reply(agent, "?ids=")
        #expect(none.prompts.isEmpty && none.categories == all.categories && none.categories.count == 31)
        #expect(try await agent.get(PromptAPI.prompts + "?ids=纸船".addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed)!).status == 400)

        let said = try await Self.said(agent) { try await G.use(agent, nil) }
        #expect(said.prompts == [], "防：在设置里换了模型，这一页还写着没选")
        #expect(try await Self.reply(agent).unset == true)
    }

    @Test("标星：标上、去掉都记得，变了就说是哪几条、不当成分类变了；本来就是这样的不算变；没有这一条、写错的说清楚") func stars() async throws {
        let agent = try await G.start(Model(Pick(G.boat)))
        defer { agent.stop() }
        try await G.gather(agent, try await G.save(agent, [T.tweet("100", text: G.boat)]))
        let id = try #require(try await Self.reply(agent).prompts.first).id
        func star(_ on: Bool) async throws -> [Int64]? { Self.changed(try await G.post(agent, PromptAPI.star, #"{"id": \#(id), "starred": \#(on)}"#)) }
        let said = try await Self.said(agent) {
            let marked = try await star(true)
            #expect(marked == [id])
        }
        #expect(said.prompts == [id] && said.changed == [] && said.categories == nil && said.knowledge == nil)
        #expect(try await Self.reply(agent).prompts.first?.starred == true)
        #expect(try await star(true) == [])
        #expect(try await star(false) == [id])
        #expect(try await Self.reply(agent).prompts.first?.starred == false)
        #expect(try await G.post(agent, PromptAPI.star, #"{"id": 99, "starred": true}"#).status == 404)
        #expect(try await G.post(agent, PromptAPI.star, #"{"id": 1}"#).status == 400)
        #expect(try await agent.post(PromptAPI.star, .object(["id": .int(id), "starred": .bool(true)])).status == 403, "带 Origin 的不收")
    }

    @Test("在来的：没整理成的、正在找的、排着的都在，后点的在前；做完的、放进废纸篓的不在；点重试都从头再来") func coming() async throws {
        let model = Model { _, _ in .fails(.init(message: "这一条不肯答", reach: .thisOne)) }
        let agent = try await G.start(model, pace: .init(retries: []))
        defer { agent.stop() }
        var items: [Int64] = []
        for n in 1...3 { items.append(try await G.save(agent, [T.tweet("\(n * 100)", text: "第 \(n) 条，\(G.boat)")])) }
        #expect(try await G.gather(agent, items[0]).phase == .failed)
        model.holding = true
        model.now { _, _ in .waits([Pick(G.boat)]) }
        for item in items.dropFirst() { #expect(try await G.ask(agent, item).status == 200) }
        for _ in Patience() { guard try await G.gathering(agent, items[1]).phase != .finding else { break }; try await Task.sleep(for: .milliseconds(10)) }
        let failed = PromptAPI.Coming(item: items[0], phase: .failed, problem: "这一条不肯答")
        #expect(try await Self.reply(agent).coming == [.init(item: items[2], phase: .waiting), .init(item: items[1], phase: .finding), failed])
        let said = try await Self.said(agent) {
            model.holding = false
            for item in items.dropFirst() {
                let one = try await G.settled(agent, item)
                #expect(one.made == 1)
            }
        }
        #expect(said.prompts?.count == 2, "\(String(describing: said.prompts))")
        #expect(try await Self.reply(agent).coming == [failed])

        func trash(_ on: Bool) async throws { _ = try await G.post(agent, TrashAPI.trash, #"{"ids": [\#(items[0])], "trashed": \#(on)}"#) }
        #expect(try await Self.said(agent) { try await trash(true) }.prompts == [])
        #expect(try await Self.reply(agent).coming.isEmpty)
        try await trash(false)
        #expect(try await Self.reply(agent).coming == [failed])
        #expect(Self.changed(try await G.post(agent, PromptAPI.retry, "")) == [items[0]])
        #expect(try await G.settled(agent, items[0]).made == 1)
        #expect(try await Self.reply(agent).coming.isEmpty)
        try await G.use(agent, nil)
        #expect(try await G.post(agent, PromptAPI.retry, "").status == 428)
    }

    @Test("整队停住：名单里写着为什么，点重试接上") func stopped() async throws {
        let model = Model { _, _ in .fails(.init(message: "密钥不正确")) }
        let agent = try await G.start(model)
        defer { agent.stop() }
        let item = try await G.save(agent, [T.tweet("100", text: G.boat)])
        try await G.gather(agent, item)
        let stuck = try await Self.reply(agent)
        #expect(stuck.stopped == "密钥不正确" && stuck.coming == [.init(item: item, phase: .failed, problem: "密钥不正确")])
        model.now(Pick(G.boat))
        #expect(try await G.post(agent, PromptAPI.retry, "").status == 200)
        #expect(try await G.settled(agent, item).made == 1)
        let fine = try await Self.reply(agent)
        #expect(fine.stopped == nil && fine.coming.isEmpty && fine.prompts.count == 1)
    }

    // MARK: - 图

    @Test("图有原件和小图两个地址，小图裁掉白边、要到了才做；视频按段给；地址过时的、没有的不给；收藏彻底删掉、又收进来都说一声") func pictures() async throws {
        let images = try FakeImageServer.start()
        defer { images.stop() }
        images.put("/framed.png", try Self.png(400, 300, on: (255, 255, 255, 255), CGRect(x: 10, y: 10, width: 380, height: 280)), type: "image/png")
        let model = Model(Pick(G.boat, more: ["images": Model.numbers(1, 2), "videos": Model.numbers(1)])), agent = try await G.start(model)
        defer { agent.stop() }
        let tweets = [L.tweet("100", media: [
            L.photo(images.url("/framed.png"), width: 400, height: 300), L.photo(images.url("/photo/2000x1500.jpg"), width: 2000, height: 1500),
            L.video(poster: images.url("/photo/640x360.jpg"), variants: [(images.url("/vid/640x360/a.mp4"), 900_000)]),
        ]).setting(["legacy", "full_text"], .string("\(G.boat)\n\(G.window)"))]
        let item = try await G.save(agent, tweets)
        #expect(try await G.gather(agent, item).made == 1)
        await agent.downloaded()
        await agent.agent.promptGatherer.wake()
        await agent.agent.promptGatherer.idle()
        let one = try #require(try await Self.reply(agent).prompts.first), media = one.media
        try #require(media.map(\.role) == [.image, .image, .video, .cover])

        let cache = agent.library.appending(path: "缓存/提示词小图/\(one.id)"), folder = agent.library.appending(path: "提示词/\(one.folder)")
        func files(_ folder: URL) -> Int? { (try? FileManager.default.contentsOfDirectory(atPath: folder.path))?.count }
        #expect(files(cache) == nil, "没人要就不做")
        let framed = try #require(media[0].small), large = try #require(media[1].small)
        #expect(media[0].width == 400 && media[0].height == 300 && abs(framed.width - 378) <= 2 && abs(framed.height - 278) <= 2, "\(framed)")
        #expect(large.width == 2000 && large.height == 1500 && media[2].small == nil && media[3].small?.width == 640)
        let small = try await Self.file(agent, framed.src), whole = try await Self.file(agent, media[0].src)
        #expect(small.http.statusCode == 200 && small.http.mimeType == "image/webp" && whole.http.mimeType == "image/webp")
        #expect(small.http.value(forHTTPHeaderField: "Cache-Control")?.contains("immutable") == true)
        #expect(try ImageCoder.uprightSize(of: small.data) == (framed.width, framed.height), "防：比例和图对不上，墙上留缝、图被拉扁")
        #expect(try whole.data == Data(contentsOf: folder.appending(path: "图 1.webp")))
        let shrunk = try ImageCoder.uprightSize(of: try await Self.file(agent, large.src).data)
        #expect(shrunk.width * shrunk.height <= 1_310_000 && shrunk.width > 1300 && abs(Double(shrunk.width * 3) / Double(shrunk.height * 4) - 1) < 0.01)
        #expect(files(cache) == 2)

        let film = try await Self.file(agent, media[2].src, range: "bytes=10-19")
        #expect(film.http.statusCode == 206 && film.data == FakeImageServer.fakeVideo("/vid/640x360/a.mp4")[10...19] && film.http.mimeType == "video/mp4")
        for wrong in ["1.webp?v=old", "5", "0", "1.mp4", "..", "../99/1"] {
            #expect(try await agent.get("\(ListImage.prefix)/prompt/\(one.id)/\(wrong)").status == 404, "\(wrong)")
        }
        #expect(try await agent.get("\(ListImage.prefix)/prompt/\(one.id)/1", origin: TestAgent.pluginOrigin).status == 403)

        #expect(try await Self.said(agent) { try await G.purge(agent, item) }.prompts == [one.id], "防：收藏没了，「打开这条收藏」还在")
        #expect(try await Self.said(agent) { try await G.save(agent, tweets) }.prompts == [one.id])
        let back = try #require(try await Self.reply(agent).prompts.first?.item)
        model.now(Pick(G.window))
        let said = try await Self.said(agent) {
            try await G.gather(agent, back)
            await agent.agent.promptGatherer.idle()
        }
        #expect(said.prompts?.contains(one.id) == true, "没有了的也要说，不然窗口里一直留着它")
        #expect(try await Self.reply(agent).prompts.map(\.text) == [G.window] && files(cache) == nil && files(folder) == nil)
    }

    @Test("白边：四边都有、走到头突然是画面的才裁；只有两边、太宽太窄、底色不够白、东西慢慢露出来的都不动") func margins() throws {
        let white: Paint = (255, 255, 255, 255)
        func crop(_ paper: Paint, _ parts: CGRect...) throws -> WhiteMargin.Crop? { try Self.crop(600, 400, paper, parts) }
        let inside = CGRect(x: 12, y: 20, width: 570, height: 370)
        // 画的时候 y 从下往上数，报的时候从上往下数
        #expect(try crop(white, inside) == .init(x: 13, y: 11, width: 568, height: 368))
        #expect(try crop((242, 241, 240, 255), inside) != nil, "米白也算")
        #expect(try crop((0, 0, 0, 0), inside) != nil, "透明的地方露出来的是纸")
        #expect(try crop((225, 225, 225, 255), inside) == nil)
        #expect(try crop(white, CGRect(x: 0, y: 20, width: 600, height: 370)) == nil, "只有上下两边")
        #expect(try crop(white, CGRect(x: 1, y: 1, width: 598, height: 398)) == nil, "一个点的细边")
        #expect(try crop(white, CGRect(x: 150, y: 100, width: 300, height: 200)) == nil, "白底上摆着一样东西")
        // 一样东西顶到边上：越往里露出来的越宽
        let lamp = (0..<360).map { row in CGRect(x: 300 - Double(row) * 0.75, y: 20 + Double(row), width: Double(row) * 1.5 + 1, height: 1) }
        #expect(try Self.crop(600, 400, white, lamp) == nil)
        #expect(WhiteMargin.Crop("13,11,568,368")?.text == "13,11,568,368" && WhiteMargin.Crop("1,2,3") == nil && WhiteMargin.Crop("0,0,0,5") == nil)
    }

    typealias Paint = (UInt8, UInt8, UInt8, UInt8)

    static func crop(_ width: Int, _ height: Int, _ paper: Paint, _ parts: [CGRect]) throws -> WhiteMargin.Crop? {
        let file = TestTemp.root.appending(path: "himind-margin-\(UUID().uuidString).png")
        defer { try? FileManager.default.removeItem(at: file) }
        try png(width, height, on: paper, parts).write(to: file)
        return try WhiteMargin.crop(of: file)
    }

    /// 底色上画几块深色的
    static func png(_ width: Int, _ height: Int, on paper: Paint, _ part: CGRect) throws -> Data { try png(width, height, on: paper, [part]) }
    static func png(_ width: Int, _ height: Int, on paper: Paint, _ parts: [CGRect]) throws -> Data {
        let context = try #require(CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
                                             space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
        if paper.3 > 0 {
            context.setFillColor(red: Double(paper.0) / 255, green: Double(paper.1) / 255, blue: Double(paper.2) / 255, alpha: 1)
            context.fill(CGRect(x: 0, y: 0, width: width, height: height))
        }
        context.setFillColor(red: 0.2, green: 0.35, blue: 0.3, alpha: 1)
        parts.forEach(context.fill)
        let data = NSMutableData(), image = try #require(context.makeImage())
        let destination = try #require(CGImageDestinationCreateWithData(data, UTType.png.identifier as CFString, 1, nil))
        CGImageDestinationAddImage(destination, image, nil)
        #expect(CGImageDestinationFinalize(destination))
        return data as Data
    }
}
