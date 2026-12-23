import Foundation
import Shared
import Testing
@testable import Agent

// 转文字不只认 X（视频转文字第 07 张）：抖音的视频、小红书的视频笔记、公众号文章里的视频也照同一套转：照各来源的适配器列出的视频
// （SourceAdapter.speechVideos）排队、找声音，转好的写进 内容.md 的「视频文字」（抖音、小红书在视频下面、评论上面，公众号在正文后面），
// 关键词、按意思都搜得到；选了「下载完视频马上转」的下好就转。假的语音识别服务、会说话的 3 秒假视频，不连抖音、小红书、微信。
// 防：别的来源点「转文字」说「此来源暂不支持转写」；转好了 内容.md 里没有、搜不到；重新抓取把视频文字冲掉；整理时跟模型说视频在 X 的推文里。
@Suite struct TranscribeSourcesTests {
    typealias D = FakeDouyin
    static let section = "## 视频文字\n\n[00:00] 第 1 段\n[00:01] 第 2 段\n[00:02] 第 3 段\n"

    /// 抖音的视频从假服务的 /talk/ 取（会说话的那段）
    static func douyin(_ server: FakeImageServer) async throws -> TestAgent {
        try await TestAgent.start(downloadMedia: false, transcribeChunk: 1, sources: D.sources(playHost: server.url("/talk/1080x1920/")))
    }

    @Test("抖音：存好的视频点「转文字」就转；内容.md 在视频下面、评论上面写「视频文字」，关键词搜得到，按意思搜的正文多一块；重新抓取不丢")
    func douyin() async throws {
        let (ai, server) = (try FakeAIServer.start(), try FakeImageServer.start())
        defer { ai.stop(); server.stop() }
        let agent = try await Self.douyin(server)
        defer { agent.stop() }
        try await agent.agent.library.setMediaDownload(.init(enabled: true, images: [], videos: [Source.douyin.id]))
        #expect(try await agent.post("/v1/collect", D.collect()).body["status"].string == "accepted")
        await agent.downloaded()
        let id = try #require(try agent.rows("SELECT id FROM items").first?.first?.integer)
        _ = try await agent.saveTranscribe(url: ai.base, key: FakeAIServer.key)

        let queued = try await agent.startTranscribe(id: id, file: DouyinContents.video)
        #expect(queued.status == 200, "防：抖音点了说「此来源暂不支持转写」：\(queued.body)")
        await agent.agent.transcriber.idle()
        #expect(ai.heard.map(\.file) == ["1.m4a", "2.m4a", "3.m4a"])
        #expect(server.requests("/talk/1080x1920/" + D.videoUri) == 1, "存的时候下了一回，转的时候用本机那份，不再去取")
        let folder = DouyinDownloadTests.folder
        let text = try agent.contents(folder)
        #expect(text.contains("![视频](视频/2.mp4)\n\n" + Self.section + "\n## 评论\n"), "\(text)")
        #expect(try await TranscribeTests().search(agent, "第 2 段") == [id])
        let item = agent.library.appending(path: folder, directoryHint: .isDirectory)
        let raw = try JSONValue.parse(Data(contentsOf: item.appending(path: Library.rawDataFile)))
        let adapter = DouyinAdapter(playHost: server.url("/talk/1080x1920/"))
        let passages = try adapter.contents(raw, saved: Date(), timeZone: .current, annotations: .read(in: item)).passages
        #expect(passages.contains { $0.text.contains("第 1 段\n第 2 段\n第 3 段") }, "按意思搜：视频文字是正文的一块")

        #expect(try await agent.post("/v1/collect", D.collect("refresh")).body["status"].string == "updated")
        await agent.downloaded()
        #expect(try agent.contents(folder).contains(Self.section + "\n## 评论\n"), "防：重新抓取把视频文字冲掉")
        #expect(try agent.rows("SELECT COUNT(*) FROM transcriptions") == [[.integer(0)]])
    }

    @Test("抖音：选了「下载完视频马上转」，视频下好就排上转（防：只有推文的视频下好了才转）；没下的点了临时去取，不留在收藏里")
    func douyinWhenDownloaded() async throws {
        let (ai, server) = (try FakeAIServer.start(), try FakeImageServer.start())
        defer { ai.stop(); server.stop() }
        let agent = try await Self.douyin(server)
        defer { agent.stop() }
        _ = try await agent.saveTranscribe(url: ai.base, key: FakeAIServer.key, when: .downloaded)
        #expect(try await agent.post("/v1/collect", D.collect()).body["status"].string == "accepted")
        await agent.downloaded()
        await agent.agent.transcriber.idle()
        #expect(ai.heard.isEmpty, "没勾下载：不下就不自动转")

        let id = try #require(try agent.rows("SELECT id FROM items").first?.first?.integer)
        #expect(try await agent.startTranscribe(id: id, file: DouyinContents.video).status == 200)
        await agent.agent.transcriber.idle()
        let folder = agent.library.appending(path: DouyinDownloadTests.folder, directoryHint: .isDirectory)
        #expect(Transcripts.read(in: folder)[server.url("/talk/1080x1920/" + D.videoUri)] == TranscribeTests.segments)
        #expect(!FileManager.default.fileExists(atPath: folder.appending(path: "视频").path), "临时拿的转完就删")

        // 勾上下载、补下这一条：下好了马上转（已经转好的不再转，换一条新的看）
        try await agent.agent.library.setMediaDownload(.init(enabled: true, images: [], videos: [Source.douyin.id]))
        let other = D.aweme().setting(["aweme", "aweme_id"], .string("7400000000000000099"))
        #expect(try await agent.post("/v1/collect", D.collect(rootId: "7400000000000000099", raw: other)).body["status"].string == "accepted")
        await agent.downloaded()
        try await agent.transcribed()
        #expect(ai.heard.count == 6, "新存的那条下好就转了：\(ai.heard.map(\.file))")
    }

