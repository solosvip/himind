import Foundation
import Shared
import Testing
@testable import Agent

// 在 himind 里看多集的哔哩哔哩视频（哔哩哔哩这条线第 07 张）：要哪一集给哪一集，点了没下过的才登记、下载、转写。
// 防：光看看就把一集集都登记进资料库（以后补下载把整门课下下来）；没答应下工具就已经登记；下到几成一直不动、把窗口叫醒几百回；
// 整条视频没有了，别的集还写着能放。
@Suite struct BiliPartsTests {
    typealias V = BiliVideoFileTests

    private static func detail(_ site: V.Site, _ part: String? = nil) async throws -> MediaDetail.Video {
        let query = part.map { "&part=\($0)" } ?? ""
        return try JSONDecoder().decode(MediaDetail.Video.self, from: try await site.agent.get("\(MediaDetail.path)?id=1\(query)").data)
    }

    private static func want(_ file: String, tools: Bool = false) -> [String: JSONValue] {
        ["ids": .array([.int(1)]), "file": .string(file)].merging(tools ? ["tools": .bool(true)] : [:]) { $1 }
    }

    @Test("不说第几集给存的时候在看的；说了给那一集的文件名、地址、为什么没字幕。光看不登记")
    func picks() async throws {
        let site = try await V.site(on: false)
        defer { site.stop() }
        try await site.save("parts", page: 2, seconds: 500)
        let now = try await Self.detail(site)
        #expect(now.page == 2 && now.file == "2.mp4" && now.link == "https://www.bilibili.com/video/BV1Fake00002?p=2", "\(now)")
        #expect(now.parts?.map(\.file) == ["1.mp4", "2.mp4", "3.mp4"])
        #expect(now.parts?.map(\.page) == [1, 2, 3] && now.parts?.allSatisfy { $0.state == .remote && $0.seconds == 500 && !$0.title.isEmpty } == true)

        let third = try await Self.detail(site, "3")
        #expect(third.page == 3 && third.file == "3.mp4" && third.state == .remote && third.play.isEmpty && third.transcript == nil, "\(third)")
        #expect(third.player == BiliEmbed.address(video: "BV1Fake00002", page: 3) && third.link == "https://www.bilibili.com/video/BV1Fake00002?p=3")
        #expect(third.uncaptioned == .unopened, "字幕只跟着存的时候在看的那一集来")
        #expect(third.parts == now.parts)
        let first = try await Self.detail(site, "1")
        #expect(first.page == 1 && first.link == nil)
        #expect(try await Self.detail(site, "9").page == 2, "没有这一集：给存的时候在看的")
        #expect(try await site.agent.get("\(MediaDetail.path)?id=1&part=x").status == 400)
        #expect(try site.videos() == ["2.mp4 remote"], "防：看过的都登记了")
    }

    @Test("点没下过的那一集：要下工具的先问，没答应什么都不动；答应了登记、下好，只下这一集，详情放本机那份")
    func downloads() async throws {
        let site = try await V.site(on: false)
        defer { site.stop() }
        try await site.save("parts", page: 2)
        let asked = try await site.post(MediaAPI.download, Self.want("3.mp4"))
        #expect(asked.status == YouTubeToolsAPI.needStatus && asked.body["error"].string == YouTubeToolsAPI.needForBili, "\(asked.body)")
        #expect(try site.videos() == ["2.mp4 remote"], "防：没答应就登记了")

        #expect(try await site.post(MediaAPI.download, Self.want("3.mp4", tools: true)).status == 200)
        await site.agent.downloaded()
        #expect(try site.videos() == ["2.mp4 remote", "3.mp4 done"])
        #expect(site.tools.ran().count == 1 && site.tools.ran()[0].hasSuffix("-- https://www.bilibili.com/video/BV1Fake00002?p=3"), "\(site.tools.ran())")
        let third = try await Self.detail(site, "3")
        #expect(third.state == .done && third.play.hasPrefix("himind://files/item/1/3.mp4"), "\(third)")
        #expect(third.parts?.map(\.state) == [.remote, .remote, .done] && third.progress == nil)
        #expect(try await Self.detail(site).page == 2, "再打开还是存的时候在看的那一集")
        let text = try site.agent.contents(V.partsFolder)
        #expect(text.contains("\n![视频 P3](视频/3.mp4)\n") && text.contains("\n![视频 P2](https://www.bilibili.com/video/BV1Fake00002?p=2)\n"), "\(text)")

        // 重新抓取以后还记得这一集
        #expect(try await site.save("parts", page: 2, action: "refresh") == "updated")
        #expect(try site.videos() == ["2.mp4 remote", "3.mp4 done"])
        #expect(try await site.post(MediaAPI.download, Self.want("8.mp4")).status == 404, "没有这一集")
    }

