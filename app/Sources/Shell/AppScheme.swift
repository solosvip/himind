import Foundation
import Shared
import UniformTypeIdentifiers
import WebKit

// 网页打包在应用里，用 himind 自己的网址前缀打开（docs/adr/0007，AppAddress）：himind://app/<路径> 读 root 下的同名文件。
// 只认 root 里面的文件，../ 跳出去的一律当没有。
@MainActor
final class AppScheme: NSObject, WKURLSchemeHandler {
    let root: URL

    private let client: AgentClient?
    private var running: [ObjectIdentifier: Task<Void, Never>] = [:]

    nonisolated init(root: URL, client: AgentClient? = nil) {
        self.root = root.standardizedFileURL
        self.client = client
    }

    struct Resource: Sendable {
        let status: Int
        let headers: [String: String]
        let body: Data
        static let missing = Resource(status: 404, headers: ["Cache-Control": "no-store"], body: Data())
    }

    /// 每个请求自己等后台，没有串行队列；图片二进制直接转，不再读磁盘或包成 JSON。
    /// range：视频、电脑上的原文件按段要的（媒体下载第 03 张）转给后台，后台只读那一段回 206，这里原样转回去
    func resource(for url: URL, range: String? = nil) async -> Resource {
        // 原版（公众号这条线第 03 张、网页这条线第 03 张，PageFile）：原版.html 和它旁边那个文件夹里的向后台要，公众号原版里的图和列表图片一样转
        let page = PageFile(url: url)
        if let page, page.image == nil { return await originalPage(page) }
        if let address = ListImage(url: url) ?? page?.image {
            guard let client else { return .missing }
            do {
                // 电脑上的原文件网址里认不出类型（可能是几个 G 的视频），和视频一样按段转
                let ranged = if case .local = address.target { true } else { address.contentType.hasPrefix("video/") }
                let reply = try await client.send("GET", address.requestPath, range: ranged ? range : nil)
                if reply.status == 206 || reply.status == 416, let contentRange = reply.contentRange {
                    return Resource(status: reply.status, headers: ["Content-Type": reply.contentType ?? address.contentType, "Content-Length": String(reply.body.count),
                                                                    "Content-Range": contentRange, "Accept-Ranges": "bytes",
                                                                    "Cache-Control": reply.cacheControl ?? address.cacheControl], body: reply.body)
                }
                guard reply.status == 200 else { return .missing }
                return Resource(status: 200, headers: ["Content-Type": reply.contentType ?? "image/webp",
                                                       "Content-Length": String(reply.body.count),
                                                       "Cache-Control": reply.cacheControl ?? address.cacheControl], body: reply.body)
            } catch { return .missing }
        }
        guard let file = file(for: url), let data = try? Data(contentsOf: file) else { return .missing }
        return Resource(status: 200, headers: ["Content-Type": Self.mimeType(of: file), "Content-Length": String(data.count),
                                               "Cache-Control": "no-store"], body: data)
    }

    /// 向后台要原版.html，或者它要的一样东西，类型照后台说的；后台没有、连不上都当没有
    private func originalPage(_ page: PageFile) async -> Resource {
        guard let client else { return .missing }
        do {
            let reply = try await client.send("GET", page.requestPath)
            guard reply.status == 200 else { return notGiven(page, "后台回了 \(reply.status)") }
            let type = page.target == .page ? "text/html; charset=utf-8" : reply.contentType ?? "application/octet-stream"
            return Resource(status: 200, headers: ["Content-Type": type, "Content-Length": String(reply.body.count), "Cache-Control": "no-store"],
                            body: reply.body)
        } catch { return notGiven(page, "\(error)") }
    }

    /// 原版里的一样没要到，在外框日志里记一行：窗口里只是少一张图、或者整页空着，不记的话事后查不出是后台没给（待定 228）。
    /// 网页内核自己不要了的（滚走了）不记
    private func notGiven(_ page: PageFile, _ why: String) -> Resource {
        if !Task.isCancelled { FileHandle.standardError.write(Data("himind 外框：原版没要到 \(page.requestPath)：\(why)\n".utf8)) }
        return .missing
    }

    /// 这个网址对应 root 下的哪个文件；不是 himind://app/、跳出 root 的是 nil
    nonisolated func file(for url: URL) -> URL? {
        guard url.scheme == AppAddress.scheme, url.host() == "app" else { return nil }
        let path = url.path(percentEncoded: false)
        let file = root.appending(path: path.isEmpty || path == "/" ? "index.html" : String(path.drop(while: { $0 == "/" }))).standardizedFileURL
        guard file.path.hasPrefix(root.path + "/") else { return nil }
        return file
    }

    nonisolated static func mimeType(of file: URL) -> String {
        UTType(filenameExtension: file.pathExtension)?.preferredMIMEType ?? "application/octet-stream"
    }

    func webView(_ webView: WKWebView, start task: any WKURLSchemeTask) {
        let id = ObjectIdentifier(task)
        running[id] = Task { [self] in
            let url = task.request.url ?? URL(string: "himind://app/")!
            // 视频按段要（ByteRange）：图片、网页文件 WebKit 不写 Range，照旧回整份
            let range = task.request.value(forHTTPHeaderField: "Range")
            let result = ByteRange.slice(await resource(for: url, range: range), header: range)
            // WebKit 已放弃的请求不能再回调，否则会抛异常；滚出列表的图立即取消。
            guard !Task.isCancelled else { return }
            task.didReceive(HTTPURLResponse(url: url, statusCode: result.status, httpVersion: "HTTP/1.1", headerFields: result.headers)!)
            if !result.body.isEmpty { task.didReceive(result.body) }
            task.didFinish()
            running[id] = nil
        }
    }

    func webView(_ webView: WKWebView, stop task: any WKURLSchemeTask) {
        running.removeValue(forKey: ObjectIdentifier(task))?.cancel()
    }
}
