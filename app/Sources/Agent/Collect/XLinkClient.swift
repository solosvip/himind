import Foundation

// 只管从免费接口（FxTwitter）拿数据。入口地址可替换，检查用本地 HTTPServer；network 沿用后台的离线约束。
// 拿到的是整串加第一页评论，和在 Chrome 里打开、不往下滚就点保存一样多；拿不到就是拿不全（公众号这条线第 17 张）：
// 以前退到嵌入接口拿单条存成半截，现在不存，进收件箱等在 Chrome 里打开（XLinkCollector）。
struct XLinkClient: Sendable {
    struct Failure: LocalizedError {
        let message: String
        var errorDescription: String? { message }
    }

    struct Endpoints: Sendable {
        var fx: URL

        static let live = Endpoints(fx: URL(string: "https://api.fxtwitter.com")!)
    }

    private let session: URLSession
    private let endpoints: Endpoints

    init(network: URLSessionConfiguration, endpoints: Endpoints) {
        session = URLSession(configuration: network)
        self.endpoints = endpoints
    }

    func capture(_ link: XLink) async -> Result<Capture, Failure> {
        do { return .success(try await fx(link)) } catch { return .failure(Failure(message: "FxTwitter：\(error.localizedDescription)")) }
    }

    /// 这一条自己和它这一串，不要评论：只为拿到里头的视频在哪（XVideoFiller）
    func tweet(_ id: String) async throws -> [JSONValue] {
        let response = try await json(endpoints.fx.appending(path: "2/conversation/\(id)"))
        guard response["code"].int == 200 else { throw Failure(message: "接口未返回推文") }
        return ((response["thread"].array ?? []) + [response["status"]]).compactMap(XRemoteTweet.fx)
    }

    private func fx(_ link: XLink) async throws -> Capture {
        let response = try await json(endpoints.fx.appending(path: "2/conversation/\(link.id)"))
        guard response["code"].int == 200 else { throw Failure(message: "接口未返回推文") }
        let thread = (response["thread"].array ?? []).compactMap(XRemoteTweet.fx)
        var tweets = thread + Self.tweets(response)
        guard tweets.contains(where: { $0["rest_id"].string == link.id }),
              let root = thread.first?["rest_id"].string ?? tweets.first?["rest_id"].string else { throw Failure(message: "返回的内容中没有这条推文") }
        // 评论只拿前 3 页（约 100 条）；后面某页失败，前面拿到的整串和评论照样留下。
        var cursor = response["cursor"]["bottom"].string
        var used: Set<String> = []
        var errors: [JSONValue] = []
        for _ in 1..<3 {
            guard let next = cursor, !next.isEmpty, used.insert(next).inserted else { break }
            var url = URLComponents(url: endpoints.fx.appending(path: "2/conversation/\(link.id)"), resolvingAgainstBaseURL: false)!
            url.queryItems = [URLQueryItem(name: "cursor", value: next)]
            do {
                let page = try await json(url.url!)
                guard page["code"].int == 200 else { throw Failure(message: "接口未返回这一页评论") }
                tweets += (page["thread"].array ?? []).compactMap(XRemoteTweet.fx) + Self.tweets(page)
                cursor = page["cursor"]["bottom"].string
            } catch {
                errors.append(.object(["provider": .string("fxtwitter"), "cursor": .string(next), "reason": .string(error.localizedDescription)]))
                break
            }
        }
        var capture = try XConversation.capture(CollectRequest(kind: .tweet, rootId: root, pageURL: link.url, raw: .object(["tweets": .array(tweets)])))
        let rawData = capture.rawData
        let failures = JSONValue.array(errors)
        capture.rawData = { rawData($0).merged(with: .object(["completion_errors": failures])) }
        return capture
    }

    private static func tweets(_ page: JSONValue) -> [JSONValue] {
        [page["status"]].compactMap(XRemoteTweet.fx) + (page["replies"].array ?? []).compactMap(XRemoteTweet.fx)
    }

    private func json(_ url: URL) async throws -> JSONValue {
        let (data, response) = try await session.data(for: URLRequest(url: url, timeoutInterval: 15))
        guard let http = response as? HTTPURLResponse else { throw URLError(.badServerResponse) }
        guard (200..<300).contains(http.statusCode) else { throw Failure(message: "HTTP \(http.statusCode)") }
        guard data.count <= PluginProtocol.maxBodyBytes else { throw Failure(message: "返回的内容过大") }
        return try JSONValue.parse(data)
    }
}
