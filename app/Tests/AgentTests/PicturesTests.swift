import CoreGraphics
import Foundation
import Shared
import Testing
@testable import Agent

#if os(macOS)
import CoreText
import ImageIO
import UniformTypeIdentifiers
#endif

// 认图里的字（图片文字第 01 张）：长图从哪儿切、认出来的怎么收拾；设置里选 Mac 自带的、本机下载的小模型、看得懂图的模型各怎么走；
// 带图的一问在四条路上各长什么样。小模型对着本机的假下载源（FakeModelServer.startPictures）和假服务（工具/全链路检查/假认图服务.py），图都是现画的。
@Suite struct PicturesTests {
    // MARK: - 切长图、收拾字

    @Test("长图从空的地方切开：每块都不超高，不切在字上，也不切在同一段话的两行中间；满幅是画、没有空的也切得开") func cutsInTheGaps() {
        // 每行字 40 高、隔 20，5 行一段，段和段隔 100
        var rough: [Int] = [], gaps: [Range<Int>] = []
        while rough.count < 9000 {
            for line in 0..<5 {
                rough += Array(repeating: 6000, count: 40)
                if line == 4 { gaps.append(rough.count..<(rough.count + 100)) }
                rough += Array(repeating: 0, count: line == 4 ? 100 : 20)
            }
        }
        let cuts = PictureText.cuts(rough, tallest: 3000), edges = [0] + cuts + [rough.count]
        #expect(!cuts.isEmpty && cuts.allSatisfy { cut in gaps.contains { $0.contains(cut) } }, "\(cuts)")
        #expect(zip(edges, edges.dropFirst()).allSatisfy { $1 > $0 && $1 - $0 <= 3000 }, "\(edges)")
        #expect(PictureText.cuts(Array(repeating: 9, count: 3000), tallest: 3000).isEmpty)

        let busy = (0..<7000).map { 5000 + $0 * 37 % 900 }, blind = [0] + PictureText.cuts(busy, tallest: 3000) + [7000]
        #expect(zip(blind, blind.dropFirst()).allSatisfy { $1 > $0 && $1 - $0 <= 3000 }, "\(blind)")
    }

    @Test("切出来的几块接起来还是原来那么高，刀口上都是空的") func cutsPicture() throws {
        let canvas = PictureCanvas(image: Self.page(height: 7000)), pieces = canvas.pieces(tallest: 3000)
        #expect(pieces.count >= 3 && pieces.map(\.height).reduce(0, +) == 7000 && pieces.allSatisfy { $0.height <= 3000 && $0.width == 400 })
        for piece in pieces {
            let bytes = try #require(PictureCanvas.draw(piece, wide: 400, tall: piece.height, gray: true))
            #expect(bytes.prefix(400).allSatisfy { $0 > 240 } && bytes.suffix(400).allSatisfy { $0 > 240 }, "防：一行字切成了两半")
        }
        #expect(PictureCanvas(image: Self.page(height: 900)).pieces(tallest: 3000).count == 1)
    }

