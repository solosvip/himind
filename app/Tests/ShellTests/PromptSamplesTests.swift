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
            segments: [.init(start: 0, end: 5, at: 0, length: 12, line: "纸船漂出港口"), .init(start: 5, end: 10, at: 13, length: 13)],
            media: [.init(role: .video, file: "视频 1.mp4", url: "https://video.twimg.com/ext_tw_video/1/vid/1280x720/a.mp4", width: 1280, height: 720,
                          seconds: 10.5, src: "himind://files/prompt/5/1?v=9a8b7c6d5e4f",
                          frames: [.init(at: 2.5, src: "himind://files/prompt/5/1-0-5000.webp?v=9a8b7c6d5e4f"),
                                   .init(at: 7.75, src: "himind://files/prompt/5/1-5000-10500.webp?v=9a8b7c6d5e4f")]),
                    .init(role: .cover, file: "封面 1.webp", url: "https://pbs.twimg.com/ext_tw_video_thumb/1/pu/img/a.jpg", width: 1280, height: 720,
                          src: "himind://files/prompt/5/2?v=0f1e2d3c4b5a",
                          small: .init(src: "himind://files/prompt/5/2.webp?v=0f1e2d3c4b5a", width: 1280, height: 720)),
                    .init(role: .video, url: "https://video.twimg.com/ext_tw_video/2/vid/1280x720/b.mp4")],
            item: 8, source: "x", author: "编的画师", handle: "tester", url: "https://x.com/tester/status/101",
            published: Date(timeIntervalSince1970: 1_792_656_000), saved: saved, starred: true, folder: "2026-10-22 纸船遇见纸鲸",
            collection: "十二段纸船的提示词", steps: [3])
        let boat = API.Prompt(
            id: 3, kind: .image, category: 4, filed: true, title: "漂在木桌上的纸船", text: "一只[纸船]漂在木桌上，水彩",
            translation: "A paper boat on a wooden table, watercolor", references: -1, slots: [.init(at: 2, length: 4)],
            media: [.init(role: .image, file: "图 1.webp", url: "https://mp.weixin.qq.com/boat.jpg", width: 1200, height: 900,
                          src: "himind://files/prompt/3/1?v=a1b2c3d4e5f6",
                          small: .init(src: "himind://files/prompt/3/1.webp?v=a1b2c3d4e5f6", width: 1160, height: 860)),
                    .init(role: .image, file: "图 2.webp", url: "https://mp.weixin.qq.com/boat.jpg", width: 2400, height: 1800,
                          src: "himind://files/prompt/3/2?v=b1c2d3e4f5a6",
                          small: .init(src: "himind://files/prompt/3/2.webp?v=b1c2d3e4f5a6", width: 2400, height: 1800), sheet: true)],
            source: "wechat", author: "编的公众号", url: "https://mp.weixin.qq.com/s/boat", saved: saved, heard: .picture, folder: "2026-11-10 漂在木桌上的纸船",
            trashed: saved.addingTimeInterval(2 * 86400))
        let bridge = API.Prompt(
            id: 6, kind: .video, category: 12, title: "纸船穿过石桥", text: "0-3s: A [BOAT] drifts\n3-6s: under a bridge", foreign: true,
            chinese: .init(text: "0–3 秒：一只[船]漂着\n3–6 秒：穿过桥下", slots: [.init(at: 8, length: 3, of: 0)],
                           segments: [.init(start: 0, end: 3, at: 0, length: 13), .init(start: 3, end: 6, at: 14, length: 10)]),
            slots: [.init(at: 8, length: 6)], segments: [.init(start: 0, end: 3, at: 0, length: 21), .init(start: 3, end: 6, at: 22, length: 20)],
            source: "x", author: "编的画师", handle: "tester", url: "https://x.com/tester/status/102", saved: saved, folder: "2026-11-10 纸船穿过石桥")
        let harbor = API.Prompt(id: 7, kind: .web, category: 27, title: "纸船港口", line: "能拖着转的纸船港口。", text: "用 Three.js 做一个能拖着转的纸船港口",
                                source: "x", author: "编的画师", handle: "tester", url: "https://x.com/tester/status/103", saved: saved,
                                folder: "2026-11-10 纸船港口")
        let reply = API.Reply(categories: [.init(id: 4, kind: .image, name: "插画"), .init(id: 31, kind: .image, name: "水彩", own: true),
                                           .init(id: 10, kind: .image, name: "其他", rest: true), .init(id: 12, kind: .video, name: "剧情"),
                                           .init(id: 27, kind: .web, name: "三维")],
                              prompts: [film, boat, bridge, harbor],
                              coming: [.init(item: 9, phase: .finding), .init(item: 7, phase: .failed, problem: "密钥不正确")],
                              stopped: "密钥不正确", unset: true, manual: true)
        #expect(try written(reply) == json(sample("prompts")))
        #expect(try json(BridgeMessage.prompts([3, 5])) == json(sample("shellToWeb", "prompts")))

        let sent: [(String, Int, String, String, String?)] = [
            ("requestPrompts", 1020, "GET", API.prompts, nil), ("requestSomePrompts", 1021, "GET", API.prompts + "?ids=3,5", nil),
            ("starPrompt", 1022, "POST", API.star, #"{"id":3,"starred":true}"#), ("retryPrompts", 1023, "POST", API.retry, "{}"),
            ("translatePrompt", 1034, "POST", API.translate, #"{"id":6}"#), ("requestPromptTranslating", 1035, "GET", API.translate + "?id=6", nil),
        ]
        for (name, id, method, path, body) in sent {
            #expect(BridgeMessage.parse(try sample("webToShell", name)) == .request(id: id, method: method, path: path, body: body), "\(name)")
        }
        #expect(try JSONDecoder().decode(API.Starring.self, from: Data(#"{"id":3,"starred":true}"#.utf8)) == .init(id: 3, starred: true))
        #expect(try written(API.Translating(percent: 35)) == json(sample("promptTranslating")))
    }

    @Test("提示词：改题目、换分类、废纸篓、分类表（提示词第 06 张），外框转得过去，写的和后台认的一样；在访达中显示只带编号") func promptEdits() throws {
        typealias API = PromptAPI
        let sent: [(String, Int, String, String)] = [
            ("gatherPromptsBack", 1024, API.gather, #"{"id":7,"back":true}"#), ("titlePrompt", 1025, API.edit, #"{"id":3,"title":"窗台上的纸船"}"#),
            ("movePrompt", 1026, API.edit, #"{"id":3,"category":12}"#), ("trashPrompts", 1027, API.trash, #"{"ids":[3,5],"trashed":true}"#),
            ("purgePrompts", 1028, API.purge, #"{"ids":[3]}"#), ("emptyPromptTrash", 1029, API.purge, #"{"all":true}"#),
            ("addPromptCategory", 1030, API.addCategory, #"{"kind":"image","name":"水彩"}"#),
            ("renamePromptCategory", 1031, API.renameCategory, #"{"id":4,"name":"画出来的"}"#), ("removePromptCategory", 1032, API.removeCategory, #"{"id":4}"#),
        ]
        for (name, id, path, body) in sent {
            #expect(BridgeMessage.parse(try sample("webToShell", name)) == .request(id: id, method: "POST", path: path, body: body), "\(name)")
        }
        func read<Value: Decodable>(_ body: String) throws -> Value { try JSONDecoder().decode(Value.self, from: Data(body.utf8)) }
        #expect(try read(sent[0].3) == API.Pick(id: 7, back: true) && read(sent[1].3) == API.Edit(id: 3, title: "窗台上的纸船"))
        #expect(try read(sent[2].3) == API.Edit(id: 3, category: 12) && read(sent[3].3) == TrashAPI.Trash(ids: [3, 5], trashed: true))
        #expect(try read(sent[4].3) == API.Purge(ids: [3]) && read(sent[5].3) == API.Purge(all: true))
        #expect(try read(sent[6].3) == API.NewCategory(kind: .image, name: "水彩") && read(sent[7].3) == API.CategoryName(id: 4, name: "画出来的"))
        #expect(BridgeMessage.parse(try sample("webToShell", "revealPrompt")) == .reveal(id: 1033, what: .prompt(3)))
    }

    @Test("更换图片（提示词第 13 张）：能换成哪几张、换上拼图里的一格，后台写的、认的都和样例一样，外框转得过去") func promptPictures() throws {
        typealias API = PromptAPI
        let sheet = "https://pbs.twimg.com/media/boats.jpg", drawn = "himind://files/item/8/2.webp?v=c3d4e5f6a7b8"
        let tile = API.Tile(x: 12, y: 8, width: 580, height: 440)
        let film = API.Choice(url: "https://video.twimg.com/ext_tw_video/1/vid/1280x720/a.mp4", film: true, src: "himind://files/item/8/4.webp?v=d4e5f6a7b8c9",
                              width: 1280, height: 720, current: true)
        let bare = API.Choice(url: "https://video.twimg.com/ext_tw_video/2/vid/640x480/b.mp4", film: true, bare: true,
                              src: "himind://files/item/8/6.mp4?v=e5f6a7b8c9d0", width: 640, height: 480)
        let pictures = API.Pictures(choices: [.init(url: sheet, tile: tile, src: drawn, width: 1200, height: 900),
                                              .init(url: sheet, src: drawn, width: 1200, height: 900), film, bare], missing: 2)
        #expect(try written(pictures) == json(sample("promptPictures")))
        let asked = BridgeMessage.parse(try sample("webToShell", "requestPromptPictures"))
        #expect(asked == .request(id: 1036, method: "GET", path: API.pictures + "?id=5", body: nil))
        let body = #"{"id":5,"url":"\#(sheet)","tile":{"x":12,"y":8,"width":580,"height":440}}"#
        #expect(BridgeMessage.parse(try sample("webToShell", "swapPromptPicture")) == .request(id: 1037, method: "POST", path: API.pictures, body: body))
        #expect(try JSONDecoder().decode(API.Swap.self, from: Data(body.utf8)) == .init(id: 5, url: sheet, tile: tile))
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
        #expect(!WindowAPI.forwarded.contains(API.place), "路径只给外框，网页只说编号")
    }
}
