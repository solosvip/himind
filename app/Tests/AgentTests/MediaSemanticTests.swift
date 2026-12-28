import AVFoundation
import Foundation
import ImageIO
import Shared
import Testing
@testable import Agent

// 图片、视频画面也能按意思搜（搜索第 07 张，规格 .scratch/搜索/spec.md 用户故事 11～13、17、18）：只算下到本机的图片、视频和动图，
// 视频每 2 秒截一张、记着第几秒；视频封面不算；评论里的图标成评论；补下载下好的慢慢算；删掉已下载的，画面那几段跟着没了。
// 假向量服务照颜色算图（概念.json 里写「红」「绿」「蓝」，图上最多的是哪种就落在哪一维）：描述里写「红色的」就搜到红的那张。
// 图片和视频从本机的假图片服务下（FakeImageServer 的 /color/、/scene/）；推文全是编的。
@Suite struct MediaSemanticTests {
    typealias T = FakeTweets
    typealias L = ListFixtures
    let semantic = SemanticSearchTests()

    static let concepts = ["红": 0, "绿": 1, "蓝": 2]

    @Test("只算下到本机的：图片一张一段，视频每 2 秒一帧记着第几秒，动图也截；视频封面不算；评论里的图标成评论；文件没换不重算；面板要的数对")
    func computesDownloaded() async throws {
        let (ready, images) = try await start()
        defer { stop(ready, images) }
        let agent = ready.agent
        let saved = try await saveSamples(agent, images)
        _ = try await agent.post("/v1/collect", T.collect(root: "400", [L.tweet("400", media: [L.gif(images.url("/clip.mp4"), width: 64, height: 48)])]))
        await agent.downloaded()
        try await semantic.settled(agent)

        let first = try await semantic.passages(agent, 1).filter { $0.media != nil }
        #expect(first.map(\.media?.kind) == [.image, .image] && first.allSatisfy { $0.media?.path.hasPrefix("图片/") == true }, "\(first)")
        #expect(first.map(\.comment) == [false, true], "第一条的图是正文，评论里的图标成评论")
        let frames = try await semantic.passages(agent, 2).compactMap(\.media)
        #expect(frames.map(\.second) == [0, 2, 4] && frames.allSatisfy { $0.kind == .video && $0.path.hasPrefix("视频/") },
                "6 秒的视频截三帧、记着第几秒；防：封面也算了一段（视频没下的才只有封面，那时也不算）：\(frames)")
        let clip = try await semantic.passages(agent, 4).compactMap(\.media)
        #expect(clip.map(\.second) == [0] && clip.first?.path.hasPrefix("图片/") == true, "动图不到 2 秒截一张：\(clip)")
        #expect(try await counts(agent) == SemanticAPI.MediaCounts(images: 1, videos: 2), "面板要的数：几条收藏的图片、视频（动图算视频）能搜")