    @Test("认出来的收拾一下：孤零零一个字的是图标，去掉；Al 改回 AI，名字里的不动；一个数字的留着") func tidies() {
        #expect(PictureText.tidy("☆\nAl 助手\nAlan 说\n7\n日\n用Al画图\n\n  好的  ") == "AI 助手\nAlan 说\n7\n用AI画图\n好的")
    }

#if os(macOS)
    @Test("Mac 自带的认得出图里写的字；读不开的图抛错") func readsPicture() async throws {
        let folder = TestTemp.root.appending(path: "himind-ocr-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let file = folder.appending(path: "字.png")
        let context = try #require(CGContext(data: nil, width: 1200, height: 400, bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpaceCreateDeviceRGB(),
                                             bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
        context.setFillColor(CGColor(red: 1, green: 1, blue: 1, alpha: 1))
        context.fill(CGRect(x: 0, y: 0, width: 1200, height: 400))
        let font = CTFontCreateWithName("PingFangSC-Regular" as CFString, 72, nil)
        let words = NSAttributedString(string: "滴快了就磨细一点", attributes: [.init(kCTFontAttributeName as String): font])
        context.textPosition = CGPoint(x: 80, y: 180)
        CTLineDraw(CTLineCreateWithAttributedString(words), context)
        try DrawnPicture.png(try #require(context.makeImage())).write(to: file)
        #expect(try await MacPictureReader().read(file).contains("磨细"))
        await #expect(throws: (any Error).self) { try await MacPictureReader().read(folder.appending(path: "没有这一张.png")) }
    }
#endif

    // MARK: - 请模型抄

    /// 照先后回这几句，记下每一问带了几张图、说了什么
    final class Seeing: AIAsker, @unchecked Sendable {
        let name = "看图的模型"
        private let lock = NSLock()
        private var replies: [Result<String, AIClient.Failure>]
        private var questions: [(said: String, pictures: [AIClient.Picture])] = []

        init(_ replies: [Result<String, AIClient.Failure>]) { self.replies = replies }

        func ask(_ messages: [AIClient.Message]) async -> Result<String, AIClient.Failure> {
            lock.withLock {
                questions.append((messages.last?.content ?? "", messages.flatMap(\.pictures)))
                return replies.count > 1 ? replies.removeFirst() : replies[0]
            }
        }

        var asked: [(said: String, pictures: [AIClient.Picture])] { lock.withLock { questions } }
    }

    @Test("请模型抄：一张图一问；长图切成几块一起给、说清是同一张；太长的分几问，抄回来的接起来") func asksToCopy() async throws {
        let one = Seeing([.success("```\n第一行\n\n第二行\n```")])
        #expect(try await AskedPictures(asker: one).read(PictureCanvas(image: Self.page(height: 900))) == "第一行\n第二行")
        #expect(one.asked.map(\.pictures.count) == [1] && one.asked.first?.pictures.first?.type == "image/jpeg")

        let long = Seeing([.success("上半"), .success("下半")])
        #expect(try await AskedPictures(asker: long).read(PictureCanvas(image: Self.page(height: 14_000))) == "上半\n下半")
        #expect(long.asked.count == 2 && long.asked[0].pictures.count == AskedPictures.most && long.asked[0].said.contains("同一张长图"),
            "\(long.asked.map(\.said))")

        let failing = Seeing([.failure(.init(message: "没通"))])
        await #expect(throws: AIClient.Failure.self, "防：没问通当成图里没有字，以后不再认") {
            try await AskedPictures(asker: failing).read(PictureCanvas(image: Self.page(height: 900)))
        }
    }

