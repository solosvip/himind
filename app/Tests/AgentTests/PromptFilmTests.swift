import AVFoundation
import Foundation
import Shared
import Testing
@testable import Agent

/// 视频提示词摊成胶片要的几样（提示词第 03 张）：字里写的时间段自己认得出，照它剪成几截、要哪几格画面，窗口要到哪格才截哪格。内容全是编的。
@Suite struct PromptFilmTests {
    typealias G = PromptGatherTests
    typealias P = PromptPageTests
    typealias L = ListFixtures
    typealias Model = PromptModel

    @Test("字里写的时间段，各种写法都认；外面那层、又提一遍的不算；时长、个数、不从头起的不是", arguments: [
        ("0-3s: 纸船出港\n3-8s: 遇见纸鲸", [[0.0, 3], [3, 8]]),
        ("SHOT 1 (0–5 seconds): a boat\nSHOT 2 (5–10 seconds): a whale", [[0, 5], [5, 10]]),
        ("- **0:00–0:01** — wide\n- **0:01–0:03.5** — close", [[0, 1], [1, 3.5]]),
        ("第1镜 0–2s\n纸船出港\n\n第2镜 2–6s\n遇见纸鲸", [[0, 2], [2, 6]]),
        ("全片九秒。0-4秒：纸船出港；5-9秒：遇见纸鲸。", [[0, 4], [5, 9]]),
        ("傍晚的港口。0到3秒，纸船出港，水声轻。3到7秒，遇见纸鲸。7到10秒，靠岸。", [[0, 3], [3, 7], [7, 10]]),
        ("A paper boat (0-3s) leaves the port, then (3-8s) meets a whale", [[0, 3], [3, 8]]),
        ("第1段（0-15秒）\n0-3秒：出港\n3-15秒：航行\n第2段（15-30秒）\n靠岸", [[0, 3], [3, 15], [15, 30]]),
        ("[0:00 - 0:58] 航行\n[0:58 - 1:05] 靠岸", [[0, 58], [58, 65]]),
        ("1. 0s-3s 出港\n2. 3s-8s 靠岸\n\n慢一点的：\n0-3s 出港\n3-8s 靠岸", [[0, 3], [3, 8]]),
        ("每个镜头 2-3 秒：切得快；总长 10-15 秒：别拖。", []),
        ("- 0-3 shots\n- 3-5 shots", []), ("0-3s: 只有一段", []), ("10-15s: 航行\n15-20s: 靠岸", []),
    ] as [(String, [[Double]])]) func reads(_ text: String, _ wanted: [[Double]]) {
        #expect(PromptBeats.read(text).map { [$0.from, $0.to] } == wanted)
    }

    @Test("每段的字到下一段为止，它前面的记号不算；时间自己占一行的带上后面那段；最后到空一行为止。模型标错了的照字里的，不为它再问；一段都没标的再问一回，要它写每段在演什么") func words() throws {
        func parts(_ text: String) -> [String] {
            let scalars = Array(text.unicodeScalars), beats = PromptBeats.read(text)
            return zip(beats, PromptBeats.ends(beats.map(\.at), in: scalars)).map { beat, end in
                var part = String.UnicodeScalarView()
                part.append(contentsOf: scalars[beat.at..<end])
                return String(part)
            }
        }
        #expect(parts("- 0-3s: 纸船出港🐳\n- 3-8s: 靠岸。\n\n不要水印") == ["0-3s: 纸船出港🐳", "3-8s: 靠岸。"])
        #expect(parts("0-3s: 纸船出港\n\n3-8s: 靠岸") == ["0-3s: 纸船出港", "3-8s: 靠岸"], "防：隔着空行的，后一段前头多带一个换行")
        #expect(parts("**第1镜 0–3s**\n\n纸船出港\n\n**第2镜 3–8s**\n\n靠岸\n\n不要水印") == ["**第1镜 0–3s**\n\n纸船出港", "**第2镜 3–8s**\n\n靠岸"])

        // 两段中间夹着一大篇说明的：前一段只到空一行，后面那篇不算它演的
        let preface = String(repeating: "第二段片子单独发，画幅、光、颜色都照前面的来。", count: 30)
        #expect(parts("0-3s: 纸船出港\n3-6s: 遇见纸鲸\n\n\(preface)\n\n6-9s: 靠岸\n9-12s: 下船") == ["0-3s: 纸船出港", "3-6s: 遇见纸鲸", "6-9s: 靠岸", "9-12s: 下船"])

        typealias A = PromptAnswerTests
        let text = try A.text()
        func film(_ segments: JSONValue, _ words: String = A.film) throws -> PromptAnswer {
            try A.read([.init(words, kind: "video", category: "剧情", more: ["videos": Model.numbers(1), "segments": segments])], of: text)
        }
        let backwards = Model.segments((3, 8, "0-3s: A tiny"), (0, 3, "3-8s: The boat"))
        let unfound = Model.segments((0, 3, "0-3s: 没有的字"), (3, 8, "3-8s: The boat"))
        for segments in [Model.segments(), backwards, unfound] {
            let answer = try film(segments)
            let one = try #require(answer.found.first)
            #expect(one.segments.map { [$0.start, $0.end] } == [[0, 3], [3, 8]], "\(answer)")
            #expect(answer.troubles.count == (one.segments.contains { $0.line == nil } ? 1 : 0), "\(answer.troubles)")
            #expect(one.segments.first.map { A.part(one.text, .init(at: $0.at, length: $0.length)) } == "0-3s: A tiny boat drifts past the [desk lamp].")
        }
        let wrong = try film(Model.segments((3, 8, "一只纸船"), (0, 3, "停在窗台上")), "一只纸船停在窗台上，水彩，暖色调")
        #expect(wrong.found.first?.segments.isEmpty == true && wrong.troubles.first?.contains("第 2 个时间段的秒数没有接着往后走") == true, "\(wrong.troubles)")
    }

