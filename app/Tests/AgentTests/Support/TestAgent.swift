import Foundation
import Network
import Shared
import Synchronization
@testable import Agent

// 每个检查自己开一个后台：临时资料库、系统挑的空端口（绝不用 17861），时间固定、时区固定为上海，不上网（只连本机）。
// 从本地接口喂数据，再看资料库里的文件夹、原始数据、核心库，和插件、用户看到的一样（规格「测试决定」）。
struct TestAgent {
    static let now = Date(timeIntervalSince1970: 1_794_272_400)  // 2026-11-10 01:00 UTC
    static let pluginOrigin = "chrome-extension://himind-test"

    struct Reply {
        var status: Int
        var headers: [String: String]
        var body: JSONValue
        /// 回话原样的字节（要照 Shared 的类型解码时用）
        var data = Data()
    }

    let agent: AgentService
    let library: URL

    /// library 不写就建一个新的临时资料库；clock 不写，时间一直停在 now；推送没有新东西时等 eventsHold 就回
    /// secrets 不写用一个新的内存密钥簿（绝不碰钥匙串）；要看「关掉再开密钥还在」就把同一个交给重开的后台；telegramSecrets 同样（机器人的口令）；
    /// telegramBase 不写是本机一个没人听的端口（绝不连真的 Telegram），Telegram 的检查给 FakeTelegram 的地址；
    /// backupSecrets 是备份密码那一组（同样记在内存里），restic 不写就没有备份程序（备份的检查给 BackupTests.restic()），sftpCommand 是假的 SFTP 服务器；
    /// restart 是从备份还原拿回数据库以后叫后台重开（检查里记一下，再自己关掉、照同一个资料库再开一个），restoreRetry 还原断了隔多久再试。
    /// backfillPace：慢慢下的速度，检查默认隔的不真等、歇的真等（.instant）；看速度的检查给假的随机数和记下要等多久的 sleep。
    /// downloadMedia：新的临时资料库打开「下载媒体」、勾上 X（媒体下载第 01 张以前一直都下，原来的检查照这个写）；看不下载的检查写 false
    /// （照旧的资料库再开的不改它的设置）
    /// sources：认得的来源，不写是 Source.all；看按来源分派的检查加一个假来源（FakeAdapter）
    /// localAskers：本机 AI 工具的问法（问 AI 的入口），不写就没有；看入口换问法、调用的地方不用改的检查接一个假的（FakeAsker）
    /// chatgptSecrets、chatgpt：ChatGPT 登录的那一组钥匙串（记在内存里）和 OpenAI 的地址（不写是本机一个没人听的端口，绝不连真的 OpenAI；
    /// ChatGPT 的检查给 FakeOpenAI 的）
    /// semanticSources：语义搜索从哪下（不写是真的那一套，检查不上网，一下就当网断了；下载的检查给 FakeModelServer 的），
    /// 向量服务用假的（工具/全链路检查/假向量服务.py），闲 embeddingIdle 就退出；speechSources、speechIdle 是本地语音识别的那两样
    /// （视频转文字第 03 张，下载的检查给 FakeModelServer.startSpeech 的），语音识别服务用假的（工具/全链路检查/假语音识别服务.py）
    /// pictureHold：新存的最多等认图多久再归类；nil 是新存的不自己认（图片文字第 01 张，别的检查不等它）
    /// pictureSource：识别图片文字的模型从哪下、用哪个脚本（图片文字第 01 张，下载的检查给 FakeModelServer.startPictures 的）
    /// coverShot：网页的原版怎么拍成封面，默认当拍不出封面（不开窗口）；看截图封面的检查给假的
    /// settleWeb：归进知识树查证时打开的网页，不写就打不开（不上网），查证的检查给 FakeWebsite 的；settlePace：隔多久再来，默认用户刚改过、刚存进来也不歇
    /// bili：假的哔哩哔哩视频服务器和接口（FakeBiliServer）；biliPages、biliPace：手机发来的哔哩哔哩链接去哪问（FakeBiliPages）、歇多久；
    /// insPages、insPace：Instagram 的（FakeInsPages）
    /// translates：新的临时资料库开着「自动翻译」（待定第 274 张）。默认关着：选了翻译模型的检查各查各的，不多出几问来；translatePace 隔多久再来；
    /// assistantLimits：助手的原话攒到多长就压（助手第 02 张）；askPace：问模型一时不通隔多久再问，默认不再问，几问就是几问（AskAgain）
    static func start(library: URL? = nil, clock: TestClock? = nil, eventsHold: Duration = .milliseconds(300),
                      linkEndpoints: XLinkClient.Endpoints = .live, wechatEndpoints: WechatVideos.Endpoints = .live,
                      shortLinks: ShortLinks.Endpoints = .live, gitHub: GitHubClient.Endpoints = .nobody,
                      gitHubPace: CollectQueue.Pace = .init(gap: 0, tooFast: [1], offline: [0.2]),
                      starPace: StarFollower.Pace = .init(gap: 0, tooFast: [1], offline: [0.2]), starSecrets: MemorySecrets = MemorySecrets(),
                      secrets: MemorySecrets = MemorySecrets(),
                      phoneList: PhoneList? = nil, phoneEvery: Duration = .seconds(10),
                      telegramSecrets: MemorySecrets = MemorySecrets(),
                      telegramBase: URL = URL(string: "http://127.0.0.1:9")!, backupSecrets: MemorySecrets = MemorySecrets(),
                      restic: URL? = nil, sftpCommand: String? = nil, restart: @escaping @Sendable () -> Void = {},
                      restoreRetry: Duration = .milliseconds(200), downloadMedia: Bool = true,
                      backfillPace: BackfillPace = .instant, speechSecrets: MemorySecrets = MemorySecrets(),
                      transcribeChunk: Double = 600, semanticSources: SemanticSources = .live,
                      embeddingIdle: Duration = .seconds(600), speechSources: ModelDownloads = SpeechSources.live,
                      speechIdle: Duration = .seconds(600), machine: TestMachine? = nil,
                      queueSlowPause: Duration = .seconds(1), memory: MemoryGate.Reading = .pretend(1_000_000_000_000),
                      searchHold: HoldTimer = .after(MemoryGate.searchHold), stallSwitch: Bool = false,
                      sources: [Source] = Source.all, localAskers: @escaping LocalAskers = { _, _ in nil },
                      finder: FinderActions = FakeFinder().actions, localTools: LocalToolSearch.Tools? = nil,
                      chatgptSecrets: MemorySecrets = MemorySecrets(), chatgpt: ChatGPTEndpoints = .nobody,
                      sharingPort: UInt16 = 0, programSecrets: MemorySecrets = MemorySecrets(),
                      bundledPlugin: String? = nil, youtubeTools: FakeYouTubeTools? = nil,
                      liveTrial: @escaping LivePages.Trial = { _, _ in nil },
                      coverShot: @escaping CoverShot.Take = { _ in .blank },
                      settleWeb: WebQuotes? = nil, settleOnline: Bool = Settler.online, settlePace: Settler.Pace = .init(rest: 0, calm: 0),
                      introPace: IntroWriter.Pace = .init(), coverPace: CoverPainter.Pace = .init(pause: .milliseconds(5)),
                      shotPace: ShotFinder.Pace = .init(),
                      bili: FakeBiliServer? = nil, biliPages: PublicPages.Endpoints = .nobody,
                      biliPace: CollectQueue.Pace = .init(gap: 0, tooFast: [1], offline: [0.2]),
                      insPages: PublicPages.Endpoints = .nobody,
                      insPace: CollectQueue.Pace = .init(gap: 0, tooFast: [1], offline: [0.2]),
                      promptPace: PromptGatherer.Pace = .init(), promptEyes: (any PictureEyes)? = nil,
                      pictureSource: PicturesSetup.Source = .init(downloads: PictureSources.live, script: fakePictures),
                      pictureHold: TimeInterval? = nil, picturePace: PictureWorker.Pace = .init(),
                      translates: Bool = false, translatePace: AutoTranslator.Pace = .init(),
                      assistantLimits: Assistant.Limits = .init(), askPace: AskPace = .once) async throws -> TestAgent {
        let fresh = library == nil
        if let library { try await waitForLast(on: library) }
        let library = library ?? TestTemp.root.appending(path: "himind-agent-test-\(UUID().uuidString)")
        if fresh { try BlankLibrary.place(in: library) }
        let clock = clock ?? TestClock()
        // 本地处理队列看的这台电脑：默认插着电、一直有人在用；自己不每分钟看（检查里叫 tick），时间跟着假时钟（默认白天 9 点）
        let machine = machine ?? TestMachine(clock: clock)
        // 内存统筹：默认当成内存很多（1000 GB），不看跑检查的这台机器还剩多少（不然机器内存少时两个本地模型的检查会排队）；内存统筹的检查写小的
        let agent = try AgentService.start(library: library, port: 0, now: { clock.date }, timeZone: TimeZone(identifier: "Asia/Shanghai")!,
                                           network: Downloads.offlineNetwork, eventsHold: eventsHold,
                                           linkEndpoints: linkEndpoints, wechatEndpoints: wechatEndpoints, shortLinks: shortLinks,
                                           gitHub: gitHub, gitHubPace: gitHubPace, starPace: starPace, starSecrets: starSecrets,
                                           secrets: secrets, phoneList: phoneList, phoneEvery: phoneEvery,
                                           telegramSecrets: telegramSecrets,
                                           telegramBase: telegramBase, telegramRetry: .milliseconds(100), backupSecrets: backupSecrets,
                                           speechSecrets: speechSecrets, transcribeChunk: transcribeChunk, restic: restic,
                                           sftpCommand: sftpCommand, restart: restart, restoreRetry: restoreRetry, backfillPace: backfillPace,
                                           semanticSources: semanticSources, embeddingScript: fakeEmbedding, embeddingIdle: embeddingIdle, photoCalm: .zero,
                                           semanticRetry: .zero, speechSources: speechSources, speechScript: fakeSpeech, speechIdle: speechIdle,
                                           machine: { machine.state }, queueEvery: .seconds(3600),
                                           queueSlowPause: queueSlowPause, memory: memory, searchHold: searchHold, stallSwitch: stallSwitch,
                                           sources: sources, localAskers: localAskers, finder: finder, localTools: localTools,
                                           chatgptSecrets: chatgptSecrets, chatgpt: chatgpt, sharingPort: sharingPort, programSecrets: programSecrets,
                                           bundledPlugin: bundledPlugin,
                                           // 视频下载工具：不给假的就指着连不上的地址（绝不连真的 GitHub）
                                           youtubeReleases: youtubeTools?.releases ?? YouTubeToolReleases(api: URL(string: "http://127.0.0.1:9")!,
                                                                                                          network: Downloads.offlineNetwork),
                                           liveTrial: liveTrial, coverShot: coverShot,
                                           // 转格式的 ffmpeg：不给假的就哪都找不到（绝不跑真的）
                                           videoConverter: youtubeTools?.converter ?? VideoConverter(candidates: []),
                                           settleWeb: settleWeb, settleOnline: settleOnline, settlePace: settlePace,
                                           introPace: introPace, coverPace: coverPace, shotPace: shotPace,
                                           // 哔哩哔哩：不给假的就指着连不上的地址（绝不连真的哔哩哔哩）
                                           biliPlays: bili?.plays(now: { clock.date }), biliAPI: bili?.api ?? URL(string: "http://127.0.0.1:9")!,
                                           biliPages: biliPages, biliPace: biliPace, insPages: insPages, insPace: insPace,
                                           translatePace: translatePace, promptPace: promptPace, promptEyes: promptEyes, pictureSource: pictureSource,
                                           pictureHold: pictureHold, picturePace: picturePace,
                                           assistantLimits: assistantLimits, askPace: askPace)
        // 等后台读完上回的导入记录再交出去：机器忙时它读得晚，会读到检查自己另开的导入器刚写的「正在导」，跟着又导一份（待定第 01 张；2026-12-01 检查同时跑时查清）
        await agent.importResumed.value
        if fresh, !translates { try await agent.library.setTranslatesNew(false) }
        if fresh, downloadMedia { try await agent.library.setMediaDownload(.init(enabled: true, sources: [Source.x.id])) }
        return TestAgent(agent: agent, library: library)
    }

