import Foundation

// 手机发来的短链接（小红书 App「复制链接」给的 xhslink.com：小红书这条线第 05 张；抖音 App「分享 → 复制链接」给的 v.douyin.com：抖音这条线第 05 张）：
// 在 Chrome 里打开要跳一回才到那一条，插件存下时交来的是跳过去以后的地址，和短链接对不上、收件箱里那一条划不掉。
// 所以收下时先问一回它跳到哪：只看回话里跳转的去处，不跟过去、不取内容，拿到编号再记进收件箱（小红书记带分享凭证的长链接 XhsLink，抖音记作品页 DouyinLink）。
// 问不到（没网、平台改了跳法）照短链接记：打开照样能看，存下以后要手动移出。
// 普通网页（网页这条线第 05 张）的地址也可能会跳转，一样先问：见 ShortLinks+Web。
struct ShortLinks: Sendable {
    struct Endpoints: Sendable {
        /// 短链接去哪问（检查换成本机的假服务）
        var ask: @Sendable (URL) -> URL

        static let live = Endpoints(ask: { $0 })
    }

    var network: URLSessionConfiguration = Downloads.network
    var endpoints: Endpoints = .live

    /// 短链接换成它跳到的长链接；长链接、问不到的照原样
    func resolve<Link: ShortLinked>(_ links: [Link]) async -> [Link] {
        var resolved: [Link] = []
        for link in links { resolved.append(await resolve(link)) }
        return resolved
    }

    private func resolve<Link: ShortLinked>(_ link: Link) async -> Link {
        guard link.isShort, let url = URL(string: link.url) else { return link }
        var request = URLRequest(url: endpoints.ask(url), timeoutInterval: 10)
        request.setValue("text/html", forHTTPHeaderField: "Accept")
        let session = URLSession(configuration: network)
        defer { session.finishTasksAndInvalidate() }
        do {
            let (_, response) = try await session.data(for: request, delegate: StayHere())
            guard let http = response as? HTTPURLResponse, (300..<400).contains(http.statusCode),
                  let location = http.value(forHTTPHeaderField: "Location"),
                  let target = URL(string: location, relativeTo: request.url)?.absoluteString,
                  let long = Link(target), !long.isShort else {
                AgentLog.write("\(Link.platform)短链接没问到是哪一条（照短链接记进收件箱）：\(link.url)")
                return link
            }
            return long
        } catch {
            AgentLog.write("\(Link.platform)短链接没问到是哪一条（照短链接记进收件箱）：\(link.url)，\(error.localizedDescription)")
            return link
        }
    }
}

/// 有短链接的平台的链接（XhsLink、DouyinLink）：认得出长链接、短链接，短链接问到跳去哪以后照长链接认
protocol ShortLinked: Sendable {
    /// 日志里怎么称呼（「小红书」「抖音」）
    static var platform: String { get }
    /// 在 Chrome 里打开的地址
    var url: String { get }
    var isShort: Bool { get }
    init?(_ text: String)
}

/// 不跟着跳：拿到跳转的回话就停，去处在它的 Location 里
final class StayHere: NSObject, URLSessionTaskDelegate, Sendable {
    func urlSession(_ session: URLSession, task: URLSessionTask, willPerformHTTPRedirection response: HTTPURLResponse,
                    newRequest request: URLRequest) async -> URLRequest? {
        nil
    }
}
