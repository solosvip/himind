import Foundation
import Shared
import Testing
@testable import Agent

// 图片生成模型（GitHub这条线第 09 张）：各家画图接口的几种回法都拿得到图；一张只下一单，没成的不自己再下（那是花钱的）；
// 没成的各有各的说法；登记、修改、试画走窗口的接口。全对着本机的假接口（FakeDrawServer），不调真的。
@Suite struct ImageModelTests {
    private func client() -> ImageClient { ImageClient(client: AIClient(network: .ephemeral, pace: .once), pause: .milliseconds(5)) }
    private func target(_ fake: FakeDrawServer, key: String = FakeDrawServer.key) -> ImageClient.Target { .init(url: fake.base, model: "draw-1", key: key) }
    private func failure<T>(_ result: Result<T, AIClient.Failure>) -> String? { if case .failure(let failure) = result { failure.message } else { nil } }

    @Test("当场给图、给网址、先给任务号：都拿得到同一张图，都只下一单；去取图时不带密钥") func threeWays() async throws {
        for way in [FakeDrawServer.Way.bytes, .link, .task] {
            let fake = try FakeDrawServer.start()
            defer { fake.stop() }
            fake.way = way
            let drawn = try await client().draw("画一盏灯", target(fake)).get()
            #expect(drawn == fake.picture, "\(way)")
            #expect(fake.orders == [.init(model: "draw-1", size: "2:1", quality: nil, prompt: "画一盏灯")], "\(way)")
            // 防：把密钥交给放图的那个网站
            #expect(fake.pictureKeys.allSatisfy { $0 == nil }, "\(way)")
        }
    }

    @Test("接口不认 2:1 的写法：换成像素再下，被拒的没花钱；几种都不认的写接口的原话") func sizes() async throws {
        let fake = try FakeDrawServer.start()
        defer { fake.stop() }
        fake.sizes = ["3072x1536"]
        _ = try await client().draw("画", target(fake)).get()
        #expect(fake.orders.map(\.size) == ["3072x1536"])
        #expect(fake.refusals == 2)
        fake.sizes = []
        #expect(failure(await client().draw("画", target(fake))) == "接口无法处理此请求（400），请检查模型名。接口返回：Invalid size '16:9'")
        #expect(fake.orders.count == 1)
    }

    @Test("等的时候接口出错几回：接着等同一个任务，不重新下单；拿着任务号能接着等") func keepsWaiting() async throws {
        let fake = try FakeDrawServer.start()
        defer { fake.stop() }
        fake.way = .task
        fake.stumbles = 3
        #expect(try await client().draw("画", target(fake)).get() == fake.picture)
        #expect(fake.orders.count == 1)
        #expect(fake.polls == 6)
        // 后台重开以后只剩任务号
        let again = await client().collect("task-7", target(fake), until: .now + .seconds(5))
        #expect(try again.get() == fake.picture)
        #expect(fake.orders.count == 1)
        // 等过头了
        fake.pending = .max / 2
        let late = await client().collect("task-7", target(fake), until: .now + .milliseconds(30))
        #expect(failure(late.mapError(\.failure)) == "等待 1 分钟后仍未收到图片")
        guard case .failure(let lost) = late else { return }
        #expect(lost.alive, "多半还在画，任务号值得留着")
    }

    @Test("没画成各有各的说法，都只问一回；密钥不出现在话里") func troubles() async throws {
        let fake = try FakeDrawServer.start()
        defer { fake.stop() }
        let cases: [(FakeDrawServer.Way, String)] = [
            (.refuses(402, "Insufficient credits"), "账户余额不足（402）。接口返回：Insufficient credits"),
            (.refuses(429, "Too many requests"), "请求过于频繁或额度已用完（429）。接口返回：Too many requests"),
            (.refuses(503, "Overloaded"), "接口服务出错（503），请稍后重试。接口返回：Overloaded"),
            (.taskFails("Out of capacity"), "生成失败。接口返回：Out of capacity"),
            (.taskFails("content policy"), "未通过图片生成服务的内容审核，可以重试，或更换图片生成模型"),
            (.empty, "接口没有返回图片，请确认所选的是图片生成模型"),
        ]
        for (way, said) in cases {
            let before = fake.orders.count
            fake.way = way
            #expect(failure(await client().draw("画", target(fake))) == said)
            #expect(fake.orders.count <= before + 1, "\(said)")
        }
        let wrong = failure(await client().draw("画", target(fake, key: "made-up-wrong-key")))
        #expect(wrong == "密钥无效（401）。接口返回：Incorrect API key provided: ***")
        let closed = try FakeDrawServer.start()
        closed.stop()
        #expect(failure(await client().draw("画", target(closed))) == "无法连接 127.0.0.1，该服务可能未启动（本机模型需先打开）")
    }