    @Test("模型标的时间段：从时间那几个字报起的，前面的标号归自己这一段；几个镜头各从 0 秒写起的接着往后加；外面套着的那层不算") func marks() throws {
        typealias A = PromptAnswerTests
        func film(_ words: String, _ segments: JSONValue) throws -> (spans: [[Double]], words: [String]) {
            let answer = try A.read([.init(words, kind: "video", category: "剧情", more: ["segments": segments])], of: A.text(words))
            #expect(answer.troubles.isEmpty, "\(answer.troubles)")
            let one = try #require(answer.found.first)
            return (one.segments.map { [$0.start, $0.end] }, one.segments.map { A.part(one.text, .init(at: $0.at, length: $0.length)) })
        }
        let labelled = try film("SHOT 1 (0-5 seconds): a paper boat\n- **Shot 2** (5-10 seconds): a paper whale",
                                Model.segments((0, 5, "0-5 seconds): a"), (5, 10, "5-10 seconds): a")))
        #expect(labelled.words == ["SHOT 1 (0-5 seconds): a paper boat", "**Shot 2** (5-10 seconds): a paper whale"], "\(labelled.words)")
        let anew = try film("镜头一\n0-3s: 纸船出港\n3-6s: 纸船航行\n镜头二\n0-4s: 遇见纸鲸\n4-6s: 纸船靠岸",
                            Model.segments((0, 3, "0-3s: 纸船出港"), (3, 6, "3-6s: 纸船航行"), (0, 4, "0-4s: 遇见纸鲸"), (4, 6, "4-6s: 纸船靠岸")))
        #expect(anew.spans == [[0, 3], [3, 6], [6, 10], [10, 12]])
        let nested = try film("第1段（0-15秒）\n0-3秒：纸船出港\n3-15秒：纸船航行\n第2段（15-30秒）\n纸船靠岸",
                              Model.segments((0, 15, "第1段（0-15秒"), (0, 3, "0-3秒：纸船"), (3, 15, "3-15秒：纸船"), (15, 30, "第2段（15-30秒")))
        #expect(nested.spans == [[0, 3], [3, 15], [15, 30]] && nested.words.first == "0-3秒：纸船出港", "\(nested)")
    }

