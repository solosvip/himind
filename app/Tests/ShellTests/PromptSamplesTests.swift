import Foundation
import Shared
import Testing
@testable import Shell

// 整理提示词（提示词第 01 张）的消息样例。和 WindowMessageSamplesTests 同一组、同一份样例。
extension WindowMessageSamplesTests {
    @Test("提示词那一页：整份名单照样例写，没有的不写；变了哪几条告诉网页；要名单、标星、重试，外框转得过去") func promptPage() throws {
        typealias API = PromptAPI
        let saved = Date(timeIntervalSince1970: 1_794_272_400)
        let film = API.Prompt(
            id: 5, kind: .video, category: 12, title: "纸船遇见纸鲸", text: "0-5s: 纸船漂出港口\n5-10s: 遇见一头纸鲸", model: "Seedance 2.5",
            segments: [.init(start: 0, end: 5, at: 0, length: 12), .init(start: 5, end: 10, at: 13, length: 13)],
            media: [.init(role: .video, file: "视频 1.mp4", url: "https://video.twimg.com/ext_tw_video/1/vid/1280x720/a.mp4", width: 1280, height: 720,
                          seconds: 10.5, src: "himind://files/prompt/5/1?v=9a8b7c6d5e4f",
                          frames: [.init(at: 2.5, src: "himind://files/prompt/5/1-0-5000.webp?v=9a8b7c6d5e4f"),
                                   .init(at: 7.75, src: "himind://files/prompt/5/1-5000-10500.webp?v=9a8b7c6d5e4f")]),
                    .init(role: .cover, file: "封面 1.webp", url: "https://pbs.twimg.com/ext_tw_video_thumb/1/pu/img/a.jpg", width: 1280, height: 720,
                          src: "himind://files/prompt/5/2?v=0f1e2d3c4b5a",
                          small: .init(src: "himind://files/prompt/5/2.webp?v=0f1e2d3c4b5a", width: 1280, height: 720)),
                    .init(role: .video, url: "https://video.twimg.com/ext_tw_video/2/vid/1280x720/b.mp4")],
            item: 8, source: "x", author: "编的画师", handle: "tester", url: "https://x.com/tester/status/101",
            published: Date(timeIntervalSince1970: 1_792_656_000), saved: saved, starred: true, folder: "2026-10-22 纸船遇见纸鲸")
        let boat = API.Prompt(
            id: 3, kind: .image, category: 4, title: "漂在木桌上的纸船", text: "一只[纸船]漂在木桌上，水彩", translation: "A paper boat on a wooden table, watercolor",
            references: -1, slots: [.init(at: 2, length: 4)],
            media: [.init(role: .image, file: "图 1.webp", url: "https://mp.weixin.qq.com/boat.jpg", width: 1200, height: 900,
                          src: "himind://files/prompt/3/1?v=a1b2c3d4e5f6",
                          small: .init(src: "himind://files/prompt/3/1.webp?v=a1b2c3d4e5f6", width: 1160, height: 860))],
            source: "wechat", author: "编的公众号", url: "https://mp.weixin.qq.com/s/boat", saved: saved, heard: .picture, folder: "2026-11-10 漂在木桌上的纸船")
        let reply = API.Reply(categories: [.init(id: 4, kind: .image, name: "插画"), .init(id: 12, kind: .video, name: "剧情")], prompts: [film, boat],
                              coming: [.init(item: 9, phase: .finding), .init(item: 7, phase: .failed, problem: "密钥不正确")],
                              stopped: "密钥不正确", unset: true, manual: true)
        #expect(try written(reply) == json(sample("prompts")))
        #expect(try json(BridgeMessage.prompts([3, 5])) == json(sample("shellToWeb", "prompts")))

        let sent: [(String, Int, String, String, String?)] = [
            ("requestPrompts", 1020, "GET", API.prompts, nil), ("requestSomePrompts", 1021, "GET", API.prompts + "?ids=3,5", nil),
            ("starPrompt", 1022, "POST", API.star, #"{"id":3,"starred":true}"#), ("retryPrompts", 1023, "POST", API.retry, "{}"),
        ]
        for (name, id, method, path, body) in sent {
            #expect(BridgeMessage.parse(try sample("webToShell", name)) == .request(id: id, method: method, path: path, body: body), "\(name)")
        }
        #expect(try JSONDecoder().decode(API.Starring.self, from: Data(#"{"id":3,"starred":true}"#.utf8)) == .init(id: 3, starred: true))
    }

    @Test("整理提示词：整理到哪了，后台写出来的和样例一样，没有的不写；网页点整理、问到哪了，外框转得过去，试跑的那条不转") func prompts() throws {
        typealias API = PromptAPI
        #expect(try written(API.Gathering(phase: .done, made: 3, missed: 1)) == json(sample("gathering")))
        #expect(try written(API.Gathering(phase: .done, made: 0, missed: 0, none: "只讲了思路，没有给出全文")) == json(sample("gatheringNone")))
        #expect(try written(API.Gathering(phase: .waiting, problem: "模型繁忙，稍后自动继续")) == json(sample("gatheringHeld")))

        let sent: [(String, Int, String, String, String?)] = [
            ("gatherPrompts", 1018, "POST", API.gather, #"{"id":7}"#), ("requestGathering", 1019, "GET", API.gathering + "?id=7", nil),
        ]
        for (name, id, method, path, body) in sent {
            #expect(BridgeMessage.parse(try sample("webToShell", name)) == .request(id: id, method: method, path: path, body: body), "\(name)")
        }
        #expect(API.forwarded.isSubset(of: WindowAPI.forwarded), "防：后台加了路，外框没放行")
        #expect(!WindowAPI.forwarded.contains(API.trial), "防：窗口里也能叫试跑，花了钱还看不到结果")
    }
}
