import Foundation

// 下一件、转好、交给资料库写：马上下的队伍（Downloads）和慢慢下的队伍（SlowDownloads，媒体下载第 02 张）共用一个。
// 转 WebP、做缩略图排成一个一个来（一张大图读成像素就要几十 MB，两条队伍、几件一起转内存涨得太多）；会动的一张可能要转一分钟，另排一队，不挡着别的。
// 下载失败抛 Failure，分三种（Failure.Kind）：原网站说没有了（不再试）、过一会儿可能就好的（马上下的记成没下成，慢慢下的歇一会儿再试）、
// 别的（记成没下成；回成功但给的是占位图的也算，Placeholders）。出了错怎么记在 record 里，两条队伍共用。
// 公众号的视频（公众号这条线第 23 张）记的不是能直接要的地址（WechatVideoFile）：下的时候先叫 wechat 现取文章页拿新地址和要带的来路，再照常下。
// Reddit 的视频（Reddit这条线第 04 张）记的是 DASH 清单：先要清单，挑一档画面、一档声音各下一份，再原样合成一个 mp4（DashVideo）。
// 哔哩哔哩的视频（哔哩哔哩这条线第 06 张）记的是这一集的网页地址（BiliPart）：交给 BiliVideoFile 下。
// Instagram 的图和视频（Instagram这条线第 02 张）记的是帖子的网址加这一张的编号（InsMedia）：照存着的原始数据换成带签名的地址再要。
// 网页列表那一张是原版截图的（CoverShot，网页这条线第 10 张）：不上网，照存好的原版拍（CoverShots）；网页自己给的封面取不到的，记一笔换成它。
// GitHub 项目另外换上的封面（ProjectCover，GitHub这条线第 06 张）：也不上网，图在收藏文件夹里。
struct MediaFetcher: Sendable {
    /// 公众号的一段视频现在去哪要：回带好来路的请求（WechatVideos.request）；取不到抛 Rejection
    typealias WechatVideo = @Sendable (_ item: Int64, _ video: String) async throws -> URLRequest

    let library: Library
    private let session: URLSession
    private let videos: URLSession
    private let wechat: WechatVideo?
    let bili: BiliVideoFile?
    let covers: CoverShots
    private let converting = OneAtATime()
    private let animating = OneAtATime()

    init(library: Library, network: URLSessionConfiguration, wechat: WechatVideo? = nil, bili: BiliVideoFile? = nil, covers: CoverShots) {
        self.library = library
        self.covers = covers
        session = URLSession(configuration: network)
        videos = URLSession(configuration: Self.videoNetwork(network))
        self.wechat = wechat
        self.bili = bili
    }

    /// 下视频用的：一个文件从开始到下完最多一小时（图片那条只给 2 分钟，几百 MB 的视频一般的网速下不完，次次记成「下载超时」）；
    /// 隔多久没收到数据算超时、检查里不出门，都照 network
    static func videoNetwork(_ network: URLSessionConfiguration) -> URLSessionConfiguration {
        // URLSessionConfiguration 拷出来一定还是它
        let configuration = network.copy() as! URLSessionConfiguration
        configuration.timeoutIntervalForResource = 60 * 60
        return configuration
    }

    /// 下好、转好、存好（资料库按还等着的名字写，下载途中被重新抓取去掉了的不写）
    func fetchAndStore(_ job: DownloadRecords.Job, quality: Int) async throws {
        switch job.kind {
        case .image where CoverShot.isShot(job.url):
            try await takeCover(job, quality: quality)
        case .image where ProjectCover.isOwn(job.url):
            guard case .file(let item, _) = job.target, let picture = try await library.projectCover(item: item, address: job.url) else {
                throw Failure(description: "封面图片不在收藏文件夹中")
            }
            try await storeImage(picture, job, quality: quality)
        case .image:
            try await storeImage(try await fetch(job), job, quality: quality)
        case .clip:
            let written = try await library.store(job, file: try await fetch(job), thumbnail: nil, quality: nil)
            if job.listed, case .file(let item, let url) = job.target, let file = written.first {
                _ = await makeThumbnail(DownloadRecords.StoredFile(item: item, name: file.lastPathComponent, url: url, kind: .clip), from: file)
            }
        case .video:
            try await fetchVideo(job)
        }
    }

    private func storeImage(_ data: Data, _ job: DownloadRecords.Job, quality: Int) async throws {
        if try await library.waitsForVector(job) {
            guard VectorPicture.isOne(data) else { throw Failure(description: "下载的内容不是图片") }
            try await library.store(job, file: data, thumbnail: nil, quality: nil)
            return
        }
        let isAvatar = if case .avatar = job.target { true } else { false }
        let encoded = try await convert(data, quality: quality, thumbnail: job.listed, moves: !isAvatar)
        try await library.store(job, file: encoded.file, thumbnail: encoded.thumbnail, quality: quality)
    }

