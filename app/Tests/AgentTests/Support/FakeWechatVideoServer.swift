import Foundation
import Shared
@testable import Agent

// 本机的假微信（公众号这条线第 20 张的检查）：一篇文章页和它里面视频的服务器，学真微信 2026-12-16 实验里查清的规矩：
//   /s/article          文章页：video_page_infos 里两段视频，wxv_1001 有三档（10002 超清、10004 流畅、10102 另一种编码），wxv_1002 发布者删了；
//                       后面 picture_page_info_list 里也有一个 format_id（真页面里那儿也有这些字），档次最高：算进了最后一段视频就挑了它、取不到
//   /v/<名字>.mp4?…    视频：地址里的 dis_k 是现在这一版才给（expire 以后旧的回 403）；要带公众号文章的来路、像浏览器、写了别跳转，不然 403；
//                       按 Range 回那一段（206）；后台一次要一块，检查里一块 1000 字节（5000 字节的假视频分成 5 块，第 24 张）
// 编的数据，不是谁的文章。借后台自己的本地服务器来听（只认本机）。
final class FakeWechatVideoServer: @unchecked Sendable {
    static let video = Data((0..<5000).map { UInt8($0 % 251) })

    private let lock = NSLock()
    private var server: HTTPServer?
    private var key = 1
    private var pages = 0
    private var asked: [(referer: String?, agent: String?, query: [String: String], range: String?)] = []
    var pageMissing = false
    private var oddPages: [String] = []
    /// 视频回什么：默认是一串假字节；转文字的检查换成会说话的那段（FakeTalk，视频转文字第 07 张）
    private var clip = FakeWechatVideoServer.video

    /// 微信那几种不是文章的页（只留认得出的那一句）
    static let verifyPage = "<html><body><p>当前环境异常，完成验证后即可继续访问。</p></body></html>"
    static let deletedPage = "<html><body><p>该内容已被发布者删除</p></body></html>"
    static let otherPage = "<html><body><p>别的</p></body></html>"

    static func start() throws -> FakeWechatVideoServer {
        let fake = FakeWechatVideoServer()
        let server = try HTTPServer(port: 0, maxBodyBytes: 1024) { [fake] request in fake.answer(request) }
        server.start()
        fake.server = server
        return fake
    }

    func url(_ path: String) -> String { "http://127.0.0.1:\(server?.port ?? 0)\(path)" }
    func stop() { server?.stop() }

    /// 文章页都去这里取；一块 1000 字节
    var endpoints: WechatVideos.Endpoints { endpoints(keeping: 32) }

    /// 最多记几块换一个数（查只留最近几块）
    func endpoints(keeping kept: Int) -> WechatVideos.Endpoints {
        let page = URL(string: url("/s/article"))!
        return WechatVideos.Endpoints(block: 1000, kept: kept) { _ in page }
    }

    /// 地址过期：之前给的都不认了
    func expire() { lock.withLock { key += 1 } }
    var pageCount: Int { lock.withLock { pages } }
    var videoRequests: [(referer: String?, agent: String?, query: [String: String], range: String?)] { lock.withLock { asked } }
    func setPageMissing(_ missing: Bool) { lock.withLock { pageMissing = missing } }
    func serve(video: Data) { lock.withLock { clip = video } }
    /// 接下来几回文章页先给这几页（不是文章的），给完才给正常的
    func servePagesFirst(_ odd: [String]) { lock.withLock { oddPages = odd } }

    private func answer(_ request: Request) -> Response {
        if request.path == "/s/article" {
            let (missing, key, odd) = lock.withLock { () -> (Bool, Int, String?) in
                pages += 1
                return (pageMissing, self.key, oddPages.isEmpty ? nil : oddPages.removeFirst())
            }
            if missing { return Response(status: 500) }
            return Response(status: 200, headers: [("Content-Type", "text/html; charset=utf-8")], body: Data((odd ?? page(key: key)).utf8))
        }
        guard request.path.hasPrefix("/v/") else { return Response(status: 404) }
        let headers = request.head.headers
        let (current, video) = lock.withLock { () -> (Int, Data) in
            asked.append((headers["referer"], headers["user-agent"], request.query, headers["range"]))
            return (key, clip)
        }
        guard request.query["dis_k"] == "k\(current)", request.query["support_redirect"] == "0",
              headers["referer"]?.hasPrefix("https://mp.weixin.qq.com/") == true, headers["user-agent"]?.contains("Safari") == true else {
            return Response(status: 403)
        }
        let total = video.count
        guard let range = headers["range"], case .part(let start, let end) = ByteRangeHeader.answer(range, total: total) else {
            return Response(status: 200, headers: [("Content-Type", "video/mp4")], body: video)
        }
        return Response(status: 206, headers: [("Content-Type", "video/mp4"), ("Content-Range", "bytes \(start)-\(end)/\(total)")],
                        body: video.subdata(in: start..<(end + 1)))
    }

    private func page(key: Int) -> String {
        func variant(_ format: Int, _ width: Int, _ height: Int, _ level: Int, _ wording: String) -> String {
            """
                {
                format_id: '\(format)' * 1,
                width: '\(width)' * 1,
                height: '\(height)' * 1,
                duration: '120' * 1,
                filesize: '\(Self.video.count)',
                url: '\(url("/v/wxv_1001.f\(format).mp4"))?dis_k=k\(key)\\x26amp;dis_t=1797400000\\x26amp;auth_info=ab+c/d=',
                video_quality_level: '\(level)' * 1,
                video_quality_wording: '\(wording)',
                },
            """
        }
        return """
            <html><body><script>
            var cgiData = {
              video_page_info: {
                mp_video_trans_info: [
                ],
              },
              video_page_infos: [
                {
                video_id: 'wxv_1001',
                is_mp_video_delete: '0' * 1,
                is_mp_video_forbid: '0' * 1,
                mp_video_trans_info: [
            \(variant(10004, 854, 480, 1, "流畅"))
            \(variant(10102, 1920, 1080, 4, "超清"))
            \(variant(10002, 1280, 720, 3, "超清"))
                ],
                },
                {
                video_id: 'wxv_1002',
                is_mp_video_delete: '1' * 1,
                mp_video_trans_info: [
                ],
                },
              ],
              picture_page_info_list: [
                { format_id: '10001' * 1, width: '1' * 1, height: '1' * 1, video_quality_level: '9' * 1, url: 'http://127.0.0.1:9/x.mp4' },
              ],
            };
            </script></body></html>
            """
    }
}
