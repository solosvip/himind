import Foundation
import Shared
import Testing
@testable import Agent

/// 几个项目一起重做封面、同时画几张（GitHub这条线第 18 张）：画图接口是本机的假的，和 CoverPainterTests 用同一套。
/// 防：一下子全发出去；一起排时价钱算错；取消了还照画照花钱；接口说太频繁就算没画成。
@Suite struct CoverBatchTests {
    typealias API = ProjectCoverAPI
    typealias Stage = CoverPainterTests.Stage

    /// 编三个项目，编号 1、2、3
    private func three(parallel: Int?) async throws -> Stage {
        let stage = try await CoverPainterTests.stage(parallel: parallel)
        try await stage.collect(id: "9002", name: "second-lamp")
        try await stage.collect(id: "9003", name: "third-lamp")
        return stage
    }

    private func ask(_ stage: Stage, _ items: [Int64], order: Bool) async throws -> API.Quote {
        let reply = try await stage.post(API.batch, ["ids": .array(items.map(JSONValue.int)), "order": .bool(order)])
        #expect(reply.status == 200, "\(reply.body)")
        return try WindowAPI.decoder.decode(API.Quote.self, from: reply.data)
    }

    @Test("三个一起：先看一眼不下单；排上以后同时画设的那两张，第三张等着；画好一张接一张，都换上") func together() async throws {
        let stage = try await three(parallel: 2)
        defer { stage.stop() }
        stage.draws.way = .task
        stage.draws.pending = .max / 2
        #expect(try await ask(stage, [1, 2, 3], order: false) == .init(count: 3, kept: 0, going: 0, price: 0.24, parallel: 2))
        #expect(stage.draws.orders.isEmpty)
        #expect(try await stage.redraws().drawing.isEmpty)
        #expect(try await ask(stage, [1, 2, 3, 3], order: true).count == 3)
        try await PhoneInboxTests.waitUntil { stage.draws.orders.count == 2 && stage.draws.polls > 4 }
        #expect(try await stage.redraws().drawing.map(\.waiting) == [nil, nil, true])
        #expect(try await stage.project(3).redraw?.phase == .waiting)
        #expect(try await ask(stage, [1, 2, 3], order: true) == .init(count: 0, kept: 0, going: 3, price: 0.24, parallel: 2))
        stage.draws.pending = 0
        await stage.idle()
        #expect(stage.draws.orders.count == 3)
        #expect(try await stage.redraws() == .init(drawing: [], failed: []))
        for item in [Int64(1), 2, 3] { #expect(try await stage.project(item).covers.last?.kind == .drawn) }
    }

    @Test("没设过的同时画四张") func standard() async throws {
        let stage = try await three(parallel: nil)
        defer { stage.stop() }
        #expect(try await ask(stage, [1], order: false).parallel == 4)
        stage.draws.way = .task
        stage.draws.pending = .max / 2
        _ = try await ask(stage, [1, 2, 3], order: true)
        try await PhoneInboxTests.waitUntil { stage.draws.orders.count == 3 }
        stage.draws.pending = 0
        await stage.idle()
        #expect(stage.draws.orders.count == 3)
    }

    @Test("取消等着的：正在画的照画，等着的不下单、不花钱") func cancels() async throws {
        let stage = try await three(parallel: 1)
        defer { stage.stop() }
        stage.draws.way = .task
        stage.draws.pending = .max / 2
        _ = try await ask(stage, [1, 2, 3], order: true)
        try await PhoneInboxTests.waitUntil { stage.draws.polls > 0 }
        let left = try WindowAPI.decoder.decode(API.Redraws.self, from: try await stage.post(API.cancel, [:]).data)
        #expect(left.drawing.map(\.id) == [1] && left.failed.isEmpty)
        #expect(try await stage.project(2).redraw?.phase == .idle)
        stage.draws.pending = 0
        await stage.idle()
        #expect(stage.draws.orders.count == 1)
        #expect(try await stage.wallIsBlue() == true)
    }

    @Test("价钱只算要新下单的：下过单没等到的接着取，废纸篓里的、没有的不算；没选模型的说清楚") func quotes() async throws {
        let stage = try await three(parallel: nil)
        defer { stage.stop() }
        let when = "'2026-11-10T00:00:00.000Z'"
        try await stage.agent.sql("""
            INSERT INTO github_covers (item_id, asked_at, sent_at, model, task, problem) VALUES (2, \(when), \(when), 'm1', 'task-7', '没等到')
            """)
        _ = try await stage.post(TrashAPI.trash, ["ids": .array([.int(3)]), "trashed": .bool(true)])
        #expect(try await ask(stage, [1, 2, 3, 99], order: false) == .init(count: 1, kept: 1, going: 0, price: 0.24, parallel: 4))
        #expect(try await stage.post(API.batch, ["ids": .array([]), "order": .bool(true)]).status == 400)
        #expect(try await stage.agent.post(API.batch, .object(["ids": .array([.int(1)]), "order": .bool(true)])).status == 403)
        let bare = try await CoverPainterTests.stage(model: false)
        defer { bare.stop() }
        #expect(try await bare.post(API.batch, ["ids": .array([.int(1)]), "order": .bool(false)]).status == 428)
    }

    @Test("接口说太频繁：没收这一单，歇一会儿自己再发；几回都不收才算没画成，一单都没花") func breathes() async throws {
        let stage = try await three(parallel: 2)
        defer { stage.stop() }
        stage.draws.crowds = 3
        _ = try await ask(stage, [1, 2], order: true)
        try await PhoneInboxTests.waitUntil { try await stage.redraws() == .init(drawing: [], failed: []) }
        #expect(stage.draws.orders.count == 2)
        #expect(try await stage.wallIsBlue() == true)
        stage.draws.crowds = .max
        _ = try await stage.draw(3)
        try await PhoneInboxTests.waitUntil { try await !stage.redraws().failed.isEmpty }
        let problem = try #require(try await stage.project(3).redraw?.problem)
        #expect(problem.contains("429"), "\(problem)")
        #expect(stage.draws.orders.count == 2)
    }
}