    @Test("下到几成：画面九成、声音一成；详情和那一行都写着，下完就没有了")
    func progress() async throws {
        let site = try await V.site(on: false)
        defer { site.stop() }
        try await site.save("parts", page: 2, play: site.bili.play(page: 2, cid: 2002))
        site.bili.hold(FakeBiliServer.file(2002, 30_280))
        #expect(try await site.post(MediaAPI.download, Self.want("2.mp4")).status == 200)
        let started = site.agent.agent.library.changes.sequence
        try await PhoneInboxTests.waitUntil { try await Self.detail(site).progress == 90 }
        let now = try await Self.detail(site)
        #expect(now.state == .pending && now.parts?.map(\.progress) == [nil, 90, nil], "\(now)")
        #expect(!site.agent.agent.library.changes.hasChanges(to: [1], since: started), "防：下到几成当成内容变了，同时来的重新抓取写不回去")
        site.bili.release(FakeBiliServer.file(2002, 30_280))
        await site.agent.downloaded()
        #expect(try await Self.detail(site).progress == nil)
        #expect(site.agent.agent.library.biliProgress[BiliPart(id: "BV1Fake00002", page: 2)] == nil)
    }

    @Test("告诉窗口的次数：头一回、隔一秒以上又变了的才说；没变的不说；下完才到一百")
    func tells() {
        let progress = BiliProgress(), part = BiliPart(id: "BV1Fake00002", page: 2), from = ContinuousClock.now
        #expect(progress[part] == nil)
        #expect(progress.hear(0.104, of: part, at: from) && progress[part] == 10)
        #expect(!progress.hear(0.2, of: part, at: from + .milliseconds(300)) && progress[part] == 20, "先记着，不说")
        #expect(!progress.hear(0.2, of: part, at: from + .seconds(2)), "没变")
        #expect(progress.hear(0.21, of: part, at: from + .seconds(2)))
        #expect(progress.hear(1, of: part, at: from + .seconds(4)) && progress[part] == 99, "合好、存好才算下完")
        progress.finish(part)
        #expect(progress[part] == nil)
        // 下载工具先报画面再报声音，各从头报起：并成一条不往回走的
        let shares = BiliShares()
        #expect([0, 0.5, 1, 0, 0.5, 1].map { (shares.next($0) * 100).rounded() } == [0, 45, 90, 90, 95, 100])
    }

    @Test("转写没登记过的那一集：先问工具，答应了登记、临时下声音来转，视频不下")
    func transcribes() async throws {
        let ai = try FakeAIServer.start(), site = try await V.site(on: false)
        defer { site.stop(); ai.stop() }
        try await site.save("parts", page: 2)
        _ = try await site.agent.saveTranscribe(url: ai.base, key: FakeAIServer.key)
        #expect(try await site.agent.startTranscribe(file: "3.mp4").status == YouTubeToolsAPI.needStatus)
        #expect(try site.videos() == ["2.mp4 remote"])
        #expect(try await site.agent.startTranscribe(file: "3.mp4", tools: true).status == 200)
        await site.agent.agent.transcriber.idle()
        let third = try await Self.detail(site, "3")
        #expect(third.transcript?.state == .done && third.uncaptioned == nil && third.state == .remote, "\(third)")
        let second = try await Self.detail(site)
        #expect(second.transcript?.state == .done && second.transcript != third.transcript, "第 2 集还是存的时候带来的字幕（防：文字稿写到别的集上）")
        #expect(try site.agent.contents(V.partsFolder).contains("P3 "))
    }

    @Test("导出没登记过的那一集：现下一份，资料库里不多东西")
    func exports() async throws {
        let site = try await V.site(on: false)
        defer { site.stop() }
        try await site.save("parts", page: 2)
        let library = site.agent.agent.library
        #expect(try await library.biliVideosLeft(.init(ids: [1], file: "3.mp4")) == ["https://www.bilibili.com/video/BV1Fake00002?p=3"], "先问工具要认得它")
        let export = try await library.videoExport(item: 1, file: "3.mp4", lines: 0)
        #expect(export.local == nil && export.remote == "https://www.bilibili.com/video/BV1Fake00002?p=3")
        #expect(try site.videos() == ["2.mp4 remote"])
    }

    @Test("整条视频没有了：下好的照样能放，别的集都写没有了，不给官方播放器")
    func gone() async throws {
        let site = try await V.site(on: false)
        defer { site.stop() }
        try await site.installTools()
        try await site.save("parts", page: 2)
        #expect(try await site.post(MediaAPI.download, Self.want("1.mp4")).status == 200)
        await site.agent.downloaded()
        site.tools.said("ERROR: BV1Fake00002: An extractor error has occurred. (caused by KeyError('bvid'))")
        site.bili.say(62002, about: "BV1Fake00002")
        #expect(try await site.post(MediaAPI.download, Self.want("2.mp4")).status == 200)
        await site.agent.downloaded()
        let now = try await Self.detail(site)
        #expect(now.state == .gone && now.player == nil && now.parts?.map(\.state) == [.done, .gone, .gone], "\(now)")
        #expect(try await Self.detail(site, "1").play.hasPrefix("himind://files/item/1/1.mp4"))
    }
}