    /// 假向量服务的脚本
    static let fakeEmbedding = URL(filePath: #filePath).deletingLastPathComponent().appending(path: "../../../../工具/全链路检查/假向量服务.py").standardizedFileURL
    /// 假语音识别服务的脚本
    static let fakeSpeech = URL(filePath: #filePath).deletingLastPathComponent().appending(path: "../../../../工具/全链路检查/假语音识别服务.py").standardizedFileURL

    /// 假认图服务的脚本
    static let fakePictures = URL(filePath: #filePath).deletingLastPathComponent().appending(path: "../../../../工具/全链路检查/假认图服务.py").standardizedFileURL

    func stop(keepLibrary: Bool = false) {
        let stopping = agent.stop()
        if keepLibrary {
            Self.leaving.withLock { $0[library] = stopping }
        } else {
            try? FileManager.default.removeItem(at: library)
        }
    }

    /// 停了、还在收尾的后台，按资料库记着
    private static let leaving = Mutex<[URL: Task<Void, Never>]>([:])

    /// 同一个资料库上再开一个之前，等旧的真停完：真用的时候旧的整个退了才开新的。不等的话，旧的收尾时把下到一半的文件改成正式名字，
    /// 新的正往里写，就再也接不上（待定第 233 张）。满 30 秒还没停完就不等了，说一句，后面照旧
    private static func waitForLast(on library: URL) async throws {
        guard let stopping = leaving.withLock({ $0.removeValue(forKey: library) }) else { return }
        let stopped = Mutex(false)
        Task {
            await stopping.value
            stopped.withLock { $0 = true }
        }
        let from = ContinuousClock.now
        while !stopped.withLock({ $0 }) {
            if ContinuousClock.now - from > .seconds(30) { return print("⚠ 旧的后台 30 秒还没停完，不等了：\(library.lastPathComponent)") }
            try await Task.sleep(for: .milliseconds(5))
        }
    }

    /// 窗口用的接口：外框转过来的请求不带 Origin
    func get(_ path: String, origin: String? = nil) async throws -> Reply {
        try await send("GET", path, origin: origin)
    }

    /// wait：最多等几秒回话（备份要等 restic 算密码的钥匙，电脑忙时一次要好几秒，备份的检查等久一点）。
    /// 默认 120 秒：只是「后台有没有回话」的耐心，没有检查拿它判对错，真卡死的照样抓得到，只是晚一点报。原来 10 秒、后来 30 秒，
    /// CI 里几路同时跑、这台 Mac 也忙的时候，假后台抢不到线程就过线（2026-12-02 #284、2026-12-23 #669）。
    /// 别放到 180 秒：一行输出都没有满 180 秒，整段就被停掉了（工具/跑检查.py 的盯着跑），看不出是哪一条
    func post(_ path: String, _ body: JSONValue, origin: String? = pluginOrigin, wait: Double = RawHTTP.patience) async throws -> Reply {
        try await send("POST", path, body: try body.encoded(), origin: origin, wait: wait)
    }

    func send(_ method: String, _ path: String, body: Data = Data(), origin: String? = pluginOrigin,
              contentLength: Int? = nil, wait: Double = RawHTTP.patience) async throws -> Reply {
        var head = "\(method) \(path) HTTP/1.1\r\nHost: 127.0.0.1\r\nContent-Type: application/json\r\n"
        if let origin { head += "Origin: \(origin)\r\n" }
        head += "Content-Length: \(contentLength ?? body.count)\r\n\r\n"
        return try Self.reply(try await RawHTTP.exchange(port: agent.port, Data(head.utf8) + body, wait: wait))
    }

    /// 拆一个原样的回话（共享端口的检查也用，TestAgent+Sharing）
    static func reply(_ raw: Data) throws -> Reply {
        guard let end = raw.firstRange(of: Data("\r\n\r\n".utf8)), let text = String(data: raw[..<end.lowerBound], encoding: .utf8) else {
            throw RawHTTP.Failure(description: "回话看不懂：\(String(decoding: raw, as: UTF8.self))")
        }
        var lines = text.components(separatedBy: "\r\n")
        let status = Int(lines.removeFirst().split(separator: " ")[1]) ?? 0
        var headers: [String: String] = [:]
        for line in lines {
            let parts = line.split(separator: ":", maxSplits: 1)
            headers[parts[0].lowercased()] = parts.count > 1 ? parts[1].trimmingCharacters(in: .whitespaces) : ""
        }
        let rest = Data(raw[end.upperBound...])
        // 写明不是 JSON 的（原版网页）不按 JSON 读，原样的字节在 data 里
        let json = headers["content-type"].map { $0.hasPrefix("application/json") } ?? true
        return Reply(status: status, headers: headers, body: rest.isEmpty || !json ? .null : try JSONValue.parse(rest), data: rest)
    }

    /// 核心库里的收藏，每行一个字典
    func items() throws -> [[String: SQLite.Value]] {
        let database = try SQLite(path: library.appending(path: "数据库/核心库.sqlite").path)
        let columns = ["source", "source_id", "url", "author_id", "author_handle", "published_at", "saved_at", "updated_at", "folder", "read_state"]
        return try database.rows("SELECT \(columns.joined(separator: ", ")) FROM items ORDER BY id").map { row in
            Dictionary(uniqueKeysWithValues: zip(columns, row))
        }
    }

    /// 核心库里随便查点什么
    func rows(_ query: String) throws -> [[SQLite.Value]] {
        try SQLite(path: library.appending(path: "数据库/核心库.sqlite").path).rows(query)
    }

    /// 等后台把排队的图片都下完
    func downloaded() async { await agent.downloads.idle() }

    /// 等慢慢下的队伍（补下载）都停下来
    func backfilled() async { await agent.slow.idle() }

    func sql(_ statement: String) throws {
        try SQLite(path: library.appending(path: "数据库/核心库.sqlite").path).execute(statement)
    }

    /// 某个作者文件夹里的收藏文件夹名
    func folders(author: String) throws -> [String] {
        let url = library.appending(path: "收藏/X/\(author)")
        guard FileManager.default.fileExists(atPath: url.path) else { return [] }
        return try FileManager.default.contentsOfDirectory(atPath: url.path).filter { !$0.hasPrefix(".") }.sorted()
    }

    func rawData(_ folder: String) throws -> JSONValue {
        try JSONValue.parse(Data(contentsOf: library.appending(path: folder).appending(path: ".原始数据.json")))
    }

    func contents(_ folder: String) throws -> String {
        try String(contentsOf: library.appending(path: folder).appending(path: "内容.md"), encoding: .utf8)
    }

    func tweetIds(_ folder: String) throws -> [String] {
        try (rawData(folder)["tweets"].array ?? []).compactMap { $0["rest_id"].string }
    }
}

/// 检查里能往前拨的钟：看重新抓取时哪些时间跟着变、哪些不变
/// 假的这台电脑：多久没人动、插没插电由检查定，时间跟着假时钟
final class TestMachine: @unchecked Sendable {
    private let lock = NSLock()
    private let clock: TestClock
    private var idleSeconds: TimeInterval = 0
    private var power = true

    init(clock: TestClock) { self.clock = clock }

    var state: BackupSchedule.Machine { lock.withLock { .init(now: clock.date, idle: idleSeconds, onPower: power) } }
    func set(idle: TimeInterval? = nil, onPower: Bool? = nil) {
        lock.withLock {
            if let idle { idleSeconds = idle }
            if let onPower { power = onPower }
        }
    }
}

final class TestClock: @unchecked Sendable {
    private let lock = NSLock()
    private var current = TestAgent.now

    var date: Date { lock.withLock { current } }

    func advance(days: Double) { lock.withLock { current += days * 86_400 } }
    func advance(hours: Double) { lock.withLock { current += hours * 3_600 } }
    func advance(seconds: Double) { lock.withLock { current += seconds } }
}

/// 最简单的 HTTP 客户端：连上、发一整段字节、收到对方断开为止。故意不用 URLSession，好发「只有头、正文说有 16MB」这种请求
enum RawHTTP {
    struct Failure: Error, CustomStringConvertible { let description: String }

    /// 等后台回话的默认耐心（秒），见 TestAgent.post 的说明
    static let patience: Double = 120

    /// 没限同时跑几条时，超时多半是这个原因：直接敲 swift test，几百条一起跑，各自的假后台抢不到线程，成片超时，看着像代码坏了
    /// （2026-12-03 撞到过，docs/事故档案.md「Swift 全套直接跑成片超时」）。工具/跑Swift测试.py 限着同时跑几条
    static var unlimitedHint: String {
        ProcessInfo.processInfo.environment["SWT_EXPERIMENTAL_MAXIMUM_PARALLELIZATION_WIDTH"] == nil
            ? "（没限同时跑几条：整套一起跑要用 工具/跑Swift测试.py，直接敲 swift test 几百条同时跑，假后台抢不到线程就会成片超时）" : ""
    }

    /// 等满默认的耐心还没回话：说出是哪一句，再另问一句，分得出是这一句自己卡住、还是整个后台都没在回话
    static func exchange(port: UInt16, _ request: Data, wait: Double = patience) async throws -> Data {
        do {
            return try await once(port: port, request, wait: wait)
        } catch let failure as Failure where wait >= patience {
            let line = String(decoding: request.prefix { $0 != UInt8(ascii: "\r") }, as: UTF8.self)
            let other = try? await once(port: port, Data("GET / HTTP/1.1\r\nHost: 127.0.0.1\r\nContent-Length: 0\r\n\r\n".utf8), wait: 5)
            let rest = other?.isEmpty == false ? "这时另问一句马上回了：是这一句自己卡住" : "这时另问一句，5 秒也没回：整个后台没在回话"
            throw Failure(description: "\(failure)：\(line)（\(rest)）")
        }
    }

    private static func once(port: UInt16, _ request: Data, wait: Double) async throws -> Data {
        let connection = NWConnection(host: "127.0.0.1", port: NWEndpoint.Port(rawValue: port)!, using: .tcp)
        let finished = Once<Data>()  // 收完、连接失败、超时，只算先到的那个
        return try await withCheckedThrowingContinuation { continuation in
            finished.wait(continuation)
            connection.stateUpdateHandler = { state in
                if case .failed(let error) = state { finished.resume(.failure(error)) }
            }
            connection.start(queue: .global())
            connection.send(content: request, completion: .contentProcessed { _ in })
            read(connection, Received(), finished)
            // 后台不回话时别让检查一直卡着。不攥着连接：Linux 的替身要到没人用了才真关，攥着就每问一句多占一个文件号、占满这么久，
            // 同时开着的过了一千三百多个，系统起程序时列名单会读过界、整个检查程序崩掉（2026-12-23「后台 6/7」）
            DispatchQueue.global().asyncAfter(deadline: .now() + wait) { [weak connection] in
                // 早答完的那些到点也会来这里：连接已经放掉了，不用去看
                let scene = connection == nil ? "" : StuckSocket.scene(port: port)
                finished.resume(.failure(Failure(description: "\(Int(wait)) 秒没等到回话" + scene + unlimitedHint)))
                connection?.cancel()
            }
        }
    }

    private static func read(_ connection: NWConnection, _ received: Received, _ finished: Once<Data>) {
        connection.receive(minimumIncompleteLength: 1, maximumLength: 1 << 20) { data, _, done, error in
            if let data { received.data.append(data) }
            if done || error != nil {
                connection.cancel()
                finished.resume(.success(received.data))
            } else {
                read(connection, received, finished)
            }
        }
    }

    /// 只在收的回调里改，回调一个接一个来
    private final class Received: @unchecked Sendable {
        var data = Data()
    }
}

/// 等一个结果，只认第一次：收完、连接失败、超时可能从不同线程同时来报，只交出一次，所以加锁
private final class Once<Value: Sendable>: @unchecked Sendable {
    private let lock = NSLock()
    private var continuation: CheckedContinuation<Value, any Error>?

    func wait(_ continuation: CheckedContinuation<Value, any Error>) {
        lock.withLock { self.continuation = continuation }
    }

    func resume(_ result: Result<Value, any Error>) {
        let pending = lock.withLock { () -> CheckedContinuation<Value, any Error>? in
            defer { continuation = nil }
            return continuation
        }
        pending?.resume(with: result)
    }
}

extension BackfillPace {
    /// 检查用：两件之间隔的 1～3 秒不真等；歇的（网连不上歇一会儿再试、每 1000 个歇一次）照真的等，停掉后台时一起停
    /// （防：检查里的地址多半连不上，不真歇就会一直原地重试、白占着电脑）
    static let instant = BackfillPace(sleep: { _, seconds in
        if seconds > 3 { try await Task.sleep(for: .seconds(seconds)) }
    })

    /// 检查用：替随机数，回的是下限那么多个小时（隔的 1～3 秒回 3600，歇的 500～800 秒回 1800000），sleep 换成假的、不真等。
    /// 不照真的回一两秒：网站闲够了要隔的就不再隔，机器卡一下就少隔一回，数对不上（待定第 47 张、第 298 张）
    static let hours: @Sendable (ClosedRange<Double>) -> Double = { $0.lowerBound * 3600 }
}

extension ChatGPTEndpoints {
    /// 本机一个没人听的端口：检查里不接 FakeOpenAI 的，ChatGPT 一律连不上
    static let nobody = ChatGPTEndpoints(issuer: "http://127.0.0.1:9", api: "http://127.0.0.1:9/v1")
}