    /// 转成 WebP，会动的还会动；头像不动
    private func convert(_ data: Data, quality: Int, thumbnail: Bool, moves: Bool = true) async throws -> ImageCoder.Encoded {
        let queue = moves && ImageCoder.isMoving(data) ? animating : converting
        return try await queue.run { try ImageCoder.webp(data, quality: quality, thumbnail: thumbnail, moves: moves) }
    }

    /// 照原版拍；没有原版、拍不成的退回正文第一张图，那张也没有就记成拿不到（列表照没图的排，不算没下成）
    private func takeCover(_ job: DownloadRecords.Job, quality: Int) async throws {
        guard case .file(let item, _) = job.target else { throw Failure(description: "地址无效：\(job.url)") }
        let shot = try await covers.shoot(item)
        if case .picture(let data) = shot { return try await storeImage(data, job, quality: quality) }
        if let fallback = CoverShot.fallback(in: job.url) {
            do {
                try await storeImage(try await firstImage(fallback, item: item), job, quality: quality)
                if let shot { try await library.noteCover(item: item, shot) }
                return
            } catch where error is ImageCoder.Failure || (error as? Failure).map({ $0.kind != .retryLater }) == true {
                AgentLog.write("第 \(item) 条网页的封面没拍成，正文第一张图也用不了：\(error)")
            }
        }
        if case .missed = shot { throw Failure(description: DownloadRecords.coverMissed, kind: .gone) }
        throw Failure(description: "原版拍不出封面", kind: .gone)
    }

    /// 正文第一张图：本机存着就用存着的，原网站可能早就没了
    private func firstImage(_ url: String, item: Int64) async throws -> Data {
        if let stored = try await library.storedImage(item: item, url: url), let data = try? Data(contentsOf: stored) { return data }
        let referer = await library.referer(of: .file(item: item, url: url))
        return try await Self.get(url, kind: .image, { try await session.data(for: Self.request($0, referer: referer)) }, discard: { _ in })
    }

    /// 缩略图做不出来只记日志：丢了能重建，不算这件下载失败
    func makeThumbnail(_ file: DownloadRecords.StoredFile, from source: URL) async -> Bool {
        do {
            let thumbnail: Data
            switch file.kind {
            case .image:
                let data = try Data(contentsOf: source)
                thumbnail = try await converting.run { try ImageCoder.thumbnail(ofImage: data) }
            case .clip:
                thumbnail = try await ImageCoder.thumbnail(ofClip: source)
            case .video:
                return false  // 视频不进列表、不做缩略图（列表画它的封面）
            }
            try await library.storeThumbnail(thumbnail, for: file)
            return true
        } catch {
            AgentLog.write("\(source.path) 的缩略图没做成：\(error)")
            return false
        }
    }

    /// 下载失败的原因，写给人看
    struct Failure: Error, CustomStringConvertible {
        enum Kind: Sendable {
            /// 原网站说没有了（404、410）：不再试
            case gone
            /// 网连不上、超时、那边忙（429、5xx）：过一会儿可能就好，隔一会儿自己再下（Downloads、SlowDownloads）
            case retryLater
            /// 别的（不让拿、地址不对、拿到的不是视频）：记成没下成，重开后台、点「重试」时再试
            case failed
        }

        let description: String
        var kind: Kind = .failed
    }

    /// 下、转、存出了错：原网站说没有了的记成拿不到，别的记成没下成（原因写给人看，磁盘、数据库这类的原话进后台日志）。
    /// 记不上（这件还在排队）返回 false
    func record(_ job: DownloadRecords.Job, _ error: Error) async -> Bool {
        do {
            switch error {
            case let failure as Failure where failure.kind == .gone: try await library.gone(job, reason: failure.description)
            case let failure as Failure: try await library.failed(job, reason: failure.description)
            case let failure as ImageCoder.Failure: try await library.failed(job, reason: failure.description)
            default:
                AgentLog.write("存 \(job.url) 时出错：\(error)")
                try await library.failed(job, reason: "保存时出错，详细信息已记录在后台日志中")
            }
            // 网页自己给的封面取不到（不是过一会儿就好的那种）：列表那一张换成原版的截图
            if (error as? Failure)?.kind != .retryLater { await library.standInForCover(job) }
            return true
        } catch {
            AgentLog.write("\(job.url) 的下载结果没记上：\(error)")
            return false
        }
    }

    /// 视频（媒体下载第 03 张）：几十上百 MB，直接下到临时文件夹里的文件、原样挪进 视频/（换掉原来那份），不读进内存、不做缩略图
    private func fetchVideo(_ job: DownloadRecords.Job) async throws {
        guard case .file(let item, _) = job.target else { throw Failure(description: "地址无效：\(job.url)") }
        defer { if let part = BiliPart(job.url) { library.biliProgress.finish(part) } }
        let file = try await downloadVideo(job.url, item: item)
        defer { try? FileManager.default.removeItem(at: file) }
        try await library.store(job, payload: .file(file), thumbnail: nil, quality: nil)
    }