    @Test("剪成几截：中间空的归前一段，头上、尾上没写的另剪一截，开头落在视频外面的不算，剩不到两段不剪；一格 16:9 是 5 秒，竖的、短的格子多，太长的只分 18 格") func spans() {
        func cuts(_ seconds: Double, _ list: (Double, Double)...) -> [[Double]] {
            PromptFrames.cuts(seconds, list.map { .init(start: $0.0, end: $0.1, at: 0, length: 1) }).map { [$0.lowerBound, $0.upperBound] }
        }
        #expect(cuts(8, (0, 3), (3, 8)) == [[0, 3], [3, 8]])
        #expect(cuts(9.4, (0.2, 4), (5, 9)) == [[0, 5], [5, 9.4]])
        #expect(cuts(12, (1, 4), (4, 8)) == [[0, 1], [1, 4], [4, 8], [8, 12]])
        #expect(cuts(5, (0, 3), (3, 8), (8, 12)) == [[0, 3], [3, 5]])
        #expect(cuts(3.1, (0, 3), (3, 8)) == [[0, 3.1]])

        func spans(_ seconds: Double, _ width: Int = 1280, _ height: Int = 720, _ list: (Double, Double)...) -> [Range<Int>] {
            PromptFrames.spans(seconds: seconds, width: width, height: height, segments: list.map { .init(start: $0.0, end: $0.1, at: 0, length: 1) })
        }
        #expect(spans(30) == (0..<6).map { ($0 * 5000)..<(($0 + 1) * 5000) })
        #expect(spans(30, 720, 1280).count == 19 && spans(4).count == 6 && spans(600).count == 18 && spans(0).isEmpty)
        let uneven = spans(30, 1280, 720, (0, 1), (1, 30))
        #expect(uneven.count == 7 && uneven.first == 0..<1000 && uneven.last?.upperBound == 30_000)
        #expect(zip(uneven, uneven.dropFirst()).allSatisfy { $0.upperBound == $1.lowerBound })
    }

    @Test("电脑忙，解码器一时都占着：隔一会儿再截两回；别的毛病不白试") func busy() async {
        func tried(failing: Int, _ code: AVError.Code) async -> (times: Int, made: String?) {
            var times = 0
            let made = try? await PromptFrames.patiently([.zero, .zero, .zero]) {
                times += 1
                if times <= failing { throw AVError(code) }
                return "画面"
            }
            return (times, made)
        }
        #expect(await tried(failing: 2, .decoderTemporarilyUnavailable) == (3, "画面"))
        #expect(await tried(failing: 9, .decoderTemporarilyUnavailable) == (3, nil))
        #expect(await tried(failing: 9, .decoderNotFound) == (1, nil))
    }

    @Test("一格格画面：窗口要到哪格才截哪格，截的就是那几秒，截过的存着；名单里没有的、版本不对的、不是视频的不给") func frames() async throws {
        let images = try FakeImageServer.start()
        defer { images.stop() }
        let words = "0-2s: 红的纸船\n2-4s: 绿的纸船\n4-6s: 蓝的纸船"
        let agent = try await G.start(Model(.init(words, kind: "video", category: "剧情", more: ["videos": Model.numbers(1)])))
        defer { agent.stop() }
        let video = L.video(poster: images.url("/photo/640x360.jpg"), variants: [(images.url("/scene/640x360/a.mp4"), 900_000)], milliseconds: 6000)
        let item = try await G.save(agent, [L.tweet("100", media: [video]).setting(["legacy", "full_text"], .string(words))])
        #expect(try await G.gather(agent, item).made == 1)
        await agent.downloaded()
        await agent.agent.promptGatherer.wake()
        await agent.agent.promptGatherer.idle()

        let film = try #require(try await P.reply(agent).prompts.first)
        try #require(film.media.map(\.role) == [.video, .cover] && film.segments.count == 3)
        let frames = try #require(film.media[0].frames), cache = agent.library.appending(path: "缓存/提示词小图/\(film.id)")
        func kept() -> Int { (try? FileManager.default.contentsOfDirectory(atPath: cache.path).count) ?? 0 }
        #expect(film.media[0].seconds.map { abs($0 - 6) < 0.1 } == true && film.media[1].frames == nil && frames.count == 9 && kept() == 0)
        for (index, frame) in frames.enumerated() {
            let reply = try await P.file(agent, frame.src)
            #expect(reply.http.statusCode == 200 && reply.http.mimeType == "image/webp")
            let image = try ImageCoder.decode(reply.data), pixel = try ImageCoder.pixels(of: image, width: 1, height: 1).prefix(3)
            #expect(pixel.firstIndex(of: pixel.max()!) == index / 3, "第 \(frame.at) 秒：\(Array(pixel))")
            #expect(frame.at > Double(index / 3) * 2 && frame.at < Double(index / 3) * 2 + 2)
        }
        #expect(kept() == 9)
        let first = frames[0].src
        let wrong = [first.replacing("/1-0-", with: "/1-1-"), first.replacing("/1-0-", with: "/2-0-"), String(first.prefix { $0 != "?" }) + "?v=old"]
        for address in wrong { #expect(try await P.file(agent, address).http.statusCode == 404, "\(address)") }
        #expect(kept() == 9)
    }
}
