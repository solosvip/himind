import Foundation
import Testing
@testable import Agent

// 网页带来的播放地址认哪一份、挑哪一档（哔哩哔哩这条线第 06 张，BiliPlays）。
// 防：上一条视频的地址拿来下这一条；交来的地址指到本机、局域网也去要；挑到放不了的 AV1、颜色不对的 HDR；失效了还用。
@Suite struct BiliPlaysTests {
    static let part = BiliPart(id: "BV1Fake00001", page: 1)

    static func video() throws -> BiliVideo { try BiliVideo(BiliCollectTests.samples["single"]["raw"]) }

    static func stream(_ id: Int, _ codecs: String, _ url: String) -> JSONValue {
        .object(["id": .int(Int64(id)), "codecs": .string(codecs), "urls": .array([.string(url)])])
    }

    static func url(_ file: Int, cid: Int = 1001, host: String = "upos-sz-fake.bilivideo.com", hours: Double = 2) -> String {
        "https://\(host)/upgcxcode/01/10/\(cid)/\(cid)_nb2-1-\(file).m4s?deadline=\(Int(TestAgent.now.addingTimeInterval(hours * 3600).timeIntervalSince1970))"
    }

    static func play(_ video: [JSONValue], audio: [JSONValue]? = nil, cid: Int = 1001, accept: [Int64] = [80]) async throws -> BiliPlays.Play? {
        let plays = BiliPlays(now: { TestAgent.now })
        let sound = audio ?? [stream(30_216, "mp4a.40.2", url(30_216)), stream(30_280, "mp4a.40.2", url(30_280))]
        await plays.keep(.object(["page": .int(1), "cid": .int(Int64(cid)), "accept": .array(accept.map(JSONValue.int)),
                                  "video": .array(video), "audio": .array(sound)]), for: try Self.video())
        return await plays.play(for: part)
    }

    @Test("挑最清楚的一档，同样清楚先 H.264；AV1、HDR 不要；声音挑码率最高的 AAC")
    func picks() async throws {
        let play = try #require(try await Self.play([
            Self.stream(125, "hvc1.2.4.L156", Self.url(125)), Self.stream(120, "av01.0.12M.08", Self.url(120)),
            Self.stream(80, "hev1.1.6.L150", Self.url(30_077)), Self.stream(80, "avc1.640032", Self.url(30_080)),
            Self.stream(64, "avc1.64001F", Self.url(30_064)),
        ]))
        #expect(play.picture.map(\.absoluteString) == [Self.url(30_080)] && play.sound.map(\.absoluteString) == [Self.url(30_280)])
        #expect(!play.limited)
        #expect(play.until == TestAgent.now.addingTimeInterval(2 * 3600 - BiliPlays.margin))
    }

    @Test("没登录只给低清、页面上写着还有更清楚的：记着")
    func limited() async throws {
        #expect(try await Self.play([Self.stream(32, "avc1.64001E", Self.url(30_032))], accept: [116, 80, 64, 32])?.limited == true)
        #expect(try await Self.play([Self.stream(80, "avc1.640032", Self.url(30_080))], accept: [116, 80])?.limited == false, "大会员才有的不算")
    }

    @Test("不是这一集的、指到本机和局域网的、快失效的、有声音却一档都用不了的：当没给")
    func refuses() async throws {
        let good = Self.stream(80, "avc1.640032", Self.url(30_080))
        #expect(try await Self.play([good]) != nil, "（检查自己的准备）")
        #expect(try await Self.play([good], cid: 2001) == nil, "写的编号和这条视频的对不上")
        #expect(try await Self.play([Self.stream(80, "avc1.640032", Self.url(30_080, cid: 2001))]) == nil, "防：文件是上一条视频的")
        #expect(try await Self.play([Self.stream(80, "avc1.640032", Self.url(30_080, hours: 0.05))]) == nil)
        #expect(try await Self.play([good], audio: [Self.stream(30_251, "flac", Self.url(30_251))]) == nil, "防：存下没声音的")
        #expect(try await Self.play([good], audio: [])?.sound.isEmpty == true, "本来就没有声音的照下")
        for host in ["127.0.0.1", "192.168.1.1", "localhost", "nas.local", "10.0.0.2:8082"] {
            #expect(try await Self.play([Self.stream(80, "avc1.640032", Self.url(30_080, host: host))]) == nil, "防：照交来的地址去连 \(host)")
        }
        #expect(!BiliPlays.isOpen(URL(string: "http://upos-sz-fake.bilivideo.com/1.m4s")!))
    }

    @Test("放在别处的服务器也认、带着端口也行；几处都有的先向哔哩哔哩自己的要（防：服务器换个名字，就悄悄当成没给、去下工具）")
    func elsewhere() async throws {
        let edge = Self.url(30_080, host: "fake01.edge.mountaintoys.cn:4483"), home = Self.url(30_080)
        #expect(try await Self.play([Self.stream(80, "avc1.640032", edge)])?.picture.map(\.absoluteString) == [edge])
        let both: JSONValue = .object(["id": .int(80), "codecs": .string("avc1.640032"), "urls": .array([.string(edge), .string(home)])])
        #expect(try await Self.play([both])?.picture.map(\.absoluteString) == [home, edge])
    }

    @Test("用过不灵的丢掉；时间过了的不给")
    func expires() async throws {
        let clock = TestClock()
        let plays = BiliPlays(now: { clock.date })
        let given: JSONValue = .object(["page": .int(1), "cid": .int(1001), "audio": .array([]),
                                        "video": .array([Self.stream(80, "avc1.640032", Self.url(30_080))])])
        await plays.keep(given, for: try Self.video())
        #expect(await plays.play(for: Self.part) != nil)
        await plays.drop(Self.part)
        #expect(await plays.play(for: Self.part) == nil)
        await plays.keep(given, for: try Self.video())
        clock.advance(hours: 2)
        #expect(await plays.play(for: Self.part) == nil)
    }

    @Test("一集的地址只认自己写出来的那种")
    func address() {
        #expect(Self.part.address == "https://www.bilibili.com/video/BV1Fake00001?p=1" && BiliPart(Self.part.address) == Self.part)
        for wrong in ["https://www.bilibili.com/video/BV1Fake00001", "https://www.bilibili.com/video/BV1Fake00001?p=0",
                      "http://www.bilibili.com/video/BV1Fake00001?p=1",
                      "https://www.bilibili.com/video/BV1Fake00001?p=1&t=3", "https://example.com/video/BV1Fake00001?p=1"] {
            #expect(BiliPart(wrong) == nil, "\(wrong)")
        }
        #expect(BiliPlays.cid(of: URL(string: "https://a.bilivideo.com/x/191557669-1-30066.m4s")!) == 191_557_669)
        #expect(BiliPlays.cid(of: URL(string: "https://a.bilivideo.com/x/video.m4s")!) == nil)
    }
}