    @Test("公众号：文章里的视频没下，临时去文章页现取新地址来转（带公众号的来路）；几段视频标第几个，写在正文后面；搜得到；详情带每段转到哪了")
    func wechat() async throws {
        let (ai, fake) = (try FakeAIServer.start(), try FakeWechatVideoServer.start())
        defer { ai.stop(); fake.stop() }
        fake.serve(video: try await FakeTalk.clip.value)
        let agent = try await TestAgent.start(wechatEndpoints: fake.endpoints, downloadMedia: false, transcribeChunk: 1)
        defer { agent.stop() }
        #expect(try await agent.post("/v1/collect", FakeWechat.collect(raw: FakeWechat.article(page: FakeWechat.page(body: FakeWechat.videoBody))))
            .body["status"].string == "accepted")
        await agent.downloaded()
        let id = try #require(try agent.rows("SELECT id FROM items").first?.first?.integer)
        let videos = try agent.rows("SELECT name, url FROM files WHERE item_id = \(id) AND kind = 'video' ORDER BY rowid").compactMap { $0[0].text }
        #expect(videos.count == 2, "检查自己的准备：文章里两段视频（\(videos)）")
        let first = try #require(videos.first)
        let before = try #require(try await agent.agent.library.savedArticle(id)?.videos, "详情带原版里的视频（第 25 张）")
        #expect(before.map(\.file) == videos && before.map(\.number) == [1, 2], "照先后、各标第几个，和 内容.md 一样")
        #expect(before.allSatisfy { $0.video.hasPrefix("wxv_") && $0.transcript == nil }, "带视频编号（原版里照它找到那一段），没转过不带")
        let page = String(decoding: try #require(try await agent.agent.library.originalPage(item: id)), as: UTF8.self)
        #expect(before.map(\.video) == WechatVideoFile.videos(inOriginal: page), "先后和原版里出现的一样")
        try await opensWithoutRendering(agent, id: id, expected: before)
        _ = try await agent.saveTranscribe(url: ai.base, key: FakeAIServer.key)

        #expect(try await agent.startTranscribe(id: id, file: first).status == 200)
        await agent.agent.transcriber.idle()
        #expect(ai.heard.count == 3)
        #expect(fake.videoRequests.contains { $0.referer?.hasPrefix("https://mp.weixin.qq.com/") == true }, "去文章页现取的新地址、带着来路")
        let folder = try #require(try agent.rows("SELECT folder FROM items WHERE id = \(id)").first?.first?.text)
        let text = try agent.contents(folder)
        #expect(text.hasSuffix("\n## 视频文字\n\n### 第 1 个视频\n\n[00:00] 第 1 段\n[00:01] 第 2 段\n[00:02] 第 3 段\n"), "\(text)")
        #expect(try await TranscribeTests().search(agent, "第 3 段") == [id])
        let after = try #require(try await agent.agent.library.savedArticle(id)?.videos)
        #expect(after.first?.transcript?.state == .done && after.first?.transcript?.segments.map(\.text) == ["第 1 段", "第 2 段", "第 3 段"])
        #expect(after.last?.transcript == nil, "另一段没转，照旧不带")
        let item = agent.library.appending(path: folder, directoryHint: .isDirectory)
        #expect(!FileManager.default.fileExists(atPath: item.appending(path: "视频").path), "临时拿的转完就删")
    }

    /// 点开一篇不许把整篇从原始数据重新生成一遍：真文章要两三秒，这期间后台别的请求（列表、作者、头像）全在等。
    /// 把存着的原始数据换成空的，视频照样列得出来，就是没有重算
    private func opensWithoutRendering(_ agent: TestAgent, id: Int64, expected: [SavedArticle.Video]) async throws {
        let folder = try #require(try agent.rows("SELECT folder FROM items WHERE id = \(id)").first?.first?.text)
        let raw = agent.library.appending(path: folder, directoryHint: .isDirectory).appending(path: Library.rawDataFile)
        let kept = try Data(contentsOf: raw)
        try Data("{}".utf8).write(to: raw)
        defer { try? kept.write(to: raw) }
        let videos = try await agent.agent.library.savedArticle(id)?.videos
        #expect(videos?.map(\.file) == expected.map(\.file), "照核心库里记着的列，不重新生成整篇")
    }

