import Foundation

/// 像头一次打开网站的人那样取一个公开网址（GitHub这条线第 05 张、哔哩哔哩这条线第 10 张、Instagram这条线第 08 张）：不登录，不带饼干，不留缓存，不带 himind 的名字和任何用户信息。
/// 跳转不自己跟过去，去处在回话头里，由叫的地方认过再定。
struct PublicPages: Sendable {
    struct Endpoints: Sendable {
        /// 真正去哪问（检查换成本机的假网站）
        var ask: @Sendable (URL) -> URL

        static let live = Endpoints(ask: { $0 })
    }

    private let session: URLSession
    private let endpoints: Endpoints

    init(network: URLSessionConfiguration, endpoints: Endpoints = .live) {
        let configuration = network.copy() as! URLSessionConfiguration
        // 网站给的饼干不留：每回都像头一次打开
        configuration.httpCookieStorage = nil
        configuration.urlCache = nil
        session = URLSession(configuration: configuration)
        self.endpoints = endpoints
    }

    func reach(_ address: String) -> String { URL(string: address).map { endpoints.ask($0).absoluteString } ?? address }

    /// 连不上是 nil
    func get(_ url: URL, accept: String, headers: [String: String] = [:]) async -> (Data, HTTPURLResponse)? {
        var request = URLRequest(url: endpoints.ask(url), cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 20)
        request.setValue(accept, forHTTPHeaderField: "Accept")
        request.setValue(WechatVideos.userAgent, forHTTPHeaderField: "User-Agent")
        for (name, value) in headers { request.setValue(value, forHTTPHeaderField: name) }
        guard let (data, reply) = try? await session.data(for: request, delegate: StayHere()), let reply = reply as? HTTPURLResponse else { return nil }
        return (data, reply)
    }
}