    /// 只要、不存（导出整条收藏用，媒体下载第 04 张）：按地址把一个文件下到 target——图片照 quality 转成 WebP（和存进资料库的排同一个队转），
    /// 动图原样，视频下到临时文件再挪过去。资料库里什么都不记。公众号的视频要说是哪一条收藏的（item），去它的文章页现取
    func fetch(_ address: String, kind: Contents.File.Kind, quality: Int, to target: URL, item: Int64? = nil) async throws {
        switch kind {
        case .image:
            let data = try await picture(address, item: item)
            if target.lastPathComponent.hasSuffix(VectorPicture.ending) {
                guard VectorPicture.isOne(data) else { throw Failure(description: "下载的内容不是图片") }
                return try data.write(to: target)
            }
            try await convert(data, quality: quality, thumbnail: false).file.write(to: target)
        case .clip:
            try await Self.get(address, kind: .clip, { try await session.data(from: $0) }, discard: { _ in }).write(to: target)
        case .video:
            let file = try await downloadVideo(address, item: item)
            do {
                try FileManager.default.moveItem(at: file, to: target)
            } catch {
                try? FileManager.default.removeItem(at: file)
                throw error
            }
        }
    }

    /// 一张图的原样；下不成抛 Failure
    func picture(_ address: String, item: Int64?) async throws -> Data {
        let address = try await signed(address, item: item)
        let referer = if let item { await library.referer(of: .file(item: item, url: address)) } else { String?.none }
        return try await Self.get(address, kind: .image, { try await session.data(for: Self.request($0, referer: referer)) }, discard: { _ in })
    }

    /// 已经在手里的一张图，连缩略图一起转好（给项目换封面，CoverDesk）；和下载的排同一个队转
    func encoded(_ data: Data, quality: Int) async throws -> ImageCoder.Encoded {
        try await convert(data, quality: quality, thumbnail: true)
    }

    /// 用户自己选的一张图，缩到最多这么宽
    func fitted(_ data: Data, width: Int) async throws -> Data { try await converting.run { try ImageCoder.fitted(data, width: width) } }

    /// 视频下到临时文件夹里自己名字的文件（系统给的临时文件随时可能被清掉，先挪到自己的名字下），用完由叫的地方删
    private func downloadVideo(_ address: String, item: Int64?) async throws -> URL {
        if let manifest = DashVideo.Manifest(address) { return try await downloadDash(manifest) }
        if let part = BiliPart(address) {
            guard let bili else { throw Failure(description: "地址无效：\(address)") }
            let seconds = if let item { await library.biliSeconds(item: item, part: part) } else { Int?.none }
            return try await bili.fetch(part, seconds: seconds) { library.heardBili($0, part: part, item: item) }
        }
        let request = try await wechatRequest(address, item: item)
        let address = try await signed(address, item: item)
        return try await Self.get(request?.url?.absoluteString ?? address, kind: .video) { url in
            let (downloaded, response) = try await videos.download(for: request ?? URLRequest(url: url))
            let mine = Scratch.path("视频", ending: ".mp4")
            try FileManager.default.moveItem(at: downloaded, to: mine)
            return (mine, response)
        } discard: { try? FileManager.default.removeItem(at: $0) }
    }

    /// DASH 清单的视频（Reddit）：清单、画面、声音各要一回（三样都照下载的规矩分错），画面和声音合成一个 mp4；没有声音的只要画面。
    /// 合成不了（画面是 Mac 放不了的编码这类）记成没下成
    private func downloadDash(_ manifest: DashVideo.Manifest) async throws -> URL {
        let listing = try await Self.get(manifest.url.absoluteString, kind: .video, accepting: "application/dash+xml") { url in
            try await session.data(from: url)
        } discard: { _ in }
        guard let pick = DashVideo.pick(listing, base: manifest.url, smallest: manifest.smallest) else {
            throw Failure(description: "视频清单里没有能下的画面")
        }
        let video = try await downloadPart(pick.video, accepting: "video/")
        guard let audio = pick.audio else { return video }
        defer { try? FileManager.default.removeItem(at: video) }
        let sound = try await downloadPart(audio, accepting: "audio/")
        defer { try? FileManager.default.removeItem(at: sound) }
        let joined = Scratch.path("视频", ending: ".mp4")
        do { try await DashVideo.mux(video: video, audio: sound, to: joined) } catch {
            try? FileManager.default.removeItem(at: joined)
            throw Failure(description: "画面和声音没合成：\(error)")
        }
        return joined
    }