    @Test("它说没有字的是空的；字里正好写着「没有字」的照留") func plain() {
        for said in ["〔没有字〕", "没有字。", "[没有字]", " \n〔没有字〕\n"] { #expect(AskedPictures.plain(said) == "", "\(said)") }
        #expect(AskedPictures.plain("这一页没有字幕") == "这一页没有字幕")
    }

    @Test("选它以前试一张：抄得出图上的数才算看得了图；看不了的说看不了，暂时不通的照原因说") func triesOne() async throws {
        try await AskedPictures(asker: Seeing([.success("7304 9186")])).sees()
        func why(_ reply: Result<String, AIClient.Failure>) async -> String? {
            do { try await AskedPictures(asker: Seeing([reply])).sees() } catch { return error.message }
            return nil
        }
        let blind = "「看图的模型」无法识别图片，请换一个支持图片的模型"
        #expect(await why(.success("我看不到图片")) == blind)
        #expect(await why(.failure(.init(message: "image input is not supported", reach: .unsure))) == blind)
        #expect(await why(.failure(.init(message: "额度已用完", reach: .everything))) == "额度已用完")
        #expect(await why(.failure(.init(message: "网络不通", temporary: .offline, reach: .unsure))) == "网络不通", "防：网断了说成它看不了图")
    }

    // MARK: - 带图的一问，四条路各照自己的写法

    static let shown: [AIClient.Message] = [.init(role: "system", content: "照抄"), .init(role: "user", content: "抄这张", pictures: [picture])]
    static let picture = AIClient.Picture(type: "image/jpeg", data: Data("假装是一张图".utf8))
    static let packed = picture.data.base64EncodedString()

    @Test("接口：字一段，图跟在后面；不带图的还是原来那样一串字") func sendsOnline() async throws {
        let fake = try FakeAIServer.start()
        defer { fake.stop() }
        let client = AIClient(network: .ephemeral, pace: .once)
        let asker = OnlineAsker(client: client, name: "试", url: fake.base, model: FakeAIServer.model, key: FakeAIServer.key)
        _ = try await asker.ask(Self.shown).get()
        _ = try await asker.ask([.init(role: "user", content: "你好")]).get()
        #expect(fake.asked.map(\.pictures) == [1, 0] && fake.asked.map(\.says) == [["照抄", "抄这张"], ["你好"]], "\(fake.asked)")
    }

    @Test("Claude Code：带图的那一问照一行 JSON 从标准输入给，图不落在参数里；不带图的还是原来那样") func sendsClaude() async throws {
        let folder = TestTemp.root.appending(path: "himind-ask-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: folder) }
        let fake = try FakeClaude(in: folder, reply: FakeClaude.answer("抄好了")), tool = LocalAskTests.tool(fake.file)
        let asker = try #require(LocalAsk(stored: { _ in tool }, verify: { _, _ in true }, home: URL(filePath: "/Users/someone")).askers("claude", .init()))
        #expect(try await asker.ask(Self.shown).get() == "抄好了")
        #expect(Array(fake.arguments.suffix(2)) == ClaudePrint.talking && !fake.arguments.contains { $0.contains(Self.packed) })
        let content = try JSONValue.parse(Data(fake.read("stdin").utf8))["message"]["content"].array ?? []
        #expect(content.map { $0["type"].string } == ["text", "image"] && content.first?["text"].string == "抄这张")
        #expect(content.last?["source"]["media_type"].string == "image/jpeg" && content.last?["source"]["data"].string == Self.packed)

        _ = try await asker.ask(LocalAskTests.messages).get()
        #expect(fake.read("stdin") == "Hello there" && !fake.arguments.contains("--input-format"))
    }

    @Test("Antigravity：图跟在附带的文本后面") func sendsAgy() async throws {
        let tests = AgyAskTests()
        defer { try? FileManager.default.removeItem(at: tests.folder) }
        let fake = try FakeAgy(in: tests.folder, steps: [FakeAgy.initialized(), FakeAgy.opened, FakeAgy.say([FakeAgy.chunk("抄好了"), FakeAgy.done()])])
        #expect(try await tests.asker(fake).ask(Self.shown).get() == "抄好了")
        let blocks = (fake.sent.last?["params"] as? [String: Any])?["prompt"] as? [[String: Any]] ?? []
        #expect(blocks.map { $0["type"] as? String } == ["text", "resource", "image"])
        #expect(blocks.last?["mimeType"] as? String == "image/jpeg" && blocks.last?["data"] as? String == Self.packed)
    }

    // MARK: - 设置里选哪一种

    struct Desk {
        let agent: TestAgent
        let file: URL

        /// 开一个后台，画一张有字的图
        static func start(_ source: PicturesSetup.Source? = nil) async throws -> Desk {
            let agent = if let source { try await TestAgent.start(pictureSource: source) } else { try await TestAgent.start() }
            let file = agent.library.appending(path: "要认的.png")
            try DrawnPicture.png(AskedPictures.card("42") ?? page(height: 300)).write(to: file)
            return Desk(agent: agent, file: file)
        }

        func use(_ model: String?, agree: Bool = false) async throws -> TestAgent.Reply {
            let body: [String: JSONValue] = ["feature": .string("readPictures"), "model": model.map { .string($0) } ?? .null, "agree": .bool(agree)]
            return try await agent.post(AIModelAPI.use, .object(body), origin: nil)
        }

        func add(_ url: String) async throws -> String {
            let body: [String: JSONValue] = ["url": .string(url), "model": .string(FakeAIServer.model), "key": .string(FakeAIServer.key)]
            return try #require(try await agent.post(AIModelAPI.models, .object(body), origin: nil).body["models"].array?.last?["id"].string)
        }

        var used: String? { get async throws { try await agent.get(AIModelAPI.models).body["uses"]["readPictures"].string } }

        func read() async throws -> String { try await ChosenPictures(models: agent.agent.ai, local: agent.agent.pictures).read(file) }
    }

    @Test("没选过就是 Mac 自带的；不使用的不认、说得清为什么；选模型要先同意；看不了图的换不过去；换好了就问它；那个模型删了又是 Mac 自带的")
    func chooses() async throws {
        let fake = try FakeAIServer.start(), desk = try await Desk.start()
        defer { desk.agent.stop(); fake.stop() }
        #expect(try await desk.used == "mac")
        #expect(try await desk.use(nil).body["uses"]["readPictures"] == .null)
        await #expect(throws: ChosenPictures.Off.self) { try await desk.read() }

        let far = try await desk.add("https://vision.example.com/v1"), near = try await desk.add(fake.base)
        #expect(try await desk.agent.get(AIModelAPI.models).body["to_agree_pictures"].array?.contains(.string(far)) == true)
        #expect(try await desk.use(far).status == 409, "防：没问过就把新收藏的图片发出去")
        #expect(try await desk.used == nil)

        fake.noPictures = true
        let blind = try await desk.use(near)
        #expect(blind.status == 400 && blind.body["error"].string?.contains("无法识别图片") == true, "\(blind.body)")
        #expect(try await desk.used == nil, "防：没换成的也记成换了")
        fake.noPictures = false
        fake.reply = { _ in "7304 9186" }
        let chosen = try await desk.use(near)
        #expect(chosen.status == 200 && chosen.body["uses"]["readPictures"].string == near, "\(chosen.body)")
        fake.reply = { _ in "四十二" }
        #expect(try await desk.read() == "四十二" && fake.asked.last?.pictures == 1)

        let removed = try await desk.agent.post(AIModelAPI.remove, .object(["id": .string(near)]), origin: nil)
        #expect(removed.body["uses"]["readPictures"].string == "mac")
    }

    @Test("选给它的改成另一家：要重新同意，先回到 Mac 自带的") func movesAway() async throws {
        let fake = try FakeAIServer.start(), desk = try await Desk.start()
        defer { desk.agent.stop(); fake.stop() }
        fake.reply = { _ in "7304 9186" }
        let near = try await desk.add(fake.base)
        #expect(try await desk.use(near).status == 200)
        let body: [String: JSONValue] = ["id": .string(near), "url": .string("https://vision.example.com/v1"), "model": .string("m")]
        #expect(try await desk.agent.post(AIModelAPI.edit, .object(body), origin: nil).body["uses"]["readPictures"].string == "mac")
    }

    @Test("本机的小模型：没下好先用 Mac 自带的；两处的文件各放各的文件夹、试一张认得出才算好；下好开着就用它；长图一块块给；关掉又是 Mac 自带的")
    func downloads() async throws {
        let fake = try FakeModelServer.startPictures(), desk = try await Desk.start(fake.pictureSource())
        defer { desk.agent.stop(); fake.stop() }
        #expect(try await desk.agent.model(.pictures).state == .none)
        #expect(try await desk.use("pictures").body["uses"]["readPictures"].string == "pictures")
        #expect(await desk.agent.agent.pictures.engine() == nil)

        _ = try await desk.agent.act(.download, .pictures)
        let ready = try await desk.agent.modelUntil(.pictures) { $0.state == .ready || $0.state == .failed }
        #expect(ready.state == .ready && ready.on, "\(ready)")
        #expect(fake.calls.contains { $0.contains(FakeModelServer.pinned(FakeModelServer.picturePackages)) }, "\(fake.calls)")
        let model = desk.agent.library.appending(path: "模型/Tiny-OCR")
        for part in FakeModelServer.pictureParts {
            for name in ["config.json", "inference.onnx"] {
                #expect(try Data(contentsOf: model.appending(path: part.path(name))) == fake.files[part.path(name)], "\(part.path(name))")
            }
        }

        try Data("四十二".utf8).write(to: model.appending(path: "图上的字.txt"))
        #expect(try await desk.read() == "四十二")
        try DrawnPicture.png(Self.page(height: 7000)).write(to: desk.file)
        #expect(try await desk.read() == "四十二\n四十二\n四十二")
        let calls = try Self.calls(model)
        #expect(calls.count == 5 && calls.allSatisfy { $0.size == $0.width * $0.height * 4 }, "试的一张、认的一张、长图三块：\(calls)")
        #expect(calls.allSatisfy { !FileManager.default.fileExists(atPath: $0.pixels) }, "防：画好的图留在临时文件夹")

        FileManager.default.createFile(atPath: model.appending(path: "认不了.txt").path, contents: nil)
        await #expect(throws: (any Error).self, "防：没认成当成图里没有字") { try await desk.read() }

        _ = try await desk.agent.act(.off, .pictures)
        #expect(await desk.agent.agent.pictures.engine() == nil)
    }

    @Test("下好的认不出试的那张图：算没下成、说清楚") func failsTrial() async throws {
        let fake = try FakeModelServer.startPictures()
        defer { fake.stop() }
        fake.add("det/图上的字.txt", "认错了")
        var source = fake.pictureSource()
        source.downloads.parts = [.init(folder: "", id: FakeModelServer.pictureParts[0].id)]
        let agent = try await TestAgent.start(pictureSource: source)
        defer { agent.stop() }
        _ = try await agent.act(.download, .pictures)
        let failed = try await agent.modelUntil(.pictures) { $0.state == .ready || $0.state == .failed }
        #expect(failed.state == .failed && failed.error?.contains("未能认出") == true, "\(failed)")
    }

    struct Call: Decodable {
        var pixels: String
        var width: Int, height: Int, size: Int
    }

    static func calls(_ model: URL) throws -> [Call] {
        try String(contentsOf: model.appending(path: "calls.txt"), encoding: .utf8).split(separator: "\n")
            .map { try JSONDecoder().decode(Call.self, from: Data($0.utf8)) }
    }

    /// 白底，一行行黑方块当字：每 60 一行、一行 24 高，从 20 开始
    static func page(height: Int) -> CGImage {
        let context = CGContext(data: nil, width: 400, height: height, bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpaceCreateDeviceRGB(),
                                bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)!
        context.setFillColor(CGColor(red: 1, green: 1, blue: 1, alpha: 1))
        context.fill(CGRect(x: 0, y: 0, width: 400, height: height))
        context.setFillColor(CGColor(red: 0, green: 0, blue: 0, alpha: 1))
        for top in stride(from: 20, to: height - 30, by: 60) {
            for left in stride(from: 30, to: 360, by: 20) { context.fill(CGRect(x: left, y: height - top - 24, width: 10, height: 24)) }
        }
        return context.makeImage()!
    }
}