        // 重新抓取（内容一样）：图片、视频没换，不再交给向量服务（图一张张下好、一回回排上时，偶尔有一张算两回，不数总共几张）
        let before = try pictureCalls(ready)
        _ = try await agent.post("/v1/collect", T.collect("refresh", root: "200", [saved.video]))
        try await semantic.settled(agent)
        #expect(try pictureCalls(ready) == before, "防：重新抓取一回整个视频重截重算一遍")
        #expect(try await semantic.passages(agent, 2).compactMap(\.media).map(\.second) == [0, 2, 4])
    }

    @Test("搜图片、视频：照描述搜到那张图、那一秒；不勾「含评论」评论里的图不比；搜字不比画面；搜全部时画面名次不比字差才标那张图")
    func searchesPictures() async throws {
        let (ready, images) = try await start()
        defer { stop(ready, images) }
        let agent = ready.agent
        _ = try await saveSamples(agent, images)
        let leaf = T.tweet("400", text: "院子里的一张").setting(["legacy", "extended_entities", "media"], .array([L.photo(images.url("/color/green/64x64.jpg"), width: 64, height: 64)]))
        _ = try await agent.post("/v1/collect", T.collect(root: "400", [leaf]))
        await agent.downloaded()
        try await semantic.settled(agent)

        let red = try await semantic.search(agent, "红色的那张", "&what=image")
        #expect(red.items.first?.id == 1, "\(red.items.map(\.id))")
        let redMedia = try #require(red.hits.first?.media, "\(red.hits)")
        #expect(redMedia.kind == .image && redMedia.name == "1.webp" && redMedia.second == nil && !redMedia.comment && redMedia.tile == 0, "\(redMedia)")
        #expect(redMedia.thumb?.hasPrefix("himind://files/thumb/1/1.webp?v=") == true, "行里那张的缩略图：\(redMedia)")
        #expect(!red.items.contains { $0.id == 3 }, "防：搜图片时只字里写着「红色」的那条也排进来（它没有能看的图）")

        let green = try await semantic.search(agent, "一片绿色", "&what=video")
        #expect(green.items.first?.id == 2 && green.hits.first?.media?.kind == .video && green.hits.first?.media?.second == 2, "\(green.hits)")
        // 防：视频认不出它的封面，行里框不出那一格、全部来源一起搜时没有小图
        #expect(green.hits.first?.media?.tile == 0 && green.hits.first?.media?.thumb?.hasPrefix("himind://files/thumb/2/1.webp?v=") == true, "\(green.hits)")
        let blue = try await semantic.search(agent, "蓝色的画面", "&what=video")
        #expect(blue.hits.first?.media?.second == 4, "最后 2 秒是蓝的：\(blue.hits)")

        let plain = try await semantic.search(agent, "蓝色", "&what=image")
        #expect(plain.hits.first { $0.id == 1 }?.media?.comment != true, "防：不勾含评论，评论里的那张蓝图把第一条顶上来：\(plain.hits)")
        let withComments = try await semantic.search(agent, "蓝色", "&what=image&comments=1")
        #expect(withComments.items.first?.id == 1 && withComments.hits.first?.media?.comment == true, "\(withComments.hits)")
        // 防：评论里的图当成行里第一张框起来；它没有缩略图，给原图
        let commented = try #require(withComments.hits.first?.media)
        #expect(commented.tile == nil && commented.thumb?.hasPrefix("himind://files/item/1/2.webp?v=") == true, "\(commented)")

        let text = try await semantic.search(agent, "红色")
        #expect(text.hits.allSatisfy { $0.media == nil } && text.items.first?.id == 3, "不写 what 是只搜字：\(text.hits)")
        let all = try await semantic.search(agent, "红色", "&what=all")
        #expect(all.items.first?.id == 3, "字里的红又一字不差，两份名次都靠前：\(all.items.map(\.id))")
        #expect(all.hits.first { $0.id == 1 }?.media?.name == "1.webp", "全部：图里的红在画面那份排第一，标着那张：\(all.hits)")
        #expect(all.hits.first { $0.id == 2 }?.media?.second == 0, "视频开头 2 秒是红的：\(all.hits)")
        // 「随手拍」一字不差只对得上第 1 条：它是靠字搜到的；它那张红图和「随手拍」不沾边，在画面那份里排在绿叶那张后面，不框
        let byWords = try await semantic.search(agent, "随手拍", "&what=all")
        let wordsHit = try #require(byWords.hits.first { $0.id == 1 })
        #expect(wordsHit.exact && wordsHit.media == nil, "防：靠字搜到的也框一张不相干的图：\(byWords.hits)")

        #expect(try await agent.get("\(SemanticAPI.path)?q=a&what=picture").status == 400, "what 只认四样")
    }

    @Test("字里没有像的（待定第 260 张）：画面没划过线，搜全部照列画面、说一声只是比较接近；只搜图片的不说")
    func unlikeWords() async throws {
        let (ready, images) = try await start()
        defer { stop(ready, images) }
        let agent = ready.agent
        let leaf = L.photo(images.url("/color/red/64x64.jpg"), width: 64, height: 64)
        let red = T.tweet("100", text: "红叶落了一地").setting(["legacy", "extended_entities", "media"], .array([leaf]))
        _ = try await agent.post("/v1/collect", T.collect(root: "100", [red]))
        await agent.downloaded()
        try await semantic.settled(agent)
        let all = try await semantic.search(agent, "煲汤", "&what=all")
        #expect(all.near == true && all.hits.count == 1 && all.hits[0].media?.kind == .image && all.hits[0].text == nil, "\(all)")
        let only = try await semantic.search(agent, "煲汤", "&what=image")
        #expect(only.items.map(\.id) == [1] && only.near == nil && only.looked == nil, "\(only)")
    }

    @Test("能搜的数和搜索一个范围：不含评论时评论里的图不数，含评论数上；只数这个来源、作者的；废纸篓里的不数")
    func countsInScope() async throws {
        let (ready, images) = try await start()
        defer { stop(ready, images) }
        let agent = ready.agent
        let comment = T.tweet("101", handle: "bob", text: "@tester 只有我发了图", replyTo: "100")
            .setting(["legacy", "extended_entities", "media"], .array([L.photo(images.url("/color/blue/64x64.jpg"), width: 64, height: 64)]))
        _ = try await agent.post("/v1/collect", T.collect(root: "100", [T.tweet("100", text: "没有图的一条"), comment]))
        let carol = L.tweet("200", handle: "carol", media: [L.photo(images.url("/color/red/64x64.jpg"), width: 64, height: 64)])
        _ = try await agent.post("/v1/collect", T.collect(root: "200", [carol]))
        await agent.downloaded()
        try await semantic.settled(agent)

        #expect(try await counts(agent).images == 1, "只有评论里有图的那条，不含评论时搜不到它的图，不数")
        #expect(try await counts(agent, "?comments=1").images == 2)
        #expect(try await counts(agent, "?source=x&author=u-carol").images == 1)
        #expect(try await counts(agent, "?source=x&author=u-tester").images == 0)
        _ = try await agent.post(TrashAPI.trash, .object(["ids": .array([.int(2)]), "trashed": .bool(true)]), origin: nil)
        #expect(try await counts(agent).images == 0, "防：废纸篓里的数上了，点了图片却搜不出来")
        #expect(try await agent.get("\(SemanticAPI.mediaPath)?comments=2").status == 400)
    }

    @Test("没下载时存的不算画面；补下载下好以后排进不急的那一遍（重新抓取时一起算上）；删掉已下载的，画面那几段跟着没了")
    func backfillAndRemove() async throws {
        let images = try FakeImageServer.start()
        let ready = try await SemanticSearchTests.Ready.start(concepts: Self.concepts, downloadMedia: false)
        defer { stop(ready, images) }
        let agent = ready.agent
        let tweet = L.tweet("100", media: [L.photo(images.url("/color/red/64x64.jpg"), width: 64, height: 64)])
        _ = try await agent.post("/v1/collect", T.collect(root: "100", [tweet]))
        try await semantic.settled(agent)
        #expect(try await semantic.passages(agent, 1).allSatisfy { $0.media == nil }, "没下载的图不算（2026-11-25 用户定）")
        #expect(try await counts(agent).images == 0)

        #expect(try await settings(agent, downloads: true).status == 200)
        _ = try await agent.send("POST", BackfillAPI.start, body: Data(#"{"images": ["x"], "videos": ["x"]}"#.utf8), origin: nil)
        await agent.backfilled()
        #expect(try await agent.agent.library.semanticLater() == 1, "补下载下好的排成不急的：防：几千张一下子挤在白天马上算")
        #expect(try await counts(agent) == SemanticAPI.MediaCounts(images: 0, videos: 0, waitingImages: 1), "防：图下好了还没算，面板说「没下载图片」；没下视频不说视频在算")
        #expect(try await semantic.passages(agent, 1).allSatisfy { $0.media == nil })
        _ = try await agent.post("/v1/collect", T.collect("refresh", root: "100", [tweet]))
        try await semantic.settled(agent)
        #expect(try await semantic.passages(agent, 1).compactMap(\.media).map(\.kind) == [.image], "图在本机了，再算时算上")
        #expect(try await counts(agent).images == 1)

        #expect(try await settings(agent, downloads: false).status == 200)
        #expect(try await agent.send("POST", BackfillAPI.remove, body: Data(#"{"images": ["x"], "videos": ["x"]}"#.utf8), origin: nil).status == 200)
        try await semantic.settled(agent)
        #expect(try await semantic.passages(agent, 1).allSatisfy { $0.media == nil }, "防：图删掉了，还搜得到那张图")
        #expect(try await counts(agent).images == 0)
    }

    @Test("语义搜索关着时删已下载的：删的那样（图片、视频）的画面当场清掉，没删的那样和文字一段不少、向量一个字节不变；再打开，文字不重算")
    func removeWhileOff() async throws {
        let (ready, images) = try await start()
        defer { stop(ready, images) }
        let agent = ready.agent
        _ = try await saveSamples(agent, images)
        await agent.downloaded()
        try await semantic.settled(agent)
        let before = try stored(agent)
        let words = before.filter { $0.media == nil }
        #expect(words.count >= 4 && before.filter { $0.kind == 1 }.count == 2 && before.filter { $0.kind == 2 }.count == 3, "（检查自己的准备）\(before)")
        let embedded = try ready.embedCalls().count

        _ = try await agent.act(.off)
        #expect(try await settings(agent, downloads: false).status == 200)
        #expect(try await agent.send("POST", BackfillAPI.remove, body: Data(#"{"images": ["x"], "videos": []}"#.utf8), origin: nil).status == 200)
        #expect(try stored(agent) == before.filter { $0.kind != 1 }, "防：关着时删了图片，它们的向量还留着；或者把文字、视频的一起删了")
        #expect(try await agent.send("POST", BackfillAPI.remove, body: Data(#"{"images": [], "videos": ["x"]}"#.utf8), origin: nil).status == 200)
        #expect(try stored(agent) == words, "防：关着时删了视频，画面的向量还留着；或者把文字的一起删了")

        _ = try await agent.act(.on)
        await agent.agent.localQueue.topUp()
        await agent.agent.localQueue.settled()
        #expect(try await agent.agent.library.semanticComputed() == words.count)
        #expect(try ready.embedCalls().count == embedded, "防：删了图片视频，再打开时文字也全部重算一遍")
        #expect(try await semantic.search(agent, "红色的那张").items.contains { $0.id == 3 }, "文字照样搜得到")
    }

    @Test("单独删除：那张图、那个视频的画面当场清掉，同一条的文字、别的图、别的收藏一段不少、向量一个字节不变；撤销后重新算回来，不用联网；关着也一样清")
    func removeSingle() async throws {
        let (ready, images) = try await start()
        defer { stop(ready, images) }
        let agent = ready.agent
        _ = try await saveSamples(agent, images)
        await agent.downloaded()
        try await semantic.settled(agent)
        let before = try stored(agent)
        func remove(_ body: String) async throws -> Int64 {
            let reply = try await agent.send("POST", MediaAPI.remove, body: Data(body.utf8), origin: nil)
            #expect(reply.status == 200, "\(reply.body)")
            return try #require(try WindowAPI.decoder.decode(Undoable<MediaAPI.Removed>.self, from: reply.data).undo)
        }
        let undo = try await remove(#"{"ids": [1], "file": "1.webp"}"#)
        // 防：图删了还搜得到那张图；或者把评论里的图、文字、视频的一起删了
        #expect(try stored(agent) == before.filter { !($0.item == 1 && $0.media?.contains("1.webp") == true) })
        try await semantic.settled(agent)
        #expect(try await semantic.passages(agent, 1).compactMap(\.media).map(\.path) == ["图片/2.webp"])

        let requested = images.requests("/color/red/64x64.jpg")
        #expect(try await agent.send("POST", TrashAPI.undo, body: Data(#"{"undo": \#(undo)}"#.utf8), origin: nil).status == 200)
        try await semantic.settled(agent)
        #expect(try stored(agent) == before, "撤销后和删以前一样")
        #expect(images.requests("/color/red/64x64.jpg") == requested, "撤销不联网")

        _ = try await agent.act(.off)
        _ = try await remove(#"{"ids": [2]}"#)
        #expect(try stored(agent) == before.filter { !($0.item == 2 && $0.media != nil) }, "防：关着时单独删了视频，它的向量还留着")

        _ = try await agent.act(.on)
        #expect(try await agent.send("POST", MediaAPI.download, body: Data(#"{"ids": [2]}"#.utf8), origin: nil).status == 200)
        await agent.downloaded()
        try await semantic.settled(agent)
        #expect(try stored(agent) == before, "单独下载回来的，画面也能搜")
    }

    @Test("正在算的时候删了它的图：算完的那几段不存（不然图删了，画面又回来了），排着的还在、照新的再算；同一条别的图、别条的图不动")
    func removeWhileComputing() throws {
        let index = try SemanticIndex(folder: TestTemp.root.appending(path: "himind-semantic-\(UUID().uuidString)"))
        func passage(_ text: String, _ path: String? = nil) -> (passage: Contents.Passage, vector: Data) {
            (Contents.Passage(text: text, comment: false, media: path.map { Contents.Media(kind: .image, path: $0) }), Data([1, 2]))
        }
        let all = [passage("字"), passage("一", "图片/1.webp"), passage("二", "图片/2.webp")]
        try index.enqueue([1, 2], urgent: true)
        #expect(try index.store(index.next()!, all))
        #expect(try index.store(index.next()!, all))
        try index.enqueue([1], urgent: true)
        let job = try #require(try index.next())
        try index.removeMedia([(item: 1, path: "图片/1.webp")])
        #expect(try index.passages(of: 1).map(\.text) == ["字", "二"])
        #expect(try index.passages(of: 2).map(\.text) == ["字", "一", "二"], "防：别条里同名的图一起删了")
        #expect(try !index.store(job, all), "防：算完把删掉的图的画面又存回来")
        #expect(try index.passages(of: 1).map(\.text) == ["字", "二"])
        #expect(try index.next()?.item == 1, "防：从队伍里丢了，不再算")
    }

    @Test("第 07 张以前的语义索引：加上画面那几列，算过的都当没算过（补队伍时夜里照新的再算，本机已有的图片、视频才算得上），算好的字照留；只清这一回")
    func upgradesOldIndex() throws {
        let folder = TestTemp.root.appending(path: "semantic-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: folder) }
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let old = try SQLite(path: folder.appending(path: SemanticIndex.fileName).path)
        try old.script("""
            CREATE TABLE passages (item_id INTEGER NOT NULL, seq INTEGER NOT NULL, comment INTEGER NOT NULL, text TEXT NOT NULL, vector BLOB,
              UNIQUE (item_id, seq));
            CREATE TABLE queue (item_id INTEGER PRIMARY KEY, urgent INTEGER NOT NULL, turn INTEGER NOT NULL, saved TEXT NOT NULL DEFAULT '',
              failed INTEGER NOT NULL DEFAULT 0);
            CREATE TABLE done (item_id INTEGER PRIMARY KEY);
            INSERT INTO passages VALUES (1, 0, 0, '算好的一段字', x'003C0000');
            INSERT INTO done VALUES (1);
            """)
        let index = try SemanticIndex(folder: folder)
        #expect(try index.known(1...1).isEmpty, "防：以前算过的一直不补算本机已有的图片、视频")
        #expect(try index.passages(of: 1).map(\.text) == ["算好的一段字"], "字照留，再算时照用不重算")

        try index.enqueue([1], urgent: true)
        let job = try #require(try index.next())
        #expect(try index.store(job, [(Contents.Passage(text: "算好的一段字"), SemanticIndex.encode([1, 0]))]))
        #expect(try SemanticIndex(folder: folder).known(1...1) == [1], "防：每回打开都清一遍，夜里一直从头算")
    }

    @Test("截哪几下：每 2 秒截正中那一下、记成开头那一秒；不到 2 秒的截一张；长视频也照每 2 秒；读不出多长的不截")
    func frameTimes() {
        #expect(VideoFrames.times(duration: 6).map(\.second) == [0, 2, 4] && VideoFrames.times(duration: 6).map(\.at) == [1, 3, 5])
        #expect(VideoFrames.times(duration: 5).map(\.at) == [1, 3, 4.5], "最后不满 2 秒的截它自己的正中")
        #expect(VideoFrames.times(duration: 0.3).map(\.second) == [0] && VideoFrames.times(duration: 0.3).first?.at == 0.15)
        let hour = VideoFrames.times(duration: 3600)
        #expect(hour.count == 1800 && hour[1].second == 2, "实测每 4 秒一张漏掉一闪而过的（推特这条线第 20 张），长的也不拉长")
        #expect(VideoFrames.times(duration: 0).isEmpty && VideoFrames.times(duration: .nan).isEmpty)
    }

    @Test("截下来最长的一边不超过 1280（横的、竖的都是），720p 的不缩；原来就小的不放大", arguments: [(1920, 1080, 1280), (1080, 1920, 1280), (1280, 720, 1280), (640, 360, 640)])
    func frameSize(width: Int, height: Int, longest: Int) async throws {
        let folder = TestTemp.root.appending(path: "himind-agent-test-\(UUID().uuidString)", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let video = folder.appending(path: "a.mp4")
        try await FakeImageServer.makeClip(width: width, height: height).write(to: video)
        let frame = try #require(try await VideoFrames.extract(video, into: folder).first)
        let source = try #require(CGImageSourceCreateWithURL(frame.file as CFURL, nil))
        let image = try #require(CGImageSourceCreateImageAtIndex(source, 0, nil))
        #expect(max(image.width, image.height) == longest, "防：又缩小了截，画面上的小字搜不准")
        #expect(abs(Double(image.width) / Double(image.height) - Double(width) / Double(height)) < 0.01, "防：缩的时候压扁了")
    }

    @Test("一张都没截出来（系统的解码器一时都占着）：隔一会儿再截，截得出照样算上；一直截不出的说清试了几回、为什么；这台 Mac 解不了的、只有声音的不再试")
    func framesTriedAgain() async throws {
        let folder = TestTemp.root.appending(path: "himind-agent-test-\(UUID().uuidString)", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let video = folder.appending(path: "a.mp4")
        try await FakeImageServer.makeClip(frames: 6, timescale: 1).write(to: video)
        let source = try #require(CGImageSourceCreateWithData(FakeImageServer.image(64, 48, .jpeg)! as CFData, nil))
        let picture = try #require(CGImageSourceCreateImageAtIndex(source, 0, nil))
        // 前 failing 下截不出，后面的给那张图；回截了几下
        func tried(failing: Int, _ code: AVError.Code = .decoderTemporarilyUnavailable) async -> (taken: Int, result: Result<[VideoFrames.Frame], any Error>) {
            var taken = 0
            do {
                let frames = try await VideoFrames.extract(video, into: folder, retries: [.zero, .zero]) { _ in
                    taken += 1
                    if taken <= failing { throw AVError(code) }
                    return picture
                }
                return (taken, .success(frames))
            } catch { return (taken, .failure(error)) }
        }
        let whole = await tried(failing: 0)
        let count = try whole.result.get().count
        #expect(count == 3 && whole.taken == count, "检查自己的准备：头一遍就截得出的不多截")
        let second = try await tried(failing: count * 2).result.get()
        #expect(second.count == count, "防：电脑忙了一阵，这个视频从此按画面搜不到")
        let never = await tried(failing: .max)
        #expect(never.taken == count * 3 && "\(never.result)".contains("无法从视频 a.mp4 中截取画面（已尝试 3 次）"), "\(never)")
        let unsupported = await tried(failing: .max, .decoderNotFound)
        #expect(unsupported.taken == count && "\(unsupported.result)".contains("已尝试 1 次"), "防：解不了的编码也隔一会儿再来，队伍白等：\(unsupported)")

        let sound = folder.appending(path: "b.mp4")
        try await FakeTalk.clip.value.write(to: sound)
        await #expect { try await VideoFrames.extract(sound, into: folder) } throws: { "\($0)" == "视频 b.mp4 只有声音，没有画面" }
    }

    // MARK: - 小工具

    @Test("视频前面那个号是另一张要算的图（这个视频没有封面）：命中视频时不把那张当封面框、不给它的小图；只有字要算的排着时，面板不说「还在算」")
    func videoWithoutPoster() async throws {
        let (ready, images) = try await start()
        defer { stop(ready, images) }
        let agent = ready.agent
        let bare = L.video(poster: images.url("/color/green/64x64.jpg"), variants: [(images.url("/scene/1280x720/a.mp4"), 2_000_000)], milliseconds: 6000)
            .setting(["media_url_https"], nil)
        let red = L.photo(images.url("/color/red/64x64.jpg"), width: 64, height: 64)
        _ = try await agent.post("/v1/collect", T.collect(root: "100", [L.tweet("100", media: [red, bare])]))
        await agent.downloaded()
        try await semantic.settled(agent)
        let green = try await semantic.search(agent, "一片绿色", "&what=video")
        let media = try #require(green.hits.first?.media, "\(green.hits)")
        #expect(media.name == "2.mp4" && media.tile == nil && media.thumb == nil, "防：把前面那张红图当成视频的封面框起来、给它的小图：\(media)")

        _ = try await agent.post("/v1/collect", T.collect(root: "300", [T.tweet("300", text: "只有字的一条")]))
        try await semantic.settled(agent)
        await agent.agent.library.queueSemantic([2], later: [2: "2026-11-25T00:00:00Z"])
        #expect(try await agent.agent.library.semanticLater() == 1, "（检查自己的准备：那条排成了不急的）")
        #expect(try await counts(agent) == SemanticAPI.MediaCounts(images: 1, videos: 1),
                "防：没开下载、刚导入一大批（只有字要算）的排着，面板也说「还在算」，不叫人去开下载")
    }

    /// 第 1 条：正文一张红图，评论里一张蓝图；第 2 条：6 秒的视频（封面是绿的）；第 3 条：只字里写着红色、没有图
    func saveSamples(_ agent: TestAgent, _ images: FakeImageServer) async throws -> (photo: JSONValue, video: JSONValue) {
        let photo = T.tweet("100", text: "随手拍的一张").setting(["legacy", "extended_entities", "media"], .array([L.photo(images.url("/color/red/64x64.jpg"), width: 64, height: 64)]))
        let comment = T.tweet("101", handle: "bob", text: "@tester 我也拍了一张", replyTo: "100")
            .setting(["legacy", "extended_entities", "media"], .array([L.photo(images.url("/color/blue/64x64.jpg"), width: 64, height: 64)]))
        _ = try await agent.post("/v1/collect", T.collect(root: "100", [photo, comment]))
        let media = L.video(poster: images.url("/color/green/64x64.jpg"), variants: [(images.url("/scene/1280x720/a.mp4"), 2_000_000)], milliseconds: 6000)
        let video = L.tweet("200", media: [media])
        _ = try await agent.post("/v1/collect", T.collect(root: "200", [video]))
        _ = try await agent.post("/v1/collect", T.collect(root: "300", [T.tweet("300", text: "红色的晚霞，可惜没拍下来")]))
        return (photo, video)
    }

    func start() async throws -> (SemanticSearchTests.Ready, FakeImageServer) {
        let images = try FakeImageServer.start()
        do {
            return (try await SemanticSearchTests.Ready.start(concepts: Self.concepts), images)
        } catch {
            images.stop()
            throw error
        }
    }

    func stop(_ ready: SemanticSearchTests.Ready, _ images: FakeImageServer) {
        ready.stop()
        images.stop()
    }

    /// 语义索引里存着的一段（直接读那个库，不经后台）
    struct Segment: Equatable {
        var item: Int64, kind: Int64, media: String?, text: String, vector: Data?
    }

    func stored(_ agent: TestAgent) throws -> [Segment] {
        let index = agent.library.appending(path: "数据库/\(SemanticIndex.folderName)/\(SemanticIndex.fileName)")
        return try SQLite(path: index.path, readOnly: true).rows("SELECT item_id, kind, media, text, vector FROM passages ORDER BY item_id, seq").map {
            Segment(item: $0[0].integer ?? 0, kind: $0[1].integer ?? 0, media: $0[2].text, text: $0[3].text ?? "", vector: $0[4].blob)
        }
    }

    /// 一共交给向量服务算了几张图
    func pictureCalls(_ ready: SemanticSearchTests.Ready) throws -> Int {
        let lines = try String(contentsOf: ready.model.appending(path: "calls.txt"), encoding: .utf8).split(separator: "\n")
        return try lines.reduce(0) { total, line in
            let call = try JSONSerialization.jsonObject(with: Data(line.utf8)) as? [String: Any]
            return total + ((call?["images"] as? [Any])?.count ?? 0)
        }
    }

    func counts(_ agent: TestAgent, _ query: String = "") async throws -> SemanticAPI.MediaCounts {
        let reply = try await agent.get(SemanticAPI.mediaPath + query)
        guard reply.status == 200 else { throw RawHTTP.Failure(description: "能搜的数回了 \(reply.status)：\(reply.body)") }
        return try JSONDecoder().decode(SemanticAPI.MediaCounts.self, from: reply.data)
    }

    func settings(_ agent: TestAgent, downloads enabled: Bool) async throws -> TestAgent.Reply {
        let body = try JSONValue.object(["media_download": .object(["enabled": .bool(enabled), "images": .array([.string("x")]), "videos": .array([.string("x")])])]).encoded()
        return try await agent.send("PUT", SettingsAPI.settings, body: body, origin: nil)
    }
}
