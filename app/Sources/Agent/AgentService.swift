import Foundation
import Shared

// 常驻后台跑起来的样子：打开资料库，开始听本地接口。main 和检查都经这里启动，检查走的就是用户用的那一套。
struct AgentService: Sendable {
    let library: Library
    let downloads: Downloads
    /// 慢慢下的队伍：补下载、导入以后补头像（媒体下载第 02 张）
    let slow: SlowDownloads
    let links: XLinkCollector
    /// AI 模型名单（设置「AI 功能」，翻译要用哪个模型也问它）
    let ai: AIModelBook
    /// iPhone 快捷指令的收件箱（设置「收集」）
    let inbox: PhoneInbox
    /// Telegram 机器人（设置「收集」）
    let bot: TelegramBot
    /// 手机发来的、点过星的 GitHub 项目自己去收（GitHub这条线第 05 张）
    let gitHubCollector: GitHubCollector
    let biliCollector: BiliCollector
    let insCollector: InsCollector
    /// 跟着 GitHub 星标（设置「收集」，GitHub这条线第 07 张）
    let stars: StarFollower
    /// 备份（设置「备份」）
    let backups: Backups
    /// 到时候自动备份、好久没备份成发通知（第 29 张）
    let scheduler: BackupScheduler
    /// 从备份还原（第 30 张）
    let restorer: Restorer
    /// 导入旧推文数据库（第 35 张）
    let importer: OldTweetImporter
    let higithub: HiGitHubImporter
    /// 导出整条收藏（媒体下载第 04 张）
    let exporter: Exporter
    /// 视频转文字的队伍（视频转文字第 01 张）
    let transcriber: Transcriber
    /// 本地模型：语义搜索的下载、向量服务（搜索第 04 张）
    let semantic: SemanticSetup
    /// 本地模型：本地语音识别的下载、语音识别服务（视频转文字第 03 张）
    let speech: SpeechSetup
    /// 新存的马上算向量（搜索第 05 张）
    let semanticWorker: SemanticWorker
    /// 知识库里「找」用的索引和向量（检查也用：等它做完）
    let knowledgeFinder: KnowledgeFinder
    /// 新收藏自动放分类（快速决策和技能第 12 张）
    let filer: AutoFiler
    /// 图片照画面归类
    let photoFiler: PhotoFiler
    /// 新建分类以后在「尚未归类」里找一遍（快速决策和技能第 15 张）
    let categoryFinder: CategoryFinder
    /// 知识库的「拆」（知识库第 02 张）
    let extractor: Extractor
    /// 拆出来的归进知识树、写成正文（知识库第 05 张）
    let settler: Settler
    let introWriter: IntroWriter
    /// 把收藏里的提示词圈出来（提示词第 01 张）
    let promptGatherer: PromptGatherer
    let promptMatcher: PromptMatcher
    let autoTranslator: AutoTranslator
    let assistant: Assistant
    /// 把已有的 GitHub 项目重新整理一遍（GitHub这条线第 16 张）
    let reworker: Reworker
    let coverPainter: CoverPainter
    let shotFinder: ShotFinder
    /// 不急的什么时候算（本地处理队列，搜索第 06 张）
    let localQueue: LocalQueue
    let port: UInt16
    /// 普通网页的原版缺的，存下以后自己补（网页这条线第 03 张）
    let pageParts: PageParts
    let livePages: LivePages
    /// 共享给本机其他程序（docs/adr/0018）：开关、程序钥匙；那个服务（端口被占着没开起来是 nil）
    let sharing: ModelSharing
    let sharingServer: SharingServer?
    /// 开后台时以前存的收藏补记视频的那一遍（媒体下载第 03 张；检查等它跑完）
    let oldVideos: Task<Void, Never>
    /// 以前收的网页补拍封面、GitHub 说明书补图那一遍（ShotBackfill、ReadmeImages）
    let oldCovers: Task<Void, Never>
    /// 开后台时看上回导入旧推文要不要接着导的那一下（检查等它读完上回的记录，再自己另开导入器导，见 TestAgent.start）
    let importResumed: Task<Void, Never>
    private let server: HTTPServer

    struct PortTaken: Error, CustomStringConvertible {
        let port: UInt16
        var description: String { "端口 \(port) 已经有程序在听，可能已经开着一个 himind 后台" }
    }

