import Foundation

// 插件从网页上带来的播放地址（哔哩哔哩这条线第 06 张）：登录着的直接就有 1080P，不用装下载工具。
// 地址大约两小时失效，里面带着看的人的账号编号和网络地址：只留在内存里，失效了、后台关了就没有了，不写进资料库、备份、日志。
// 插件给的是 { page, cid, accept: [清晰度编号], video: [{ id, codecs, urls }], audio: [{ id, codecs, urls }] }，id 是哔哩哔哩的清晰度编号，越大越清楚。
// 是不是这一集照 cid 认：和这条视频里那一集的对得上，每个地址的文件名也要以它开头（网页没刷新就换了一条时，页面上那份可能还是上一条的）。
// 挑最清楚的一档，同样清楚先 H.264 再 HEVC；AV1 和 HDR 不要（老一点的 Mac 放不了、转成普通画面颜色不对）。
actor BiliPlays {
    struct Play: Sendable, Equatable {
        /// 同一份画面、同一份声音在几台服务器上的地址，前面的先用；没有声音的视频 sound 是空的
        let picture: [URL]
        let sound: [URL]
        /// 网页没登录时只给低一档的，下载工具能拿到更清楚的
        let limited: Bool
        let until: Date
    }

    /// 不登录、不是大会员也能看的最清楚一档（1080P）的编号
    static let open = 80
    /// HDR、杜比视界的编号
    private static let brighter: Set<Int64> = [125, 126, 129]
    /// 快到点的不用了：下到一半失效要从头来
    static let margin: TimeInterval = 5 * 60
    /// 地址里没写什么时候失效的，照这么久算
    private static let usual: TimeInterval = 100 * 60

    private let trusted: @Sendable (URL) -> Bool
    private let now: @Sendable () -> Date
    private var plays: [BiliPart: Play] = [:]

    /// trusted 给检查换成也认本机的假服务器
    init(trusted: @escaping @Sendable (URL) -> Bool = BiliPlays.isOpen, now: @escaping @Sendable () -> Date = { Date() }) {
        self.trusted = trusted
        self.now = now
    }

    /// 去要的地址：公开的 https，不能指到本机、局域网。不照服务器的名单认：哔哩哔哩放视频的地方多、常换名字
    /// （2026-12-24 同一条视频问三回，就有 bilivideo.com、mcdn.bilivideo.cn:8082、edge.mountaintoys.cn:4483 几种），漏一个就悄悄当成没给
    static func isOpen(_ url: URL) -> Bool {
        guard url.scheme == "https", url.user == nil, url.password == nil, let host = url.host() else { return false }
        return !PageButton.isLocal(host)
    }

    /// 哔哩哔哩自己的机房：同一份文件好几处都有时先向它要，别处的排后面
    private static func isHome(_ url: URL) -> Bool {
        [".bilivideo.com", ".akamaized.net"].contains { url.host()?.lowercased().hasSuffix($0) == true }
    }

    /// 收件时交来的；对不上、没有能用的就当没给
    func keep(_ given: JSONValue, for video: BiliVideo) {
        plays = plays.filter { $0.value.until > now() }
        guard let page = given["page"].int.map(Int.init), let part = video.parts.first(where: { $0.page == page }),
              let cid = part.cid, given["cid"].int == cid, let play = choose(given, cid: cid) else {
            return AgentLog.write("\(video.id) 网页给的播放地址没有能用的，改用下载工具")
        }
        plays[BiliPart(id: video.id, page: page)] = play
    }

    func play(for part: BiliPart) -> Play? {
        plays[part].flatMap { $0.until > now() ? $0 : nil }
    }

    /// 用过、不灵了
    func drop(_ part: BiliPart) { plays[part] = nil }

    private struct Stream {
        let id: Int64
        let codecs: String
        let urls: [URL]
    }

    private func choose(_ given: JSONValue, cid: Int64) -> Play? {
        let pictures = streams(given["video"], cid: cid).filter { one in
            !Self.brighter.contains(one.id) && ["avc", "hvc", "hev"].contains(where: one.codecs.hasPrefix)
        }
        guard let picture = pictures.max(by: { ($0.id, $0.codecs.hasPrefix("avc") ? 1 : 0) < ($1.id, $1.codecs.hasPrefix("avc") ? 1 : 0) }) else { return nil }
        let sound = streams(given["audio"], cid: cid).filter { $0.codecs.hasPrefix("mp4a") }.max { $0.id < $1.id }
        // 有声音、没有一档能用：不拿没声音的凑数
        if sound == nil, given["audio"].array?.isEmpty == false { return nil }
        let best = (given["accept"].array ?? []).compactMap(\.int).filter { $0 <= Self.open }.max() ?? 0
        let ends = (picture.urls + (sound?.urls ?? [])).map { Self.deadline($0) ?? now().addingTimeInterval(Self.usual) }
        return Play(picture: picture.urls, sound: sound?.urls ?? [], limited: best > picture.id,
                    until: (ends.min() ?? now()).addingTimeInterval(-Self.margin))
    }

    private func streams(_ value: JSONValue, cid: Int64) -> [Stream] {
        (value.array ?? []).compactMap { one in
            guard let id = one["id"].int, let codecs = one["codecs"].string else { return nil }
            let urls = (one["urls"].array ?? []).compactMap(\.string).compactMap(URL.init(string:)).filter { trusted($0) && Self.cid(of: $0) == cid }
            guard !urls.isEmpty else { return nil }
            return Stream(id: id, codecs: codecs.lowercased(), urls: urls.filter(Self.isHome) + urls.filter { !Self.isHome($0) })
        }
    }

    /// 文件名开头是哪一集的编号：191557669_nb2-1-30064.m4s、191557669-1-30066.m4s（2026-12-24 在真页面上核对过）
    static func cid(of url: URL) -> Int64? {
        url.lastPathComponent.prefixMatch(of: /([0-9]+)(?:_[A-Za-z0-9]+)?-/).flatMap { Int64($0.1) }
    }

    private static func deadline(_ url: URL) -> Date? {
        URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems?.first { $0.name == "deadline" }?.value
            .flatMap(TimeInterval.init).map(Date.init(timeIntervalSince1970:))
    }
}