    /// 画面、声音那一份下到临时文件夹里自己名字的文件
    private func downloadPart(_ url: URL, accepting: String) async throws -> URL {
        try await Self.get(url.absoluteString, kind: .video, accepting: accepting) { url in
            let (downloaded, response) = try await videos.download(for: URLRequest(url: url))
            let mine = Scratch.path("视频", ending: ".mp4")
            try FileManager.default.moveItem(at: downloaded, to: mine)
            return (mine, response)
        } discard: { try? FileManager.default.removeItem(at: $0) }
    }

    /// 公众号的视频：现取文章页拿新地址；不是公众号视频回 nil（照地址直接要）。文章、视频被删了、微信不许放（410）算原网站没有了，不再试；
    /// 连不上、要验证、没回应（502）过一会儿可能就好；别的（文章改过、找不到这段）记成没下成
    private func wechatRequest(_ address: String, item: Int64?) async throws -> URLRequest? {
        guard let video = WechatVideoFile.video(in: address) else { return nil }
        guard let wechat, let item else { throw Failure(description: "地址无效：\(address)") }
        do { return try await wechat(item, video) } catch let rejection as Rejection {
            let kind: Failure.Kind = switch rejection.status {
            case 410: .gone
            case 502: .retryLater
            default: .failed
            }
            throw Failure(description: rejection.message, kind: kind)
        }
    }

    private func fetch(_ job: DownloadRecords.Job) async throws -> Data {
        let referer = await library.referer(of: job.target)
        let item: Int64? = if case .file(let item, _) = job.target { item } else { nil }
        let address = try await signed(job.url, item: item)
        return try await Self.get(address, kind: job.kind, { try await session.data(for: Self.request($0, referer: referer)) }, discard: { _ in })
    }

    /// Instagram 的换成现在带签名的地址；别的来源照原样
    private func signed(_ address: String, item: Int64?) async throws -> String {
        guard let media = InsMedia(address) else { return address }
        guard let item else { throw Failure(description: "地址无效：\(address)") }
        return try await library.insAddress(media, item: item)
    }

    /// 带上来路的请求（Source.sendsReferer）；不用带的照常要
    private static func request(_ url: URL, referer: String?) -> URLRequest {
        var request = URLRequest(url: url)
        if let referer { request.setValue(referer, forHTTPHeaderField: "Referer") }
        return request
    }

    /// 要一个文件，照回的状态码分三种错（Failure.Kind）。discard：没要成时扔掉已经拿到的（下到文件里的那份）。按地址和种类要：动图、视频要真是视频（accepting 换成别的：DASH 的清单、声音那份）
    private static func get<T: Sendable>(_ address: String, kind: Contents.File.Kind, accepting: String = "video/",
                                         _ load: @Sendable (URL) async throws -> (T, URLResponse), discard: (T) -> Void) async throws -> T {
        guard let url = URL(string: address), ["http", "https"].contains(url.scheme) else { throw Failure(description: "地址无效：\(address)") }
        let data: T
        let response: URLResponse
        do {
            (data, response) = try await load(url)
        } catch let error as URLError {
            switch error.code {
            case .timedOut: throw Failure(description: "下载超时", kind: .retryLater)
            case .notConnectedToInternet, .cannotConnectToHost, .cannotFindHost, .networkConnectionLost, .dnsLookupFailed:
                throw Failure(description: "无法连接网络", kind: .retryLater)  // 设置的资料库页写着联网后点「重试」；重开后台也会再试
            default: throw Failure(description: error.localizedDescription)  // 网页在前面加「下载失败：」
            }
        }
        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
        do {
            switch status {
            case 200: break
            case 404, 410: throw Failure(description: "原网站上已没有此文件（\(status)），原内容可能已被删除", kind: .gone)
            case 429, 500...599: throw Failure(description: "下载时原网站出错（\(status)）", kind: .retryLater)
            default: throw Failure(description: "下载时原网站出错（\(status)）")
            }
            // 动图、视频要真是视频：被拦下时有的网站回一张网页，原样存成 .mp4 就打不开了（图片由转 WebP 那步把关）
            if kind != .image, response.mimeType?.hasPrefix(accepting) != true {
                throw Failure(description: "下载的内容不是视频（\(response.mimeType ?? "未知类型")）")
            }
            // 图被拦下时有的网站照样回成功、给一张占位图（微信）：存下来、导出去都会以为拿到了原图。收藏里的图、头像、导出、看大图都走这里
            if kind == .image, let bytes = data as? Data, Placeholders.isPlaceholder(bytes, response) {
                throw Failure(description: Placeholders.reason)
            }
        } catch {
            discard(data)
            throw error
        }
        return data
    }
}

/// 交给它的活一件做完才做下一件
private actor OneAtATime {
    func run<T: Sendable>(_ work: @Sendable () throws -> T) throws -> T { try work() }
}