    /// port 写 0 由系统挑一个空着的（检查用，绝不碰 17861）。now、timeZone 给检查固定时间和时区，network 给检查换成不上网的，
    /// eventsHold 给检查把推送的等待调短，secrets 给检查换成记在内存里的（不碰钥匙串）；
    /// phoneList 是手机发来的放在哪：只有用户的正式资料库才给提醒事项，不写就是资料库里的一个文件夹（碰不到用户的提醒事项），phoneEvery 隔多久看一眼；
    /// telegramSecrets 是机器人口令的那一组钥匙串（检查换成记在内存里的），telegramBase 是 Telegram 的接口（检查换成本机的假 Telegram），telegramRetry 连不上时隔多久再试；
    /// backupSecrets 是备份密码的那一组钥匙串（检查换成记在内存里的），speechSecrets 是语音识别密钥的那一组（同上），transcribeChunk 转文字时声音每几秒切一段（检查调短），restic 是备份程序在哪（应用里带的；检查给 工具/取外部程序.sh 下的），
    /// sftpCommand 给检查用：备份到服务器时不开 ssh，用这条命令当 SFTP 服务器；
    /// backupNotifier 是好久没备份成时怎么通知（只有装好的 himind 用系统通知），backupEvery 隔多久看一回该不该自动备份；
    /// restart 是从备份还原拿回数据库以后怎么重开后台（main 里退出，系统马上拉起；检查里另起一个），restoreRetry 还原断了隔多久再试；
    /// semanticSources 是语义搜索的运行环境和模型从哪下（检查换成本机的假下载源），embeddingScript 是向量服务的脚本（应用里带的；检查换成假的），
    /// embeddingIdle 向量服务闲多久叫它退出，photoCalm 图片照画面归类叫了以后等多久才判（PhotoFiler），semanticRetry 下载断了隔多久再要（本地语音识别也照它）；
    /// speechSources、speechScript、speechIdle 是本地语音识别的那三样（视频转文字第 03 张，同上）；
    /// machine 是本地处理队列看的这台电脑现在怎样（多久没人动、插没插电；检查换成假的），queueEvery 本地处理队列隔多久看一回，queueSlowPause 慢速时每条之间歇多久；
    /// memory 是两个本地模型的内存统筹从哪看可用内存（这台 Mac 的；检查版本机真跑写 --memory 假装少，检查里换成假的）
    /// stallSwitch：只给检查，开了以后多一条让资料库卡住的接口（StatusRoutes，待定 33）
    /// wechatEndpoints 是公众号原版里的视频现取时文章页去哪取（检查换成本机的假微信，WechatVideos）；
    /// shortLinks 是手机发来的小红书、抖音、Reddit 短链接去哪问跳到哪（检查换成本机的假服务，ShortLinks）
    /// gitHub 是手机发来的 GitHub 项目去哪取主页（检查换成本机的假 GitHub，GitHubClient），gitHubPace 是取一个歇多久、出错了等多久；
    /// starPace 是隔多久看一眼点了哪些星，starSecrets 是看星标的只读钥匙那一组钥匙串（检查换成记在内存里的）
    /// coverShot 是网页的原版怎么拍成封面（不写就在看不见的窗口里真拍，CoverShot；检查换成假的，不开窗口）
    /// finder 是像在访达里那样双击打开文件、把文件放进废纸篓（排版样式；检查换成假的，不真开编辑器、不往废纸篓里扔）
    /// liveTrial 是会动的网页怎么试放（不写就在看不见的窗口里真放，LiveTrial；检查换成假的，不开窗口）
    /// chatgptSecrets 是 ChatGPT 登录的那一组钥匙串（检查换成记在内存里的），chatgpt 是 OpenAI 的几个地址（检查换成本机的假 OpenAI）
    /// sharingPort 是共享给本机其他程序的那个服务听哪个端口（正式的 17862，检查写 0 由系统挑；docs/adr/0018），programSecrets 是各个程序钥匙的那一组钥匙串（检查换成记在内存里的）
    /// settleWeb 是查证时打开网页核原话用的（检查换到本机的假网站），settleOnline 是查证、写正文上不上网（上网那条路的检查里开着），
    /// settlePace 是归进知识树那件活隔多久再来（检查调短），introPace 是写项目介绍的（同上），coverPace 是重做封面的、shotPace 是去仓库里找封面的（同上）
    /// biliPlays 是记哔哩哔哩播放地址的（检查换成也认本机假服务器的），biliAPI 是问哔哩哔哩一条视频还在不在的接口（检查换到本机）；
    /// biliPages、biliPace 是手机发来的哔哩哔哩链接去哪问、歇多久，insPages、insPace 是 Instagram 的
    /// promptPace 是整理提示词那件活隔多久再来；promptEyes 是配图用的看图模型，不写就是语义搜索那个
    /// localTools 是找本机 AI 工具用的（本机 AI 工具第 03 张，LocalToolSearch.system）：只有装好的 himind 开着用户的资料库时给，
    /// 检查、检查版不给，不跑用户的登录 shell、不碰用户装的 AI 工具
    static func start(library root: URL, port: UInt16, now: @escaping @Sendable () -> Date = { Date() }, timeZone: TimeZone = .current,
                      network: URLSessionConfiguration = Downloads.network,
                      eventsHold: Duration = .seconds(WindowAPI.holdSeconds),
                      linkEndpoints: XLinkClient.Endpoints = .live, wechatEndpoints: WechatVideos.Endpoints = .live,
                      shortLinks: ShortLinks.Endpoints = .live, gitHub: GitHubClient.Endpoints = .live, gitHubPace: CollectQueue.Pace = .init(),
                      starPace: StarFollower.Pace = .init(), starSecrets: any AISecrets = KeychainSecrets.gitHubStars,
                      secrets: any AISecrets = KeychainSecrets.live,
                      phoneList: PhoneList? = nil, phoneEvery: Duration = .seconds(10),
                      telegramSecrets: any AISecrets = KeychainSecrets.telegram, telegramBase: URL = TelegramBot.live,
                      telegramRetry: Duration = .seconds(30), backupSecrets: any AISecrets = KeychainSecrets.backup,
                      speechSecrets: any AISecrets = KeychainSecrets.transcribe, transcribeChunk: Double = 600,
                      restic: URL? = Restic.bundled, sftpCommand: String? = nil,
                      backupNotifier: any BackupNotifier = SilentNotifier(), backupEvery: Duration = .seconds(60),
                      restart: @escaping @Sendable () -> Void = {}, restoreRetry: Duration = Restorer.retryAfter,
                      backfillPace: BackfillPace = .live,
                      semanticSources: SemanticSources = .live, embeddingScript: URL? = EmbeddingService.bundledScript,
                      embeddingIdle: Duration = .seconds(600), photoCalm: Duration = .seconds(2), semanticRetry: Duration = .seconds(5),
                      speechSources: ModelDownloads = SpeechSources.live, speechScript: URL? = SpeechSetup.bundledScript, speechIdle: Duration = .seconds(600),
                      machine: (@Sendable () -> BackupSchedule.Machine)? = nil, queueEvery: Duration = .seconds(60),
                      queueSlowPause: Duration = .seconds(3), memory: MemoryGate.Reading = .system(SystemMemory.available),
                      searchHold: HoldTimer = .after(MemoryGate.searchHold), stallSwitch: Bool = false,
                      sources: [Source] = Source.all, localAskers: @escaping LocalAskers = { _, _ in nil },
                      finder: FinderActions = .system, localTools: LocalToolSearch.Tools? = nil,
                      chatgptSecrets: any AISecrets = KeychainSecrets.chatgpt, chatgpt endpoints: ChatGPTEndpoints = .live,
                      sharingPort: UInt16 = 0, programSecrets: any AISecrets = KeychainSecrets.programs,
                      bundledPlugin: String? = PluginHome.bundledVersion(), youtubeReleases: YouTubeToolReleases? = nil,
                      liveTrial: LivePages.Trial? = nil, coverShot: CoverShot.Take? = nil, videoConverter: VideoConverter = .live,
                      settleWeb: WebQuotes? = nil, settleOnline: Bool = Settler.online, settlePace: Settler.Pace = .init(),
                      introPace: IntroWriter.Pace = .init(), coverPace: CoverPainter.Pace = .init(), shotPace: ShotFinder.Pace = .init(),
                      biliPlays: BiliPlays? = nil, biliAPI: URL = BiliVideoFile.live,
                      biliPages: PublicPages.Endpoints = .live, biliPace: CollectQueue.Pace = BiliCollector.pace,
                      insPages: PublicPages.Endpoints = .live, insPace: CollectQueue.Pace = InsCollector.pace, translatePace: AutoTranslator.Pace = .init(),
                      promptPace: PromptGatherer.Pace = .init(), promptEyes: (any PictureEyes)? = nil,
                      assistantLimits: Assistant.Limits = .init(), askPace: AskPace = AskPace()) throws -> AgentService {
        // 从备份还原拿回的数据库在等着换上：打开资料库之前换（第 30 张）
        RestoreRecord.swapIfPending(root)
        let library = try Library(root: root, now: now, timeZone: timeZone, sources: sources)
        // 公众号原版里的视频：窗口点了现取、下载工人要下时也找它现取文章页拿新地址（公众号这条线第 20、23 张）
        let wechatVideos = WechatVideos(library: library, network: network, endpoints: wechatEndpoints)
        // 没有字幕的 YouTube 视频转文字、导出 YouTube 视频、哔哩哔哩的视频下到本机要的两样小工具，放在资料库的运行环境里（YouTube这条线第 08、09 张；检查换成本机的假 GitHub）
        let youtubeTools = YouTubeTools(runtimes: library.folder(.runtimes), releases: youtubeReleases ?? .live(network: network),
                                        download: FileDownload(network: network, retryAfter: semanticRetry), now: library.now)
        let bili = BiliVideoFile(plays: biliPlays ?? BiliPlays(now: library.now), tools: youtubeTools, network: network, api: biliAPI)
        let downloads = Downloads(library: library, network: network, wechat: { try await wechatVideos.request(item: $0, video: $1) },
                                  bili: bili, shot: coverShot)
        // 慢慢下的队伍：补下载和几条一起导出在这里按网站轮流（同一网站一次一个）
        let turns = HostTurns(pace: backfillPace)
        let slow = SlowDownloads(library: library, fetcher: downloads.fetcher, turns: turns)
        // 本机 AI 工具：和找一样只在装好的 himind 里接上（检查、检查版不跑真的 claude，检查里给假的问法）
        let localAsk = localTools.map { _ in
            LocalAsk(stored: { id in try await library.localToolInUse(id) }, home: FileManager.default.homeDirectoryForCurrentUser)
        }
        // 用 ChatGPT 订阅（第 05 张）：登录存在钥匙串，问的时候直接问 OpenAI 的接口
        let chatgpt = ChatGPTAccount(secrets: chatgptSecrets, endpoints: endpoints, network: network, now: now, pace: askPace)
        let ai = AIModelBook(library: library, secrets: secrets, client: AIClient(network: network, pace: askPace), localTools: localAsk?.askers ?? localAskers,
                             localSearch: localTools.map { LocalToolSearch(library: library, tools: $0) }, accounts: { chatgpt.askers($0, $1) })
        // 手机发来的公众号链接、拿不全的推文：快捷指令、Telegram 记进收件箱的名单，插件存下那一条就划掉（公众号这条线第 09、17 张）
        // GitHub 的项目 himind 自己去收（GitHub这条线第 05 张）
        let gitHubClient = GitHubClient(network: network, endpoints: gitHub)
        let gitHubCollector = GitHubCollector(library: library, downloads: downloads, client: gitHubClient, pace: gitHubPace)
        let stars = StarFollower(library: library, client: gitHubClient, collector: gitHubCollector, secrets: starSecrets, pace: starPace)
        // 手机发来的哔哩哔哩视频、动态、专栏（哔哩哔哩这条线第 10 张）、Instagram 的公开帖子（Instagram这条线第 08 张）也自己去收
        let biliCollector = BiliCollector(library: library, downloads: downloads, client: BiliClient(network: network, endpoints: biliPages), pace: biliPace)
        let insCollector = InsCollector(library: library, downloads: downloads, client: InsClient(network: network, endpoints: insPages), pace: insPace)
        let waiting = WaitingLinks(library: library, short: ShortLinks(network: network, endpoints: shortLinks), github: gitHubCollector,
                                   bili: biliCollector, ins: insCollector)
        let links = XLinkCollector(library: library, downloads: downloads, client: XLinkClient(network: network, endpoints: linkEndpoints), waiting: waiting)
        let inbox = PhoneInbox(library: library, collector: links, waiting: waiting,
                               list: phoneList ?? .folder(root.appending(path: "手机发来的")), every: phoneEvery)
        let bot = TelegramBot(library: library, collector: links, waiting: waiting, secrets: telegramSecrets, base: telegramBase,
                              network: network, retry: telegramRetry)
        let backups = Backups(library: library, secrets: backupSecrets, program: restic ?? URL(filePath: "/没有/restic"), sftpCommand: sftpCommand)
        let scheduler = BackupScheduler(backups: backups, notifier: backupNotifier, every: backupEvery)
        let restorer = Restorer(library: library, backups: backups, restart: restart, retry: restoreRetry)
        let importer = OldTweetImporter(library: library, downloads: downloads, slow: slow)
        let higithub = HiGitHubImporter(library: library, downloads: downloads, collector: gitHubCollector)
        let exporter = Exporter(library: library, fetcher: downloads.fetcher, turns: turns,
                                youtube: YouTubeVideoFile(download: YouTubeDownload(tools: youtubeTools, browser: "chrome"), converter: videoConverter))
        // 本地模型（语义搜索、本地语音识别）共用的 uv、Python 一次只让一个装
        let modelDownload = FileDownload(network: network, retryAfter: semanticRetry)
        let runtimeTurns = RuntimeTurns()
        // 两个本地模型要把模型装进内存前都问它：内存够一起跑，不够先卸闲着的、再不够排队（docs/adr/0012）
        // 按意思搜要用内存时后台在做的让路，搜完向量模型留 searchHold（一分钟）再让回去（第 04 张）
        let memoryGate = MemoryGate(memory, hold: searchHold)
        let speech = SpeechSetup(library: library, downloads: speechSources, download: modelDownload, turns: runtimeTurns, idle: speechIdle, script: speechScript,
                                 memory: memoryGate)
        let speechSettings = SpeechSettings(library: library, secrets: speechSecrets, network: network, local: speech, pace: askPace)
        let translator = Translator()
        let transcriber = Transcriber(library: library, settings: speechSettings, fetcher: downloads.fetcher, tidier: TranscriptTidier(),
                                      translator: translator,
                                      models: ai, youtube: YouTubeAudio(tools: youtubeTools, browser: "chrome"), chunk: transcribeChunk,
                                      converter: videoConverter)
        let semantic = SemanticSetup(library: library, models: ai, sources: semanticSources, download: modelDownload, turns: runtimeTurns,
                                     service: EmbeddingService(idle: embeddingIdle, memory: memoryGate), script: embeddingScript)
        let localQueue = LocalQueue(library: library, setup: semantic, machine: machine ?? MachineState.live(now: library.now),
                                    calendar: library.backupCalendar, every: queueEvery, slowPause: queueSlowPause)
        let semanticWorker = SemanticWorker(library: library, setup: semantic, queue: localQueue)
        // 知识库里「找」用的索引和向量：知识库一改就跟上
        let knowledgeFinder = KnowledgeFinder(library: library, setup: semantic, hold: eventsHold)
        let filer = AutoFiler(library: library, models: ai)
        let photoFiler = PhotoFiler(library: library, setup: semantic, calm: photoCalm)
        let categoryFinder = CategoryFinder(library: library, models: ai)
        // 知识库的「拆」：照队伍一件一件做；视频没转过文字的先排给转文字那件活
        let extractor = Extractor(library: library, models: ai, transcribe: { [transcriber] ids in _ = try await transcriber.startMany(ids, tools: false) })
        // 拆出来的归进知识树、写成正文；查证时顺带看看用户别的收藏里有没有说同一件事的
        let search = SemanticSearch(library: library, setup: semantic, hold: eventsHold)
        let settler = Settler(library: library, models: ai, web: settleWeb ?? WebQuotes(network: network),
                              near: { (try? await search.near($0, limit: 12)) ?? [] }, finder: knowledgeFinder, online: settleOnline, pace: settlePace)
        // AI 给 GitHub 项目写中文介绍（GitHub这条线第 08 张）；换了模型、标签表以后全部重新整理（第 16 张）
        let introWriter = IntroWriter(library: library, models: ai, pace: introPace), reworker = Reworker(library: library, models: ai, pace: introPace)
        let promptMatcher = PromptMatcher(library: library, eyes: promptEyes ?? SemanticEyes(setup: semantic))
        let promptGatherer = PromptGatherer(library: library, models: ai, downloads: downloads, matcher: promptMatcher, pace: promptPace)
        let autoTranslator = AutoTranslator(library: library, models: ai, translator: translator, pace: translatePace)
        // 给 GitHub 项目换封面、重做封面（第 09 张）
        let coverDesk = CoverDesk(library: library, fetcher: downloads.fetcher)
        let coverPainter = CoverPainter(library: library, models: ai, fetcher: downloads.fetcher, desk: coverDesk, pace: coverPace)
        // 没有封面的去仓库里找一张（第 18 张）
        let shotFinder = ShotFinder(library: library, client: gitHubClient, fetcher: downloads.fetcher, secrets: starSecrets, pace: shotPace)
        // 共享给本机其他程序（docs/adr/0018）：下好、开着的本地模型照 OpenAI 的写法给别的程序用；端口被占着时后台照常开，设置里说为什么
        let sharing = ModelSharing(library: library, secrets: programSecrets), readers = ModelSharing(library: library, secrets: programSecrets, list: .readers)
        let shared: [any SharedModel] = [SemanticShare(setup: semantic, sources: semanticSources), SpeechShare(setup: speech, sources: speechSources)]
        let localFiles = LocalFileRoutes(library: library), desk = ExtractDesk(library: library, models: ai, extractor: extractor, settler: settler)
        // 其他 AI 看收藏和知识库、往里存（知识库第 07 张），也挂在这个端口上
        let saver = SaverTools(library: library, links: LinkSaver(library: library, collector: links, waiting: waiting), files: localFiles, desk: desk)
        // 助手找和读的也是给其他 AI 的那一套
        let tools = ReaderTools(library: library, search: search, finder: knowledgeFinder), door = MCPDoor(tools: tools, saver: saver), deeds = DeedDoor()
        let assistant = Assistant(library: library, models: ai, tools: tools, door: deeds, web: .init(library, settleWeb, network), limits: assistantLimits)
        let (sharingServer, sharingError) = SharingServer.open(port: sharingPort, sharing: sharing, models: shared, readers: readers, door: door)
        // 资料库里来了活叫谁醒过来：开本地接口之前接上，收进来的第一条也不漏
        AgentBells(transcriber: transcriber, semanticWorker: semanticWorker, localQueue: localQueue, photoFiler: photoFiler, filer: filer,
                   knowledgeFinder: knowledgeFinder, categoryFinder: categoryFinder, introWriter: introWriter, shotFinder: shotFinder, extractor: extractor,
                   settler: settler, promptGatherer: promptGatherer, promptMatcher: promptMatcher, autoTranslator: autoTranslator, videoFiller: links.videos)
            .listen(to: library, assistant)
        // 普通网页的原版缺的字体、没载入的图，存下以后自己补（网页这条线第 03 张）；原版齐了，封面用截图的照它重拍（第 10 张）
        let pageParts = PageParts(library: library, network: network) { [covers = downloads.fetcher.covers] in await covers.add($0) }
        let livePages = liveTrial.map { LivePages(library: library, trial: $0) } ?? LivePages(library: library)
        let server: HTTPServer
        // 本地接口真在哪个端口（写 0 的服务开起来才知道）：视频详情里 YouTube 中转页的地址照它写
        let bound = BoundPort()
        do {
            let plugin = PluginRoutes(library: library, downloads: downloads, undo: SaveUndo(now: library.now),
                                      afterCollect: waiting.collected, afterCheck: waiting.seen, isWaiting: waiting.isWaiting,
                                      bundled: bundledPlugin)
            let window = WindowRoutes(library: library, hold: eventsHold, hurry: { await restorer.hurry($0) }, opened: { await gitHubCollector.open($0) },
                                      semantic: search, related: RelatedProjects(library: library, setup: semantic), port: bound)
            let youtube = YouTubeEmbedRoutes()
            let images = ListImageRoutes(library: library, wechatVideos: wechatVideos)
            let wechatVideoRoutes = WechatVideoRoutes(videos: wechatVideos)
            let pages = PageRoutes(library: library, parts: pageParts)
            let packs = PagePackRoutes(library: library, parts: pageParts)
            let live = LivePageRoutes(library: library, pages: livePages)
            let status = StatusRoutes(library: library, stallSwitch: stallSwitch)
            let storage = StorageMeter(library: library)
            let settings = SettingsRoutes(library: library, downloads: downloads, storage: storage, bundledPlugin: bundledPlugin)
            let marks = MarkRoutes(library: library)
            let categories = CategoryRoutes(library: library)
            let knowledge = KnowledgeRoutes(library: library, finder: knowledgeFinder, settler: settler, more: .init(library: library, search: search))
            let knowledgeFind = KnowledgeFindRoutes(finder: knowledgeFinder)
            let extracts = ExtractRoutes(desk: desk, trials: ExtractTrials(library: library, models: ai))
            let trash = TrashRoutes(library: library, downloads: downloads, slow: slow)
            let authors = AuthorRoutes(library: library)
            let comments = CommentRoutes(library: library)
            let filing = FilingRoutes(library: library)
            let finds = FindRoutes(library: library)
            let reasons = ReasonRoutes(library: library)
            let models = AIModelRoutes(book: ai, semantic: semantic)
            let chatgptRoutes = ChatGPTRoutes(account: chatgpt)
            let translate = TranslateRoutes(library: library, book: ai, translator: translator, auto: autoTranslator)
            let phone = PhoneRoutes(inbox: inbox, bot: bot, waiting: waiting, links: saver.links)
            let starRoutes = StarRoutes(follower: stars, library: library)
            let backup = BackupRoutes(backups: backups)
            let restore = RestoreRoutes(restorer: restorer)
            let imports = ImportRoutes(importer: importer)
            let higithubRoutes = HiGitHubRoutes(importer: higithub)
            let introRoutes = IntroRoutes(writer: introWriter, library: library), reworkRoutes = ReworkRoutes(reworker: reworker, library: library)
            let homeDesk = ProjectHomeDesk(library: library)
            let homeRoutes = ProjectHomeRoutes(desk: homeDesk, library: library), tagRoutes = TagRoutes(desk: homeDesk, library: library)
            let coverRoutes = CoverRoutes(desk: coverDesk, painter: coverPainter, library: library)
            let promptRoutes = PromptRoutes(gatherer: promptGatherer, translator: autoTranslator.prompts, trial: PromptTrial(library: library, models: ai),
                                            library: library)
            let backfill = BackfillRoutes(library: library, slow: slow, downloads: downloads, storage: storage)
            let videos = VideoRoutes(library: library, downloads: downloads)
            let media = MediaRoutes(library: library, downloads: downloads, slow: slow, storage: storage, converter: videoConverter)
            let originals = OriginalRoutes(library: library, fetcher: downloads.fetcher)
            let exports = ExportRoutes(exporter: exporter)
            let transcribe = TranscribeRoutes(settings: speechSettings, transcriber: transcriber)
            let youtubeToolRoutes = YouTubeToolsRoutes(tools: youtubeTools)
            let local = LocalModelRoutes(semantic: semantic, speech: speech, queue: localQueue, storage: storage)
            let startList = StartRoutes(library: library, ai: ai, importer: importer, semantic: semantic)
            let stats = StatsRoutes(library: library)
            // 设置「排版样式」（公众号这条线第 10 张）另给 typeset
            let typeset = TypesetStyleRoutes(styles: TypesetStyles(library: library, finder: finder))
            // 设置「给其他 AI 用」那一页
            let sharingRoutes = SharingRoutes(library: library, sharing: sharing, readers: readers, port: sharingServer?.port ?? sharingPort,
                                              models: shared, error: sharingError)
            let assistantRoutes = AssistantRoutes(assistant: assistant)
            // 照地址分给各自的那一份（各自再查是谁来的），都不是的给插件
            server = try HTTPServer(port: port, maxBodyBytes: PluginProtocol.maxPageBytes, handler: deeds.open { request in
                if request.path == AgentStatus.path || request.path == AgentStatus.stallPath { return await status.handle(request) }
                if request.path.hasPrefix(ListImage.prefix + "/") { return await images.handle(request) }
                if request.path == YouTubeEmbed.path { return await youtube.handle(request) }
                if request.path.hasPrefix(PageFile.prefix + "/") { return await pages.handle(request) }
                if request.path == PluginProtocol.Path.page { return await packs.handle(request) }
                if request.path == LiveAddress.prefix || request.path.hasPrefix(LiveAddress.prefix + "/") { return await live.handle(request) }
                if WindowAPI.paths.contains(request.path) { return await window.handle(request) }
                if MarkAPI.paths.contains(request.path) { return await marks.handle(request) }
                if CategoryAPI.paths.contains(request.path) { return await categories.handle(request) }
                if request.path == KnowledgeAPI.find { return await knowledgeFind.handle(request) }
                if KnowledgeAPI.paths.contains(request.path) { return await knowledge.handle(request) }
                if KnowledgeAPI.extracts.contains(request.path) { return await extracts.handle(request) }
                if TrashAPI.paths.contains(request.path) { return await trash.handle(request) }
                if AuthorAPI.paths.contains(request.path) { return await authors.handle(request) }
                if CommentAPI.paths.contains(request.path) { return await comments.handle(request) }
                if FilingAPI.paths.contains(request.path) { return await filing.handle(request) }
                if FindAPI.paths.contains(request.path) { return await finds.handle(request) }
                if ReasonAPI.paths.contains(request.path) { return await reasons.handle(request) }
                if SettingsAPI.paths.contains(request.path) { return await settings.handle(request) }
                if AIModelAPI.paths.contains(request.path) { return await models.handle(request) }
                if ChatGPTAPI.paths.contains(request.path) { return await chatgptRoutes.handle(request) }
                if TranslateAPI.paths.contains(request.path) { return await translate.handle(request) }
                if PhoneAPI.paths.contains(request.path) || TelegramAPI.paths.contains(request.path) { return await phone.handle(request) }
                if GitHubStarsAPI.paths.contains(request.path) { return await starRoutes.handle(request) }
                if BackupAPI.paths.contains(request.path) || TidyAPI.paths.contains(request.path) { return await backup.handle(request) }
                if RestoreAPI.paths.contains(request.path) { return await restore.handle(request) }
                if ImportAPI.paths.contains(request.path) { return await imports.handle(request) }
                if HiGitHubAPI.paths.contains(request.path) { return await higithubRoutes.handle(request) }
                if ProjectIntroAPI.paths.contains(request.path) { return await introRoutes.handle(request) }
                if ProjectReworkAPI.paths.contains(request.path) { return await reworkRoutes.handle(request) }
                if ProjectHomeAPI.paths.contains(request.path) { return await homeRoutes.handle(request) }
                if ProjectTagsAPI.paths.contains(request.path) { return await tagRoutes.handle(request) }
                if ProjectCoverAPI.paths.contains(request.path) { return await coverRoutes.handle(request) }
                if PromptAPI.paths.contains(request.path) { return await promptRoutes.handle(request) }
                if AssistantAPI.paths.contains(request.path) { return await assistantRoutes.handle(request) }
                if BackfillAPI.paths.contains(request.path) { return await backfill.handle(request) }
                if VideoAPI.paths.contains(request.path) { return await videos.handle(request) }
                if WechatVideoAPI.paths.contains(request.path) { return await wechatVideoRoutes.handle(request) }
                if LocalFilesAPI.paths.contains(request.path) { return await localFiles.handle(request) }
                if MediaAPI.paths.contains(request.path) { return await media.handle(request) }
                if OriginalAPI.paths.contains(request.path) { return await originals.handle(request) }
                if ExportAPI.paths.contains(request.path) { return await exports.handle(request) }
                if TranscribeAPI.paths.contains(request.path) { return await transcribe.handle(request) }
                if YouTubeToolsAPI.paths.contains(request.path) { return await youtubeToolRoutes.handle(request) }
                if LocalModelAPI.paths.contains(request.path) { return await local.handle(request) }
                if SharingRoutes.paths.contains(request.path) { return await sharingRoutes.handle(request) }
                if StartAPI.paths.contains(request.path) { return await startList.handle(request) }
                if TypesetStyleAPI.paths.contains(request.path) { return await typeset.handle(request) }
                if StatsAPI.paths.contains(request.path) { return await stats.handle(request) }
                return await plugin.handle(request)
            })
        } catch let failure as HTTPServer.Failure where failure.portTaken {
            sharingServer?.stop()
            throw PortTaken(port: port)
        }
        bound.set(server.port)
        server.start()
        // 上次没下完的接着下，失败过的再试一次；缓存被清了就重做缩略图
        Task {
            try? await library.retryFailedDownloads()
            // 小绿书列表那张图换成第一张图（只一回，Library+WechatNoteCovers）：放在 kick 前，新的第一张图的缩略图这一轮就补做
            await library.redoWechatNoteCovers()
            // 以前存的小红书，内容.md 里没下的图改写成转好 JPG 的地址（只一回，Library+XhsContentsLinks）
            await library.relinkXhsContentsOnce()
            // 之前收进来的本机视频补上画面搜索（只一回，Library+LocalScenes）
            await library.queueLocalScenesOnce()
            await downloads.kick()
        }
        // 上回补下载没补完、没暂停：接着慢慢下（下好的不重下）
        Task { await slow.kick() }
        // 以前存的收藏补记视频（媒体下载第 03 张，只记地址）：一条一条来，中间收件、取列表照常（每条单独进资料库）
        let oldVideos = Task.detached(priority: .utility) { await library.recordOldVideos() }
        // 以前收的、网页没给封面的，照原版补拍一张（网页这条线第 10 张）；GitHub 说明书里的图排进慢慢下（GitHub这条线第 18 张）。都只一回
        let oldCovers = Task.detached(priority: .utility) {
            await ReadmeImages.run(library, slow)
            await ShotBackfill.run(library, downloads)
        }
        // 上回网页的原版还有没补下的：接着补
        Task { await pageParts.resume() }
        Task { await livePages.resume() }
        // 上次开着手机收集就接着看收件箱；钥匙串里有机器人的口令就接着等消息
        Task {
            await gitHubCollector.resume()
            await biliCollector.resume()
            await insCollector.resume()
            await stars.resume()
        }
        Task { await inbox.resume() }
        Task { await bot.resume() }
        // 自动备份：每隔 backupEvery 看一回到没到时候；「整理备份」里定了恢复、上回没做完的也在这里接着做
        Task {
            await backups.whenRestored { await downloads.kick() }
            await scheduler.resume()
        }
        // 上回从备份还原没做完、没暂停：接着下
        Task { await restorer.resume() }
        // 上回导入旧推文没导完、没暂停：接着导
        let importResumed = Task {
            await importer.resume()
            await higithub.resume()
        }
        // 上回转文字没转完：在转的改回排着，接着转
        Task { await transcriber.resume() }
        // 上回点了「下载」语义搜索还没下好、没暂停：接着下；排着马上算的接着算
        Task { await semantic.resume() }
        Task { await semanticWorker.wake() }
        Task { await knowledgeFinder.wake() }
        Task { await filer.wake() }
        Task { await photoFiler.wake() }
        // 缺了地址的视频，自己去补（提示词第 17 张）
        Task { await links.videos.wake() }
        Task { await extractor.resume() }
        Task { await settler.resume() }
        Task { await introWriter.wake() }
        Task { await promptGatherer.wake() }
        Task { await promptMatcher.wake() }
        Task { await autoTranslator.wake() }
        Task { await reworker.wake() }
        Task { await coverPainter.wake() }
        Task { await shotFinder.resume() }
        // 上回点了「查找」还没找完、没停下：接着找
        Task { await categoryFinder.wake() }
        // 上回点了「下载」本地语音识别还没下好、没暂停：接着下
        Task { await speech.resume() }
        // 本地处理队列每分钟看一回：能用了补队伍，到时段了按门铃
        Task { await localQueue.resume() }
        return AgentService(library: library, downloads: downloads, slow: slow, links: links, ai: ai, inbox: inbox, bot: bot,
                            gitHubCollector: gitHubCollector, biliCollector: biliCollector, insCollector: insCollector, stars: stars, backups: backups,
                            scheduler: scheduler, restorer: restorer, importer: importer, higithub: higithub, exporter: exporter, transcriber: transcriber,
                            semantic: semantic, speech: speech,
                            semanticWorker: semanticWorker, knowledgeFinder: knowledgeFinder, filer: filer, photoFiler: photoFiler,
                            categoryFinder: categoryFinder, extractor: extractor, settler: settler, introWriter: introWriter, promptGatherer: promptGatherer,
                            promptMatcher: promptMatcher, autoTranslator: autoTranslator, assistant: assistant, reworker: reworker, coverPainter: coverPainter,
                            shotFinder: shotFinder, localQueue: localQueue, port: server.port,
                            pageParts: pageParts, livePages: livePages, sharing: sharing, sharingServer: sharingServer,
                            oldVideos: oldVideos, oldCovers: oldCovers, importResumed: importResumed, server: server)
    }

