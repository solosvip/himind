import Foundation
@testable import Agent

// 本机的假哔哩哔哩视频服务器和接口（哔哩哔哩这条线第 06 张），绝不连真的哔哩哔哩。规矩照 2026-12-24 在真服务器上试到的：
//   /v/<cid>_nb2-1-<30000 以上>.m4s   画面（FakeImageServer 那段 6 秒的），清晰度编号 302xx 的是声音（FakeTalk 那段 3 秒的）
//                                     画面里 30120 那档是 HEVC，文件头里写着 hev1
//   没带来路 https://www.bilibili.com/ 的一律 403；要写明从哪到哪（Range），回 206 和 Content-Range
//   /x/view?bvid=…                     视频还在不在：{ "code": code 里写的，没写是 0 }
// 播放地址里带着编的账号编号（secret）：下完以后资料库里哪都不该找得到它。
// refuse 里的文件名一律 403（地址失效了）；hold 的先不给，release 再给。
final class FakeBiliServer: @unchecked Sendable {
    /// 编的账号编号，写在每个播放地址里
    static let secret = "mid=7788990011"

    private let lock = NSLock()
    private var server: HTTPServer?
    private var counts: [String: Int] = [:]
    private var refused: Set<String> = []
    private var held: Set<String> = []
    private var codes: [String: Int64] = [:]
    private var ranges: [String] = []

    static func start() throws -> FakeBiliServer {
        let fake = FakeBiliServer()
        let server = try HTTPServer(port: 0, maxBodyBytes: 1024) { [fake] request in await fake.answer(request) }
        server.start()
        fake.server = server
        return fake
    }

    func stop() {
        lock.withLock { held = [] }
        server?.stop()
    }

    private var base: String { "http://127.0.0.1:\(server?.port ?? 0)" }
    var api: URL { URL(string: base + "/x/view")! }

    /// 记播放地址的：除了公开的地址，也认本机这一台
    func plays(now: @escaping @Sendable () -> Date = { TestAgent.now }) -> BiliPlays {
        BiliPlays(trusted: { $0.host() == "127.0.0.1" || BiliPlays.isOpen($0) }, now: now)
    }

    static func file(_ cid: Int, _ quality: Int) -> String { "\(cid)_nb2-1-\(quality).m4s" }

    /// 插件交来的 play：正在看第几集、那一集的编号，画面、声音各一档；没有声音的 sound 写 false
    func play(page: Int, cid: Int, quality: Int = 80, codecs: String = "avc1.640032", accept: [Int] = [80, 64], hours: Double = 2, sound: Bool = true)
        -> JSONValue {
        let ends = Int(TestAgent.now.addingTimeInterval(hours * 3600).timeIntervalSince1970)
        func stream(_ id: Int, _ file: Int, _ codecs: String) -> JSONValue {
            let url = "\(base)/v/\(Self.file(cid, file))?deadline=\(ends)&\(Self.secret)"
            return .object(["id": .int(Int64(id)), "codecs": .string(codecs), "urls": .array([.string(url)])])
        }
        return .object(["page": .int(Int64(page)), "cid": .int(Int64(cid)), "accept": .array(accept.map { .int(Int64($0)) }),
                        "video": .array([stream(quality, 30_000 + quality, codecs)]),
                        "audio": .array(sound ? [stream(30_280, 30_280, "mp4a.40.2")] : [])])
    }

    func refuse(_ files: String...) { lock.withLock { refused.formUnion(files) } }
    func hold(_ file: String) { lock.withLock { _ = held.insert(file) } }
    func release(_ file: String) { lock.withLock { _ = held.remove(file) } }
    /// 问这条视频时回什么（-404、62002……）
    func say(_ code: Int64, about id: String) { lock.withLock { codes[id] = code } }
    /// 这个文件被要过几回
    func requests(_ file: String) -> Int { lock.withLock { counts[file] ?? 0 } }
    /// 每回要的是哪一段
    func asked() -> [String] { lock.withLock { ranges } }

    private func answer(_ request: Request) async -> Response {
        if request.path == "/x/view" {
            let code = lock.withLock { codes[request.query["bvid"] ?? ""] ?? 0 }
            return .json(.object(["code": .int(code)]))
        }
        let file = request.path.split(separator: "/").last.map(String.init) ?? ""
        let (bad, range) = lock.withLock { () -> (Bool, String) in
            counts[file, default: 0] += 1
            let range = request.head.headers["range"] ?? ""
            ranges.append(range)
            return (refused.contains(file), range)
        }
        guard !bad, request.head.headers["referer"] == "https://www.bilibili.com/" else { return Response(status: 403) }
        while lock.withLock({ held.contains(file) }) { try? await Task.sleep(for: .milliseconds(5)) }
        let sound = file.contains("-302")
        guard var data = sound ? try? await FakeTalk.clip.value : try? await FakeImageServer.scene.value else { return Response(status: 500) }
        if file.contains("-30120."), let marked = try? HEVCTagTests.marked(data, "hev1") { data = marked }
        return Self.part(of: data, range)
    }

    /// 照「bytes=从-到」切一段；没写的不给
    static func part(of data: Data, _ range: String) -> Response {
        guard let found = range.wholeMatch(of: /bytes=([0-9]+)-([0-9]+)/), let from = Int(found.1), let to = Int(found.2) else { return Response(status: 403) }
        guard from < data.count else { return Response(status: 416) }
        let end = min(to, data.count - 1)
        return Response(status: 206, headers: [("Content-Type", "application/octet-stream"), ("Content-Range", "bytes \(from)-\(end)/\(data.count)")],
                        body: Data(data[(data.startIndex + from)...(data.startIndex + end)]))
    }
}