    @Test("小红书视频笔记：认最接近 720p 那档的地址，没下时临时拿最小的一档；内容.md 在视频下面、评论上面写视频文字，进两种搜索；详情带转到哪了；图文笔记没有视频")
    func xhs() throws {
        let raw: JSONValue = .object(["raw": XhsVideoTests.clip()])
        let videos = XhsAdapter().speechVideos(in: raw)
        #expect(videos.map(\.url) == [XhsVideoTests.hevc720] && videos.first?.own == true)
        let smallest = try #require(XhsVideo(FakeXhs.video())).variants.first?.url
        #expect(videos.first?.smallest == smallest && smallest != nil)
        let post = try #require(videos.first?.post)
        #expect(post.author == "虚构的博主" && post.title == "虚构的视频笔记" && post.text.hasPrefix("周末去海边拍日落") && post.place == .xhs, "\(post)")
        #expect(XhsAdapter().speechVideos(in: .object(["raw": FakeXhs.note()])).isEmpty, "图文笔记没有视频")

        let transcripts = Transcripts.none.setting(XhsVideoTests.hevc720, TranscribeTests.segments, by: FakeAIServer.model)
        let contents = try XhsAdapter().contents(raw, saved: Date(), timeZone: .current, annotations: Annotations(transcripts: transcripts))
        #expect(contents.text.contains("![视频](视频/2.mp4)\n\n" + Self.section + "\n## 评论\n"), "\(contents.text)")
        #expect(contents.search.contains("第 2 段"))
        #expect(contents.passages.contains { $0.text.contains("第 1 段\n第 2 段\n第 3 段") })

        // 详情（小红书这条线第 08 张）：视频带着转到哪了，按同一个地址查；没转过不带
        var lookup = DetailLookup()
        #expect(XhsAdapter().note(raw, id: 14, lookup: lookup)?.video?.transcript == nil)
        lookup.transcripts = transcripts
        #expect(XhsAdapter().note(raw, id: 14, lookup: lookup)?.video?.transcript == TranscribeTests.done())
        lookup.transcribing = [XhsVideoTests.hevc720: .init(state: .running, progress: 0.5)]
        #expect(XhsAdapter().note(raw, id: 14, lookup: lookup)?.video?.transcript?.state == .running, "重转时照队伍里的")
    }

    @Test("整理时跟模型说清视频在哪：抖音的作品、小红书的笔记、公众号的文章，标题那一行叫「标题」（防：都说是 X 上的一条推文、长文标题）")
    func tidyPlace() throws {
        let raw: JSONValue = .object(["raw": D.aweme()])
        let post = try #require(DouyinAdapter().speechVideos(in: raw).first?.post)
        let said = TranscriptTidier.instructions(post)
        #expect(said.contains("这段视频在抖音上的一条作品里，作品在下面两条横线之间。") && said.contains("\n标题：虚构的山里露营\n"), "\(said)")
        #expect(!said.contains("推文"))
        let xhs = TranscriptTidier.instructions(.init(author: "甲", text: "正文", title: nil, place: .xhs))
        #expect(xhs.contains("这段视频在小红书上的一篇笔记里，笔记在下面两条横线之间。"))
        let wechat = TranscriptTidier.instructions(.init(author: "某公众号", text: "", title: "文章题目", place: .wechat))
        #expect(wechat.contains("这段视频在一篇公众号文章里，文章在下面两条横线之间。") && wechat.hasSuffix("---\n作者：某公众号\n标题：文章题目\n---"))
    }

    @Test("抖音的视频详情带着转到哪了（抖音这条线第 07 张）：没转过不写；转好了带转出的分段、谁转的，和推文详情里每个视频带的一样（防：详情的「文字稿」一直是「转写」）")
    func douyinDetail() async throws {
        let (ai, server) = (try FakeAIServer.start(), try FakeImageServer.start())
        defer { ai.stop(); server.stop() }
        let agent = try await Self.douyin(server)
        defer { agent.stop() }
        _ = try await agent.saveTranscribe(url: ai.base, key: FakeAIServer.key)
        #expect(try await agent.post("/v1/collect", D.collect()).body["status"].string == "accepted")
        await agent.downloaded()
        let id = try #require(try agent.rows("SELECT id FROM items").first?.first?.integer)
        func media() async throws -> MediaDetail.Video {
            try JSONDecoder().decode(MediaDetail.Video.self, from: try await agent.get("\(MediaDetail.path)?id=\(id)").data)
        }
        #expect(try await media().transcript == nil, "没转过：不写，网页出「转写」")

        #expect(try await agent.startTranscribe(id: id, file: DouyinContents.video).status == 200)
        await agent.agent.transcriber.idle()
        let shown = try await media()
        #expect(shown.transcript == TranscribeTests.done(), "\(String(describing: shown.transcript))")
        #expect(shown.file == DouyinContents.video && shown.state == .remote, "转文字临时拿的那份不算下好了")
    }
}