    /// 只有检查用（正式的后台是整个进程退掉）。各样是一件件停的，回的这件活做完才真停了
    @discardableResult
    func stop() -> Task<Void, Never> {
        server.stop()
        sharingServer?.stop()
        // 补记视频那一遍（以前存的收藏）跟着停：不然检查删了临时资料库，它还一条条接着试、每条报一回错
        oldVideos.cancel()
        oldCovers.cancel()
        return Task { [links, inbox, bot, gitHubCollector, biliCollector, insCollector, stars, backups, scheduler, restorer, importer, higithub, slow, exporter,
                transcriber, semantic, speech, semanticWorker, knowledgeFinder, filer, photoFiler, categoryFinder, localQueue, pageParts, extractor, settler,
                introWriter, promptGatherer, promptMatcher, autoTranslator, assistant, reworker, coverPainter, shotFinder, covers = downloads.fetcher.covers] in
            await pageParts.stop()
            await links.videos.stop()
            await covers.stop()
            await inbox.stop()
            await bot.stop()
            await stars.stop()
            await gitHubCollector.stop()
            await biliCollector.stop()
            await insCollector.stop()
            await scheduler.stop()
            await backups.stop()
            await restorer.stop()
            await importer.stop()
            await higithub.stop()
            await slow.stop()
            await exporter.stop()
            await transcriber.stop()
            await localQueue.stop()
            await semanticWorker.stop()
            await knowledgeFinder.stop()
            await filer.stop()
            await photoFiler.stop()
            await extractor.stop()
            await settler.stop()
            await introWriter.stop()
            await promptGatherer.stop()
            await promptMatcher.stop()
            await autoTranslator.stop()
            await assistant.stop()
            await reworker.stop()
            await coverPainter.stop()
            await shotFinder.stop()
            await categoryFinder.stop()
            await semantic.stop()
            await speech.stop()
        }
    }
}
