import Foundation
import Shared
import Testing
@testable import Agent

// 转文字的检查（TranscribeTests、TranscribeWhenTests、TranscribeTidyTests）共用的几步：像设置页那样存服务、像详情那样点「转写」「校对」，
// 读详情里视频转到哪了。
extension TestAgent {
    /// 像设置页那样存网上的服务（when、tidy 不写就不动「什么时候转」「自动校对」）
    func saveTranscribe(url: String, model: String = FakeAIServer.model, key: String?, when: TranscribeAPI.When? = nil, tidy: Bool? = nil,
                        translate: Bool? = nil, engine: TranscribeAPI.Engine? = .online) async throws -> Reply {
        let body = try JSONEncoder().encode(TranscribeAPI.Draft(engine: engine, url: url, model: model, key: key, when: when, tidy: tidy, translate: translate))
        return try await send("POST", TranscribeAPI.settings, body: body, origin: nil)
    }

    /// 分给「校对」的那个模型叫什么（整理好了记的就是它，待定第 29 张）
    static let tidyModel = "假模型"

    /// 像设置「AI 模型」那样加一个指着假 AI 服务的模型，分给「校对」
    func useTidyModel(_ ai: FakeAIServer) async throws {
        let added = try await send("POST", AIModelAPI.models, body: try JSONValue.object(["name": .string(Self.tidyModel), "url": .string(ai.base),
                                                                                        "model": .string(FakeAIServer.model), "key": .string(FakeAIServer.key)]).encoded(),
                                   origin: nil)
        let id = try #require(added.body["models"].array?.last?["id"].string)
        _ = try await send("POST", AIModelAPI.use, body: try JSONValue.object(["feature": .string("tidyTranscript"), "model": .string(id)]).encoded(), origin: nil)
    }

    /// 分给「外文翻译」的那个模型叫什么（翻好了记的就是它，待定第 29 张）
    static let translateModel = "翻译模型"

    /// 像设置「AI 模型」那样再加一个指着假 AI 服务的模型，分给「外文翻译」
    func useTranslateModel(_ ai: FakeAIServer) async throws {
        let added = try await send("POST", AIModelAPI.models, body: try JSONValue.object(["name": .string(Self.translateModel), "url": .string(ai.base),
                                                                                        "model": .string(FakeAIServer.model), "key": .string(FakeAIServer.key)]).encoded(),
                                   origin: nil)
        let id = try #require(added.body["models"].array?.last?["id"].string)
        _ = try await send("POST", AIModelAPI.use, body: try JSONValue.object(["feature": .string("translate"), "model": .string(id)]).encoded(), origin: nil)
    }

    /// 详情的文字稿卡片里点「翻译」（待定第 29 张）
    func translateTranscript(id: Int64 = 1, file: String = "2.mp4", origin: String? = nil) async throws -> Reply {
        try await send("POST", TranslateAPI.transcript, body: try JSONEncoder().encode(TranscribeAPI.Request(id: id, file: file)), origin: origin)
    }

    /// 详情里点「校对」「重试」
    func startTidy(id: Int64 = 1, file: String = "2.mp4") async throws -> Reply {
        try await send("POST", TranscribeAPI.tidy, body: try JSONEncoder().encode(TranscribeAPI.Request(id: id, file: file)), origin: nil)
    }

    func transcribeSettings() async throws -> TranscribeAPI.Settings {
        try WindowAPI.decoder.decode(TranscribeAPI.Settings.self, from: try await get(TranscribeAPI.settings).data)
    }

    /// 详情里点「转写」
    func startTranscribe(id: Int64 = 1, file: String = "2.mp4", tools: Bool? = nil) async throws -> Reply {
        try await send("POST", TranscribeAPI.start, body: try JSONEncoder().encode(TranscribeAPI.Request(id: id, file: file, tools: tools)), origin: nil)
    }

    /// 第一条里的第一个视频
    func detailVideo(id: Int64 = 1) async throws -> ItemDetail.Medium.Video? {
        try await videos(id: id).first
    }

    /// 这一条里所有的视频，照详情里的先后（第一条、推文串、评论）
    func videos(id: Int64 = 1) async throws -> [ItemDetail.Medium.Video] {
        let detail = try WindowAPI.decoder.decode(ItemDetail.Detail.self, from: try await get("\(ItemDetail.path)?id=\(id)").data)
        func all(_ comments: [ItemDetail.Comment]) -> [ItemDetail.Post] { comments.flatMap { [$0.post] + all($0.replies) } }
        return ([detail.root] + detail.thread + all(detail.comments)).flatMap { $0.media.compactMap(\.video) }
    }

    func transcript(id: Int64 = 1) async throws -> ItemDetail.Transcript? {
        try await detailVideo(id: id)?.transcript
    }

    /// 等下好视频以后自动排上的转文字转完：库里没有排着、在转的，转文字也闲下来。
    /// 下好时当场记上「要转」，叫醒转文字却是另起的小任务（AgentService 里 transcriptionBell）：只等 transcriber.idle()
    /// 会在它被叫醒之前就回来，挤的时候问到的还没转（待定第 191 张）。要的是「排着」「没转」的别用它，等不到会报没过。
    func transcribed() async throws {
        for _ in Patience() {
            await agent.transcriber.idle()
            if try rows("SELECT COUNT(*) FROM transcriptions WHERE state IN ('queued', 'running')") == [[.integer(0)]] { return }
            try await Task.sleep(for: .milliseconds(50))
        }
        Issue.record("\(Patience.ranOut)转完")
    }
}
