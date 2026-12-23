import Foundation
import Shared
@testable import Agent

/// 检查用的假来源「fake」的适配器（资料库里的文件夹叫「假来源」）：一条收藏是一篇文章，插件交来 raw = { title, text, author, handle, bio }。
/// 它自己写 内容.md、自己画详情、自己说作者的简介和主页，没有评论区：
/// 看收件、重建、详情、作者、评论、翻译、转文字是不是按来源分派，不会掉进 X 的处理
struct FakeAdapter: SourceAdapter {
    static let source = Source(id: "fake", folder: "假来源", adapter: FakeAdapter())
    /// 2026-09-21
    static let published = Date(timeIntervalSince1970: 1_790_000_000)

    /// 插件照第 2 版发来的收件请求
    static func collect(_ action: String = "save", id: String, title: String, text: String = "正文") -> JSONValue {
        .object([
            "version": .int(PluginProtocol.version),
            "source": .string(source.id),
            "action": .string(action),
            "page_url": .string("https://fake.example/\(id)"),
            "root": .object(["kind": .string("article"), "id": .string(id), "url": .string("https://fake.example/\(id)")]),
            "raw": .object([
                "title": .string(title), "text": .string(text),
                "author": .string("a1"), "handle": .string("writer"), "bio": .string("写字的人"),
            ]),
            "captured_at": .string("2026-11-10T01:00:00Z"),
        ])
    }

    static func query(_ ids: [String]) -> JSONValue {
        .object(["version": .int(PluginProtocol.version), "source": .string(source.id), "ids": .array(ids.map(JSONValue.string))])
    }

    func capture(_ request: CollectRequest) throws(Rejection) -> Capture {
        guard let title = request.raw["title"].string, !title.isEmpty else { throw .badRequest("假来源：收件请求里没有标题") }
        let raw = request.raw
        return Capture(source: Self.source, sourceId: request.rootId, action: request.action, url: request.rootURL,
                       authorId: raw["author"].string ?? "", authorHandle: raw["handle"].string ?? "",
                       published: Self.published, lead: title, leadFallback: "文章", memberIds: [request.rootId],
                       rawData: { _ in raw },
                       contents: { raw, saved, timeZone, annotations in try self.contents(raw, saved: saved, timeZone: timeZone, annotations: annotations) })
    }

    func contents(_ raw: JSONValue, saved: Date, timeZone: TimeZone, annotations: Annotations) throws -> Contents {
        let title = raw["title"].string ?? "", text = raw["text"].string ?? ""
        var contents = Contents(text: "# \(title)\n\n\(text)\n", files: [])
        contents.preview = ListPreview(authorName: "假作者 \(raw["handle"].string ?? "")")
        contents.search = "\(title)\n\(text)"
        return contents
    }

    func bio(of author: String, in raw: JSONValue) -> String? {
        raw["author"].string == author ? raw["bio"].string : nil
    }

    func authorURL(id: String, handle: String) -> String { "https://fake.example/@\(handle)" }

    func detail(_ raw: JSONValue, saved: Date, lookup: DetailLookup, avatars: ([String]) throws -> [String: String]) throws -> DetailParts? {
        let handle = raw["handle"].string ?? ""
        return DetailParts(root: ItemDetail.Post(id: "fake", url: "", authorHandle: handle, authorName: "假作者 \(handle)", avatar: nil,
                                                 text: raw["text"].string ?? "", publishedAt: nil, stats: nil, media: []))
    }
}
