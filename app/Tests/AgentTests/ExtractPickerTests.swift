import Foundation
import Shared
import Testing
@testable import Agent

// 没说照哪个方向拆时替他挑（知识库第 02 张）：开着的方向各问快速决策一道是非题。假的决策模型，内容全是编的。
@Suite struct ExtractPickerTests {
    struct Setup {
        let run: ExtractTests.Run
        let fake: FakeDecisionServer
        let picker: ExtractPicker
        let items: [Int64]
        let directions: [Knowledge.Direction]

        /// 为勾方向问出去的那几回
        var asked: [FakeDecisionServer.Asked] { fake.asked.filter { $0.questions.first?.hasPrefix("这条内容里有") == true } }

        func stop() {
            run.agent.stop()
            fake.stop()
        }
    }

    static func start(_ texts: [String]) async throws -> Setup {
        let run = try await ExtractTests.start(items: [])
        var items: [Int64] = []
        for (at, text) in texts.enumerated() {
            let id = String(201 + at)
            _ = try await run.agent.post("/v1/collect", FakeTweets.collect(root: id, [FakeTweets.tweet(id, text: text)]))
            await run.agent.downloaded()
            items.append(try #require(try await run.library.extractItem("x/" + id)))
        }
        let fake = try FakeDecisionServer.start()
        let added = try await run.agent.post(AIModelAPI.models, .object(["url": .string(fake.typesafe), "model": .string("judge-1"),
                                                                        "key": .string(FakeDecisionServer.key), "format": .string("typesafe")]), origin: nil)
        let model = try #require(added.body["models"].array?.last?["id"].string)
        let used = try await run.agent.post(AIModelAPI.use, .object(["feature": .string("quickDecide"), "model": .string(model)]), origin: nil)
        #expect(used.status == 200, "\(used.body)")
        let directions = try await run.library.knowledgeDirections().directions.filter(\.on)
        return Setup(run: run, fake: fake, picker: ExtractPicker(library: run.library, models: run.agent.agent.ai), items: items, directions: directions)
    }

    @Test("方向已经定了的（窗口里重新拆解一份）：就是那一个，一问都不问") func asksNothing() async throws {
        let setup = try await Self.start(["讲磨豆子的一条"])
        defer { setup.stop() }
        let keys: JSONValue = .array([.string("x/201")]), only = setup.directions[1].id
        let plan = try await ExtractTests.post(setup.run, KnowledgeAPI.extractPlan, ["keys": keys, "only": .string(only)])
        #expect(plan.body["checked"] == .array([.string(only)]) && plan.body["thinking"] == .null && setup.asked.isEmpty, "\(plan.body)")
    }

    @Test("开着的方向各问一道，过半的才勾；几条一起时哪一条说有就勾上；同一批不重问") func picksAboveHalf() async throws {
        let setup = try await Self.start(["讲磨豆子的一条", "讲闷蒸的一条"])
        defer { setup.stop() }
        let when = setup.directions.map(\.when)
        setup.fake.judge = { content, question in
            if content.contains("磨豆子"), question.contains(when[0]) { return 0.9 }
            if content.contains("闷蒸"), question.contains(when[2]) { return 0.8 }
            return question.contains(when[1]) ? 0.5 : 0.1
        }
        let pick = await setup.picker.pick(setup.items, setup.directions, wait: true)
        #expect(pick.answer?.checked == [setup.directions[0].id, setup.directions[2].id], "\(pick)")
        #expect(setup.asked.count == 2 && setup.asked.first?.questions.count == setup.directions.count)
        _ = await setup.picker.pick(setup.items, setup.directions, wait: true)
        #expect(setup.asked.count == 2, "同一批不重问")
    }

    @Test("没问通照默认勾，下回打开再问、等新的回话；一回超过五条的不问") func fallsBackAndAsksAgain() async throws {
        let setup = try await Self.start(["讲磨豆子的一条"])
        defer { setup.stop() }
        setup.fake.most = 0
        let failed = await setup.picker.pick(setup.items, setup.directions, wait: true)
        #expect(failed.answer != nil && failed.answer?.checked == nil && !failed.thinking)
        setup.fake.most = 1000
        setup.fake.chance = { _ in 0.9 }
        let again = await setup.picker.pick(setup.items, setup.directions, wait: true)
        #expect(again.answer?.checked == setup.directions.map(\.id), "\(again)")

        let before = setup.fake.asked.count
        let many = await setup.picker.pick(Array(repeating: setup.items[0], count: 6), setup.directions, wait: true)
        #expect(many.answer == nil && !many.thinking && setup.fake.asked.count == before)
    }
}