    @Test("登记一个：价钱记着、重开还在；不能给别的功能用；不能和接口模型互相改；「开始使用」不算设好了模型") func registers() async throws {
        let agent = try await TestAgent.start()
        // 正文用网页发的那一条（样例），防：网页的写法后台不认，一直加不上
        let file = URL(filePath: #filePath).deletingLastPathComponent().deletingLastPathComponent().appending(path: "Samples/WindowMessages.json")
        let sample = try #require(try JSONValue.parse(Data(contentsOf: file))["webToShell"]["addImageModel"]["body"].string)
        let added = try await agent.send("POST", AIModelAPI.models, body: Data(sample.utf8), origin: nil)
        let one = try #require(added.body["models"].array?.first)
        let id = try #require(one["id"].string)
        #expect(one["image"] == .object(["price": .double(0.24)]))
        // 收藏的字不发给它，不用问用户同意（名单里还有 ChatGPT 那一项，不归它管）
        #expect(added.body["to_agree"].array?.contains(.string(id)) == false)
        for feature in ["translate", "quickDecide"] {
            let used = try await post(agent, AIModelAPI.use, ["feature": .string(feature), "model": .string(id), "agree": .bool(true)])
            #expect(used.status == 400)
            #expect(used.body["error"].string == "图片生成模型不能用于这项功能")
        }
        #expect(try await agent.agent.ai.configured() == false)

        var plain = Self.draft(price: nil)
        plain["id"] = .string(id)
        plain["image"] = nil
        let changed = try await post(agent, AIModelAPI.edit, plain)
        #expect(changed.status == 400 && changed.body["error"].string == "不同种类的模型不能互相改，请另外添加一个")
        for (image, said) in [(JSONValue.object(["price": .int(-1)]), "每张的价格应在 0 到 1000 元之间"), (.object(["price": .string("贵")]), "price 要写成数，或者不写"),
                              (.object(["parallel": .int(0)]), "同时生成的数量应在 1 到 8 之间"), (.object(["parallel": .int(9)]), "同时生成的数量应在 1 到 8 之间"),
                              (.string("图"), "image 要写成一个对象，或者不写")] {
            var bad = Self.draft(price: nil)
            bad["image"] = image
            #expect(try await post(agent, AIModelAPI.models, bad).body["error"].string == said)
        }

        agent.stop(keepLibrary: true)
        let again = try await TestAgent.start(library: agent.library)
        defer { again.stop() }
        #expect(try await again.get(AIModelAPI.models).body["models"].array?.first?["image"] == .object(["price": .double(0.24)]))
    }

    @Test("试画一张：图缩小了给窗口看，写着原来多大；不是图的、填错的写原因；试画不留东西") func triesOne() async throws {
        let agent = try await TestAgent.start(), fake = try FakeDrawServer.start()
        defer { (agent.stop(), fake.stop()) }
        func draw(_ url: String? = nil) async throws -> JSONValue {
            let body: [String: JSONValue] = ["url": .string(url ?? fake.base), "model": .string("draw-1"), "key": .string(FakeDrawServer.key)]
            let reply = try await post(agent, AIModelAPI.draw, body)
            #expect(reply.status == 200)
            return reply.body
        }
        let good = try await draw()
        #expect(good["ok"] == .bool(true) && good["message"].string == "")
        #expect(good["picture"]["width"].int == 1536 && good["picture"]["height"].int == 768)
        let src = try #require(good["picture"]["src"].string)
        #expect(src.hasPrefix("data:image/webp;base64,"))
        let shown = try #require(Data(base64Encoded: String(src.dropFirst("data:image/webp;base64,".count))))
        #expect(try ImageReaderTests.size(shown).0 == 960)
        // 画的是编的项目，提示词里没有没换掉的空
        let prompt = try #require(fake.orders.last?.prompt)
        #expect(prompt.contains("项目名称：recipe-box") && !prompt.contains("{"))

        fake.way = .notPicture
        #expect(try await draw()["message"].string == "接口返回的内容不是可用的图片")
        #expect(try await draw("example.com/v1")["message"].string == AIModelBook.badURL)
        #expect(try await agent.get(AIModelAPI.models).body["models"] == .array([]))
    }

    private static func draft(price: Double?) -> [String: JSONValue] {
        ["name": .string("画封面"), "url": .string("https://draw.example.com/v1"), "model": .string("draw-1"), "key": .string("made-up-draw-key"),
         "image": .object(price.map { ["price": .double($0)] } ?? [:])]
    }

    // 窗口用的接口不带 Origin
    private func post(_ agent: TestAgent, _ path: String, _ body: [String: JSONValue]) async throws -> TestAgent.Reply {
        try await agent.post(path, .object(body), origin: nil)
    }
}
